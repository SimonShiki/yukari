use crate::{
    error::FfiError,
    types::{YukariStr, parse_str_array},
};

#[derive(Debug, PartialEq, Eq, serde::Serialize)]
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
    let mut instance_names: Vec<String> = config
        .instance_ids
        .into_iter()
        .map(&mut resolve_name)
        .collect();
    instance_names.sort();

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
        collections::BTreeMap,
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
        for name in names {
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
        if let Some(name) = id_to_name.get(&id) {
            return name.clone();
        }
        if let Some(instance) = manager.instance(id) {
            return instance.instance_name().to_owned();
        }
        id.to_string()
    }

    pub(super) fn get_mobile_tun_config(names: Vec<String>) -> Result<Vec<u8>, FfiError> {
        if names.is_empty() {
            let empty = MobileTunConfigPayload {
                instance_names: Vec::new(),
                addresses: Vec::new(),
                routes: Vec::new(),
                dns: None,
                rejected: Vec::new(),
            };
            return serde_json::to_vec(&empty).map_err(|e| {
                FfiError::runtime(format!("failed to serialize mobile TUN config: {e}"))
            });
        }

        let (instance_ids, id_to_name, pre_rejected) = resolve_instance_names(&names)?;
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
        serde_json::to_vec(&payload).map_err(|e| {
            FfiError::runtime(format!("failed to serialize mobile TUN config: {e}"))
        })
    }

    pub(super) fn attach_mobile_tun_fd(
        fd: i32,
        names: Vec<String>,
    ) -> Result<Vec<u8>, FfiError> {
        let context = ffi_context()?;
        if fd <= 0 {
            let config = context
                .runtime
                .block_on(easytier_attach_mobile_tun_fd(
                    context.manager.as_ref(),
                    fd,
                    None,
                ))
                .map_err(|e| FfiError::runtime(format!("failed to detach mobile tun fd: {e:#}")))?;
            let id_to_name = BTreeMap::new();
            let payload = translate_mobile_tun_config(
                config,
                |id| name_for_id(context.manager.as_ref(), &id_to_name, id),
                Vec::new(),
            );
            return serde_json::to_vec(&payload).map_err(|e| {
                FfiError::runtime(format!("failed to serialize mobile TUN config: {e}"))
            });
        }

        if names.is_empty() {
            let config = context
                .runtime
                .block_on(easytier_attach_mobile_tun_fd(
                    context.manager.as_ref(),
                    fd,
                    None,
                ))
                .map_err(|e| FfiError::runtime(format!("failed to attach mobile tun fd: {e:#}")))?;
            let id_to_name = BTreeMap::new();
            let payload = translate_mobile_tun_config(
                config,
                |id| name_for_id(context.manager.as_ref(), &id_to_name, id),
                Vec::new(),
            );
            return serde_json::to_vec(&payload).map_err(|e| {
                FfiError::runtime(format!("failed to serialize mobile TUN config: {e}"))
            });
        }

        let (instance_ids, id_to_name, pre_rejected) = resolve_instance_names(&names)?;
        let config = context
            .runtime
            .block_on(async {
                wait_for_instances_started(context.manager.as_ref(), &instance_ids).await;
                easytier_attach_mobile_tun_fd(
                    context.manager.as_ref(),
                    fd,
                    Some(instance_ids.as_slice()),
                )
                .await
            })
            .map_err(|e| FfiError::runtime(format!("failed to attach mobile tun fd: {e:#}")))?;
        let payload = translate_mobile_tun_config(
            config,
            |id| name_for_id(context.manager.as_ref(), &id_to_name, id),
            pre_rejected,
        );
        serde_json::to_vec(&payload).map_err(|e| {
            FfiError::runtime(format!("failed to serialize mobile TUN config: {e}"))
        })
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
