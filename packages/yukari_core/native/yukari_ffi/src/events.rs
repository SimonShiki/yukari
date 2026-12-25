use std::{
    collections::{HashMap, VecDeque},
    sync::{
        Arc, Mutex, MutexGuard,
        atomic::{AtomicBool, Ordering},
    },
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use easytier::{
    common::global_ctx::{EventBusSubscriber, GlobalCtxEvent},
    instance::factory::{NativeCoreInstance, subscribe_native_instance_event},
};
use easytier_core::instance::CoreInstanceState;
use tokio::{
    runtime::Handle,
    sync::{Notify, broadcast::error::RecvError, oneshot},
};
use uuid::Uuid;

use crate::{
    error::FfiError,
    state::{ffi_context, resolve_instance_id_by_name},
    types::{YukariEventNotifyCb, YukariStr},
};

pub(crate) const EVENT_BUFFER_CAPACITY: usize = 2000;
const STARTUP_POLL_INTERVAL: Duration = Duration::from_millis(25);

static EVENT_CALLBACK: Mutex<YukariEventNotifyCb> = Mutex::new(None);

pub(crate) fn lock_unpoisoned<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(|err| err.into_inner())
}

pub(crate) fn set_event_callback(cb: YukariEventNotifyCb) {
    let mut guard = lock_unpoisoned(&EVENT_CALLBACK);
    *guard = cb;
}

fn invoke_event_callback() {
    let guard = lock_unpoisoned(&EVENT_CALLBACK);
    if let Some(cb) = *guard {
        unsafe { cb() };
    }
}

fn trigger_notify(pending: &AtomicBool, signal: &Notify) {
    if !pending.swap(true, Ordering::AcqRel) {
        signal.notify_one();
    }
}

pub(crate) fn now_unix_duration() -> Duration {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
}

pub(crate) fn timestamp_ms_from_duration(duration: Duration) -> i64 {
    i64::try_from(duration.as_millis()).unwrap_or(0)
}

fn now_timestamp_ms() -> i64 {
    timestamp_ms_from_duration(now_unix_duration())
}

#[derive(Clone, serde::Serialize)]
pub(crate) struct RecordedEvent {
    pub(crate) seq: u64,
    pub(crate) timestamp_ms: i64,
    pub(crate) event: GlobalCtxEvent,
}

#[derive(serde::Serialize)]
pub(crate) struct DrainEventsPayload {
    pub(crate) latest_seq: u64,
    pub(crate) dropped: bool,
    pub(crate) events: Vec<RecordedEvent>,
}

#[derive(Default)]
pub(crate) struct InstanceEventBuffer {
    latest_seq: u64,
    last_lag_seq: u64,
    entries: VecDeque<RecordedEvent>,
}

impl InstanceEventBuffer {
    pub(crate) fn push(&mut self, event: GlobalCtxEvent) {
        self.latest_seq = self.latest_seq.saturating_add(1);
        if self.entries.len() >= EVENT_BUFFER_CAPACITY {
            self.entries.pop_front();
        }
        self.entries.push_back(RecordedEvent {
            seq: self.latest_seq,
            timestamp_ms: now_timestamp_ms(),
            event,
        });
    }

    pub(crate) fn record_lag(&mut self, skipped: u64) {
        self.latest_seq = self.latest_seq.saturating_add(skipped);
        self.last_lag_seq = self.latest_seq;
    }

    pub(crate) fn drain(&self, after_seq: u64, limit: usize) -> DrainEventsPayload {
        let dropped = self
            .entries
            .front()
            .is_some_and(|oldest| oldest.seq > after_seq.saturating_add(1))
            || self.last_lag_seq > after_seq;
        let events = if limit == 0 {
            Vec::new()
        } else {
            self.entries
                .iter()
                .filter(|entry| entry.seq > after_seq)
                .take(limit)
                .cloned()
                .collect()
        };
        DrainEventsPayload {
            latest_seq: self.latest_seq,
            dropped,
            events,
        }
    }
}

struct InstanceEventState {
    buffer: Arc<Mutex<InstanceEventBuffer>>,
    stop_tx: Option<oneshot::Sender<()>>,
}

pub(crate) struct EventHub {
    instances: Arc<Mutex<HashMap<Uuid, InstanceEventState>>>,
    notify_pending: Arc<AtomicBool>,
    notify_signal: Arc<Notify>,
}

impl EventHub {
    pub(crate) fn new(runtime: &Handle) -> Self {
        let notify_pending = Arc::new(AtomicBool::new(false));
        let notify_signal = Arc::new(Notify::new());
        let pending = notify_pending.clone();
        let signal = notify_signal.clone();
        runtime.spawn(async move {
            loop {
                signal.notified().await;
                if pending.swap(false, Ordering::AcqRel) {
                    invoke_event_callback();
                }
            }
        });
        Self {
            instances: Arc::new(Mutex::new(HashMap::new())),
            notify_pending,
            notify_signal,
        }
    }

    pub(crate) fn notify_change(&self) {
        trigger_notify(&self.notify_pending, &self.notify_signal);
    }

    pub(crate) fn attach_instance(&self, instance: &Arc<NativeCoreInstance>, runtime: &Handle) {
        let instance_id = instance.instance_id();
        let buffer = Arc::new(Mutex::new(InstanceEventBuffer::default()));
        let (stop_tx, mut stop_rx) = oneshot::channel::<()>();
        let mut receiver = subscribe_native_instance_event(instance);
        let weak_instance = Arc::downgrade(instance);
        let replaced = lock_unpoisoned(&self.instances).insert(
            instance_id,
            InstanceEventState {
                buffer: buffer.clone(),
                stop_tx: Some(stop_tx),
            },
        );
        if let Some(mut previous) = replaced
            && let Some(tx) = previous.stop_tx.take()
        {
            let _ = tx.send(());
        }
        self.notify_change();

        let pending = self.notify_pending.clone();
        let signal = self.notify_signal.clone();
        runtime.spawn(async move {
            let mut watching_startup = true;
            let mut stopped = false;
            loop {
                tokio::select! {
                    _ = &mut stop_rx => {
                        stopped = true;
                        break;
                    }
                    event = recv_event(&mut receiver) => match event {
                        Ok(event) => {
                            lock_unpoisoned(&buffer).push(event);
                            trigger_notify(&pending, &signal);
                        }
                        Err(RecvError::Lagged(skipped)) => {
                            lock_unpoisoned(&buffer).record_lag(skipped);
                            trigger_notify(&pending, &signal);
                        }
                        Err(RecvError::Closed) => break,
                    },
                    _ = startup_poll_tick(watching_startup) => {
                        let Some(inst) = weak_instance.upgrade() else {
                            break;
                        };
                        if !matches!(
                            inst.state(),
                            CoreInstanceState::Created | CoreInstanceState::Starting
                        ) {
                            watching_startup = false;
                            trigger_notify(&pending, &signal);
                            if receiver.is_none() {
                                break;
                            }
                        }
                    }
                }
            }
            if !stopped {
                trigger_notify(&pending, &signal);
            }
        });
    }

    pub(crate) fn detach_instances(&self, instance_ids: &[Uuid]) {
        if instance_ids.is_empty() {
            return;
        }
        let mut guard = lock_unpoisoned(&self.instances);
        for instance_id in instance_ids {
            if let Some(mut state) = guard.remove(instance_id)
                && let Some(tx) = state.stop_tx.take()
            {
                let _ = tx.send(());
            }
        }
        drop(guard);
        self.notify_change();
    }

    fn drain(&self, instance_id: Uuid, after_seq: u64, limit: usize) -> DrainEventsPayload {
        let buffer = lock_unpoisoned(&self.instances)
            .get(&instance_id)
            .map(|state| state.buffer.clone());
        match buffer {
            Some(buffer) => lock_unpoisoned(&buffer).drain(after_seq, limit),
            None => DrainEventsPayload {
                latest_seq: 0,
                dropped: false,
                events: Vec::new(),
            },
        }
    }

    #[cfg(test)]
    pub(crate) fn has_instance(&self, instance_id: Uuid) -> bool {
        lock_unpoisoned(&self.instances).contains_key(&instance_id)
    }
}

async fn recv_event(receiver: &mut Option<EventBusSubscriber>) -> Result<GlobalCtxEvent, RecvError> {
    match receiver.as_mut() {
        Some(rx) => rx.recv().await,
        None => std::future::pending().await,
    }
}

async fn startup_poll_tick(watching: bool) {
    if watching {
        tokio::time::sleep(STARTUP_POLL_INTERVAL).await;
    } else {
        std::future::pending::<()>().await;
    }
}

pub(crate) unsafe fn drain_instance_events(
    name: YukariStr,
    after_seq: u64,
    limit: usize,
) -> Result<Vec<u8>, FfiError> {
    let name_str = unsafe { name.as_str("name")? };
    let instance_id = resolve_instance_id_by_name(name_str)?
        .ok_or_else(|| FfiError::not_found(format!("instance {name_str} not found")))?;
    let context = ffi_context()?;
    let payload = context.events.drain(instance_id, after_seq, limit);
    serde_json::to_vec(&payload)
        .map_err(|err| FfiError::runtime(format!("failed to serialize instance events: {err}")))
}
