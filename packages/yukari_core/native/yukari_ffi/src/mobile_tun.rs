use crate::{
    error::FfiError,
    types::{YukariStr, parse_str_array},
};

#[derive(Debug, Default, PartialEq, Eq, serde::Serialize)]
pub(crate) struct MobileTunConfigPayload {
    pub(crate) instance_names: Vec<String>,
    pub(crate) addresses: Vec<String>,
    pub(crate) routes: Vec<String>,
    pub(crate) dns: Option<String>,
    pub(crate) rejected: Vec<MobileTunMemberErrorPayload>,
}

#[derive(Debug, PartialEq, Eq, serde::Serialize)]
pub(crate) struct MobileTunMemberErrorPayload {
    pub(crate) instance_name: String,
    pub(crate) error: String,
}

#[cfg(any(target_os = "android", target_os = "ios", test))]
pub(crate) fn translate_mobile_tun_config(
    config: easytier::instance::factory::MobileTunConfig,
    mut resolve_name: impl FnMut(uuid::Uuid) -> String,
    mut pre_rejected: Vec<MobileTunMemberErrorPayload>,
) -> MobileTunConfigPayload {
    let instance_names: Vec<String> = config
        .instance_ids
        .into_iter()
        .map(&mut resolve_name)
        .collect();

    for item in config.rejected {
        pre_rejected.push(MobileTunMemberErrorPayload {
            instance_name: resolve_name(item.instance_id),
            error: item.error,
        });
    }

    MobileTunConfigPayload {
        instance_names,
        addresses: config.addresses,
        routes: config.routes,
        dns: config.dns,
        rejected: pre_rejected,
    }
}

#[cfg(any(target_os = "android", target_os = "ios"))]
mod platform {
    use std::{
        collections::{BTreeMap, BTreeSet},
        time::{Duration, Instant},
    };

    use easytier::instance::factory::{
        NativeInstanceManager, attach_mobile_tun_fd as easytier_attach_mobile_tun_fd,
        get_mobile_tun_config as easytier_get_mobile_tun_config,
    };
    use easytier_core::instance::CoreInstanceState;

    use super::{MobileTunConfigPayload, MobileTunMemberErrorPayload, translate_mobile_tun_config};
    use crate::{
        error::FfiError,
        state::{ffi_context, resolve_instance_id_by_name},
    };

    const STARTUP_WAIT_TIMEOUT: Duration = Duration::from_secs(2);
    const STARTUP_POLL_INTERVAL: Duration = Duration::from_millis(10);

    fn resolve_instance_names(
        names: &[String],
    ) -> Result<
        (
            Vec<uuid::Uuid>,
            BTreeMap<uuid::Uuid, String>,
            Vec<MobileTunMemberErrorPayload>,
        ),
        FfiError,
    > {
        let mut instance_ids = Vec::with_capacity(names.len());
        let mut id_to_name = BTreeMap::new();
        let mut pre_rejected = Vec::new();
        let mut seen = BTreeSet::new();
        for name in names {
            if !seen.insert(name.as_str()) {
                continue;
            }
            match resolve_instance_id_by_name(name)? {
                Some(id) => {
                    instance_ids.push(id);
                    id_to_name.insert(id, name.clone());
                }
                None => pre_rejected.push(MobileTunMemberErrorPayload {
                    instance_name: name.clone(),
                    error: "instance not found".to_owned(),
                }),
            }
        }
        Ok((instance_ids, id_to_name, pre_rejected))
    }

    async fn wait_for_instances_started(
        manager: &NativeInstanceManager,
        instance_ids: &[uuid::Uuid],
    ) {
        let deadline = Instant::now() + STARTUP_WAIT_TIMEOUT;
        loop {
            let any_starting = instance_ids.iter().any(|id| {
                manager.instance(*id).is_some_and(|instance| {
                    matches!(
                        instance.state(),
                        CoreInstanceState::Created | CoreInstanceState::Starting
                    )
                })
            });
            if !any_starting || Instant::now() >= deadline {
                return;
            }
            tokio::time::sleep(STARTUP_POLL_INTERVAL).await;
        }
    }

    fn name_for_id(
        manager: &NativeInstanceManager,
        id_to_name: &BTreeMap<uuid::Uuid, String>,
        id: uuid::Uuid,
    ) -> String {
        id_to_name
            .get(&id)
            .cloned()
            .or_else(|| {
                manager
                    .instance(id)
                    .map(|instance| instance.instance_name().to_owned())
            })
            .unwrap_or_else(|| id.to_string())
    }

    fn serialize_payload(payload: &MobileTunConfigPayload) -> Result<Vec<u8>, FfiError> {
        serde_json::to_vec(payload)
            .map_err(|e| FfiError::runtime(format!("failed to serialize mobile TUN config: {e}")))
    }

    pub(super) fn get_mobile_tun_config(names: Vec<String>) -> Result<Vec<u8>, FfiError> {
        if names.is_empty() {
            return serialize_payload(&MobileTunConfigPayload::default());
        }

        let (instance_ids, id_to_name, pre_rejected) = resolve_instance_names(&names)?;
        if instance_ids.is_empty() {
            return serialize_payload(&MobileTunConfigPayload {
                rejected: pre_rejected,
                ..MobileTunConfigPayload::default()
            });
        }
        let context = ffi_context()?;
        let config = context.runtime.block_on(async {
            wait_for_instances_started(context.manager.as_ref(), &instance_ids).await;
            easytier_get_mobile_tun_config(context.manager.as_ref(), &instance_ids).await
        });
        let payload = translate_mobile_tun_config(
            config,
            |id| name_for_id(context.manager.as_ref(), &id_to_name, id),
            pre_rejected,
        );
        serialize_payload(&payload)
    }

    pub(super) fn attach_mobile_tun_fd(
        fd: i32,
        names: Vec<String>,
    ) -> Result<Vec<u8>, FfiError> {
        let context = ffi_context()?;
        let (instance_ids, id_to_name, pre_rejected) = if fd > 0 && !names.is_empty() {
            let (ids, map, rejected) = resolve_instance_names(&names)?;
            if ids.is_empty() {
                return serialize_payload(&MobileTunConfigPayload {
                    rejected,
                    ..MobileTunConfigPayload::default()
                });
            }
            (Some(ids), map, rejected)
        } else {
            (None, BTreeMap::new(), Vec::new())
        };

        let op = if fd <= 0 { "detach" } else { "attach" };
        let config = context
            .runtime
            .block_on(async {
                if let Some(ids) = instance_ids.as_deref() {
                    wait_for_instances_started(context.manager.as_ref(), ids).await;
                }
                easytier_attach_mobile_tun_fd(
                    context.manager.as_ref(),
                    fd,
                    instance_ids.as_deref(),
                )
                .await
            })
            .map_err(|e| FfiError::runtime(format!("failed to {op} mobile tun fd: {e:#}")))?;

        let payload = translate_mobile_tun_config(
            config,
            |id| name_for_id(context.manager.as_ref(), &id_to_name, id),
            pre_rejected,
        );
        serialize_payload(&payload)
    }
}

pub(crate) unsafe fn get_mobile_tun_config(
    names: *const YukariStr,
    len: usize,
) -> Result<Vec<u8>, FfiError> {
    let parsed_names = unsafe { parse_str_array(names, len, "names")? };
    #[cfg(any(target_os = "android", target_os = "ios"))]
    {
        platform::get_mobile_tun_config(parsed_names)
    }
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    {
        let _ = parsed_names;
        Err(FfiError::runtime(
            "mobile TUN is only supported on mobile platforms",
        ))
    }
}

pub(crate) unsafe fn attach_mobile_tun_fd(
    fd: i32,
    names: *const YukariStr,
    len: usize,
) -> Result<Vec<u8>, FfiError> {
    let parsed_names = unsafe { parse_str_array(names, len, "names")? };
    #[cfg(any(target_os = "android", target_os = "ios"))]
    {
        platform::attach_mobile_tun_fd(fd, parsed_names)
    }
    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    {
        let _ = (fd, parsed_names);
        Err(FfiError::runtime(
            "mobile TUN is only supported on mobile platforms",
        ))
    }
}
