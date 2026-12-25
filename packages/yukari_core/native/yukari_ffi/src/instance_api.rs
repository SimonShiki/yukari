use std::collections::BTreeMap;

use easytier::common::config::{ConfigFileControl, TomlConfigLoader};
use easytier_core::{
    config::{
        peers::AclRuleConfig,
        toml::{ConfigLoader as _, TomlConfig},
    },
    instance::CoreInstanceConfig,
};

use crate::{
    error::FfiError,
    state::{ffi_context, is_ambiguous_instance_error, resolve_instance_id_by_name},
    types::{YukariStr, parse_str_array},
};

pub(crate) unsafe fn parse_config(cfg: YukariStr) -> Result<Vec<u8>, FfiError> {
    let cfg_str = unsafe { cfg.as_str("cfg")? };
    let parsed = TomlConfig::new_from_str(cfg_str)
        .map_err(|e| FfiError::config(format!("failed to parse config: {e:?}")))?;
    CoreInstanceConfig::from_toml(&parsed)
        .map_err(|e| FfiError::config(format!("invalid config: {e:#}")))?;
    AclRuleConfig {
        acl: parsed.get_acl(),
        tcp_whitelist: parsed.get_tcp_whitelist(),
        udp_whitelist: parsed.get_udp_whitelist(),
        whitelist_priority: None,
    }
    .build()
    .map_err(|e| FfiError::config(format!("invalid ACL config: {e:#}")))?;
    Ok(Vec::new())
}

pub(crate) unsafe fn start_instance(cfg: YukariStr) -> Result<Vec<u8>, FfiError> {
    let cfg_str = unsafe { cfg.as_str("cfg")? };
    let parsed = TomlConfigLoader::new_from_str(cfg_str)
        .map_err(|e| FfiError::config(format!("failed to parse config: {e}")))?;

    let context = ffi_context()?;
    let instance_id = context
        .runtime
        .block_on(
            context
                .process_management
                .run_owned_network_instance(parsed, ConfigFileControl::STATIC_CONFIG),
        )
        .map_err(|e| FfiError::runtime(format!("failed to start instance: {e}")))?;

    if let Some(instance) = context.manager.instance(instance_id) {
        context
            .events
            .attach_instance(&instance, context.runtime.handle());
    } else {
        context.events.notify_change();
    }

    Ok(Vec::new())
}

pub(crate) unsafe fn stop_instances(
    names: *const YukariStr,
    len: usize,
) -> Result<Vec<u8>, FfiError> {
    let parsed = unsafe { parse_str_array(names, len, "names")? };
    if parsed.is_empty() {
        return Ok(Vec::new());
    }

    let context = ffi_context()?;
    let mutation = context
        .runtime
        .block_on(
            context
                .process_management
                .delete_owned_network_instances_by_name(parsed),
        )
        .map_err(|error| {
            let detail = error.to_string();
            let message = format!("failed to stop instances: {detail}");
            if is_ambiguous_instance_error(&detail) {
                FfiError::ambiguous(message)
            } else {
                FfiError::runtime(message)
            }
        })?;
    context
        .events
        .detach_instances(&mutation.removed_instance_ids);

    Ok(Vec::new())
}

pub(crate) fn stop_all_instances() -> Result<Vec<u8>, FfiError> {
    let context = ffi_context()?;
    let mutation = context
        .runtime
        .block_on(
            context
                .process_management
                .retain_owned_network_instances_by_name(Vec::new()),
        )
        .map_err(|error| FfiError::runtime(format!("failed to stop all instances: {error}")))?;
    context
        .events
        .detach_instances(&mutation.removed_instance_ids);
    Ok(Vec::new())
}

pub(crate) fn collect_infos() -> Result<Vec<u8>, FfiError> {
    let context = ffi_context()?;
    let collected_infos = context
        .manager
        .collect_network_infos_sync()
        .map_err(|e| FfiError::runtime(format!("failed to collect network infos: {e}")))?;

    let mut by_name = BTreeMap::new();
    for (instance_id, info) in &collected_infos {
        if let Some(instance) = context.manager.instance(*instance_id) {
            by_name.insert(instance.instance_name().to_owned(), info);
        }
    }

    serde_json::to_vec(&by_name)
        .map_err(|e| FfiError::runtime(format!("failed to serialize instance infos: {e}")))
}

pub(crate) unsafe fn collect_instance_info(name: YukariStr) -> Result<Vec<u8>, FfiError> {
    let name_str = unsafe { name.as_str("name")? };
    let instance_id = resolve_instance_id_by_name(name_str)?
        .ok_or_else(|| FfiError::not_found(format!("instance {name_str} not found")))?;
    let context = ffi_context()?;
    let info = context
        .runtime
        .block_on(context.manager.network_info(instance_id))
        .ok_or_else(|| FfiError::not_found(format!("instance {name_str} not found")))?;

    serde_json::to_vec(&info)
        .map_err(|e| FfiError::runtime(format!("failed to serialize instance info: {e}")))
}

pub(crate) fn recover_system_dns() -> Result<Vec<u8>, FfiError> {
    #[cfg(target_os = "linux")]
    easytier::instance::dns_server::recover_system_dns_at_startup()
        .map_err(|e| FfiError::runtime(format!("failed to recover system DNS: {e}")))?;
    Ok(Vec::new())
}
