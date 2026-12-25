use std::{
    collections::VecDeque,
    fmt::{self, Write as _},
    sync::{
        Mutex, OnceLock,
        atomic::{AtomicBool, AtomicU8, AtomicUsize, Ordering},
    },
};

use log::{Level, LevelFilter, Metadata as LogMetadata, Record as LogRecord};
use tracing::{
    Event, Metadata,
    field::{Field, Visit},
    span::{Attributes, Id, Record as SpanRecord},
    subscriber::Interest,
};

use crate::{
    error::FfiError,
    events::{lock_unpoisoned, now_unix_duration, timestamp_ms_from_duration},
    logger_sink::{
        filter_from_rank, level_filter_name, level_name, level_rank, parse_level_filter,
        tracing_level, tracing_level_filter, write_platform_sink,
    },
    types::YukariStr,
};

pub(crate) const RUNTIME_LOG_BUFFER_CAPACITY: usize = 2000;

#[derive(Clone, Debug, serde::Serialize)]
pub(crate) struct RuntimeLogRecord {
    pub(crate) seq: u64,
    pub(crate) timestamp_ms: i64,
    pub(crate) level: String,
    pub(crate) target: String,
    pub(crate) message: String,
}

#[derive(Debug, serde::Serialize)]
pub(crate) struct DrainRuntimeLogsPayload {
    pub(crate) latest_seq: u64,
    pub(crate) dropped: bool,
    pub(crate) entries: Vec<RuntimeLogRecord>,
}

pub(crate) struct RuntimeLogBuffer {
    latest_seq: u64,
    entries: VecDeque<RuntimeLogRecord>,
}

impl RuntimeLogBuffer {
    pub(crate) const fn new() -> Self {
        Self {
            latest_seq: 0,
            entries: VecDeque::new(),
        }
    }

    pub(crate) fn push(&mut self, timestamp_ms: i64, level: Level, target: &str, message: &str) {
        self.latest_seq = self.latest_seq.saturating_add(1);
        if self.entries.len() >= RUNTIME_LOG_BUFFER_CAPACITY {
            self.entries.pop_front();
        }
        self.entries.push_back(RuntimeLogRecord {
            seq: self.latest_seq,
            timestamp_ms,
            level: level_name(level).to_owned(),
            target: target.to_owned(),
            message: message.to_owned(),
        });
    }

    pub(crate) fn drain(&self, after_seq: u64, limit: usize) -> DrainRuntimeLogsPayload {
        let dropped = self
            .entries
            .front()
            .is_some_and(|oldest| oldest.seq > after_seq.saturating_add(1));
        let entries = if limit == 0 {
            Vec::new()
        } else {
            self.entries
                .iter()
                .filter(|entry| entry.seq > after_seq)
                .take(limit)
                .cloned()
                .collect()
        };
        DrainRuntimeLogsPayload {
            latest_seq: self.latest_seq,
            dropped,
            entries,
        }
    }
}

struct YukariLogger {
    level: AtomicU8,
    emit_platform_sink: AtomicBool,
    buffer: Mutex<RuntimeLogBuffer>,
}

impl YukariLogger {
    const fn new() -> Self {
        Self {
            level: AtomicU8::new(level_rank(LevelFilter::Off)),
            emit_platform_sink: AtomicBool::new(true),
            buffer: Mutex::new(RuntimeLogBuffer::new()),
        }
    }

    fn level_filter(&self) -> LevelFilter {
        filter_from_rank(self.level.load(Ordering::Relaxed))
    }

    fn level_name(&self) -> &'static str {
        level_filter_name(self.level_filter())
    }

    fn set_level_filter(&self, filter: LevelFilter) {
        self.level.store(level_rank(filter), Ordering::Relaxed);
        log::set_max_level(filter);
        tracing::callsite::rebuild_interest_cache();
    }

    fn is_level_enabled(&self, level: Level) -> bool {
        self.level.load(Ordering::Relaxed) >= level_rank(level.to_level_filter())
    }

    fn emit(&self, level: Level, target: &str, message: &str) {
        let duration = now_unix_duration();
        let timestamp_ms = timestamp_ms_from_duration(duration);
        {
            let mut buffer = lock_unpoisoned(&self.buffer);
            buffer.push(timestamp_ms, level, target, message);
        }
        if self.emit_platform_sink.load(Ordering::Relaxed) {
            write_platform_sink(duration, level, target, message);
        }
    }

    fn drain(&self, after_seq: u64, limit: usize) -> DrainRuntimeLogsPayload {
        lock_unpoisoned(&self.buffer).drain(after_seq, limit)
    }
}

impl log::Log for YukariLogger {
    fn enabled(&self, metadata: &LogMetadata<'_>) -> bool {
        self.is_level_enabled(metadata.level())
    }

    fn log(&self, record: &LogRecord<'_>) {
        if self.is_level_enabled(record.level()) {
            self.emit(record.level(), record.target(), &record.args().to_string());
        }
    }

    fn flush(&self) {}
}

struct YukariTracingSubscriber {
    next_span_id: AtomicUsize,
}

impl YukariTracingSubscriber {
    const fn new() -> Self {
        Self {
            next_span_id: AtomicUsize::new(1),
        }
    }
}

impl tracing::Subscriber for YukariTracingSubscriber {
    fn enabled(&self, metadata: &Metadata<'_>) -> bool {
        metadata.is_event() && LOGGER.is_level_enabled(tracing_level(metadata.level()))
    }

    fn new_span(&self, _attributes: &Attributes<'_>) -> Id {
        let id = self
            .next_span_id
            .fetch_update(Ordering::Relaxed, Ordering::Relaxed, |id| {
                Some(if id == usize::MAX { 1 } else { id + 1 })
            })
            .expect("span id update always succeeds");
        Id::from_u64(id as u64)
    }

    fn record(&self, _span: &Id, _values: &SpanRecord<'_>) {}

    fn record_follows_from(&self, _span: &Id, _follows: &Id) {}

    fn event(&self, event: &Event<'_>) {
        let metadata = event.metadata();
        let level = tracing_level(metadata.level());
        if !LOGGER.is_level_enabled(level) {
            return;
        }
        let mut fields = EventFields::default();
        event.record(&mut fields);
        LOGGER.emit(level, metadata.target(), &fields.finish());
    }

    fn enter(&self, _span: &Id) {}

    fn exit(&self, _span: &Id) {}

    fn register_callsite(&self, metadata: &'static Metadata<'static>) -> Interest {
        if metadata.is_event() {
            Interest::sometimes()
        } else {
            Interest::never()
        }
    }

    fn max_level_hint(&self) -> Option<tracing::level_filters::LevelFilter> {
        Some(tracing_level_filter(LOGGER.level_filter()))
    }

    fn clone_span(&self, id: &Id) -> Id {
        id.clone()
    }

    fn try_close(&self, _id: Id) -> bool {
        true
    }
}

#[derive(Default)]
struct EventFields {
    message: Option<String>,
    fields: String,
}

impl EventFields {
    fn write_field(&mut self, field: &Field, value: impl fmt::Display) {
        if !self.fields.is_empty() {
            self.fields.push(' ');
        }
        let _ = write!(self.fields, "{}={value}", field.name());
    }

    fn finish(self) -> String {
        match (self.message, self.fields.is_empty()) {
            (Some(message), false) => format!("{message} {}", self.fields),
            (Some(message), true) => message,
            (None, _) => self.fields,
        }
    }
}

impl Visit for EventFields {
    fn record_debug(&mut self, field: &Field, value: &dyn fmt::Debug) {
        if field.name() == "message" {
            self.message = Some(format!("{value:?}"));
        } else {
            self.write_field(field, format_args!("{value:?}"));
        }
    }

    fn record_str(&mut self, field: &Field, value: &str) {
        if field.name() == "message" {
            self.message = Some(value.to_owned());
        } else {
            self.write_field(field, format_args!("{value:?}"));
        }
    }

    fn record_error(&mut self, field: &Field, value: &(dyn std::error::Error + 'static)) {
        self.write_field(field, value);
    }
}

static LOGGER: YukariLogger = YukariLogger::new();
static INSTALL_RESULT: OnceLock<Result<(), String>> = OnceLock::new();

#[derive(Clone, Default)]
pub(crate) struct YukariLoggerControl;

impl easytier_core::management::LoggerControl for YukariLoggerControl {
    fn set_level(&self, level: &str) -> anyhow::Result<()> {
        let filter = parse_level_filter(level).map_err(|err| anyhow::anyhow!(err.message))?;
        LOGGER.set_level_filter(filter);
        Ok(())
    }

    fn level(&self) -> String {
        LOGGER.level_name().to_owned()
    }
}

pub(crate) unsafe fn init_logger(
    level: YukariStr,
    emit_platform_sink: bool,
) -> Result<Vec<u8>, FfiError> {
    let level_str = unsafe { level.as_str("level")? };
    let filter = parse_level_filter(level_str)?;

    let result = INSTALL_RESULT.get_or_init(|| {
        log::set_logger(&LOGGER).map_err(|err| format!("failed to install log logger: {err}"))?;
        tracing::subscriber::set_global_default(YukariTracingSubscriber::new())
            .map_err(|err| format!("failed to install tracing subscriber: {err}"))?;
        Ok(())
    });
    match result {
        Ok(()) => {
            LOGGER
                .emit_platform_sink
                .store(emit_platform_sink, Ordering::Relaxed);
            LOGGER.set_level_filter(filter);
            Ok(Vec::new())
        }
        Err(message) => Err(FfiError::runtime(message.clone())),
    }
}

pub(crate) unsafe fn set_log_level(level: YukariStr) -> Result<Vec<u8>, FfiError> {
    let level_str = unsafe { level.as_str("level")? };
    let filter = parse_level_filter(level_str)?;
    if let Some(Err(message)) = INSTALL_RESULT.get() {
        return Err(FfiError::runtime(message.clone()));
    }
    LOGGER.set_level_filter(filter);
    Ok(Vec::new())
}

pub(crate) fn drain_runtime_logs(after_seq: u64, limit: usize) -> Result<Vec<u8>, FfiError> {
    let payload = LOGGER.drain(after_seq, limit);
    serde_json::to_vec(&payload)
        .map_err(|err| FfiError::runtime(format!("failed to serialize runtime logs: {err}")))
}
