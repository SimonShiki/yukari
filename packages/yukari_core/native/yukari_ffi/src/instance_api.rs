use std::collections::BTreeMap;

use easytier::common::config::{ConfigFileControl, TomlConfigLoader};

use crate::{
    error::FfiError,
    state::{ffi_context, is_ambiguous_instance_error, resolve_instance_id_by_name},
    types::YukariStr,
};

pub(crate) unsafe fn parse_config(cfg: YukariStr) -> Result<Vec<u8>, FfiError> {
    let cfg_str = unsafe { cfg.as_str("cfg")? };
    TomlConfigLoader::new_from_str(cfg_str)
        .map_err(|e| FfiError::config(format!("failed to parse config: {e:?}")))?;
    Ok(Vec::new())
}

pub(crate) unsafe fn start_instance(cfg: YukariStr) -> Result<Vec<u8>, FfiError> {
    let cfg_str = unsafe { cfg.as_str("cfg")? };
    let parsed = TomlConfigLoader::new_from_str(cfg_str)
        .map_err(|e| FfiError::config(format!("failed to parse config: {e}")))?;

    let context = ffi_context()?;
    context
        .runtime
        .block_on(
            context
                .process_management
                .run_owned_network_instance(parsed, ConfigFileControl::STATIC_CONFIG),
        )
        .map_err(|e| FfiError::runtime(format!("failed to start instance: {e}")))?;

    Ok(Vec::new())
}

pub(crate) unsafe fn stop_instances(
    names: *const YukariStr,
    len: usize,
) -> Result<Vec<u8>, FfiError> {
    if len == 0 {
        return Ok(Vec::new());
    }
    if len > isize::MAX as usize / size_of::<YukariStr>() {
        return Err(FfiError::invalid_arg("invalid length"));
    }
    if names.is_null() {
        return Err(FfiError::invalid_arg("names is null"));
    }
    if !(names as usize).is_multiple_of(align_of::<YukariStr>()) {
        return Err(FfiError::invalid_arg("names pointer is unaligned"));
    }

    let raw_names = unsafe { std::slice::from_raw_parts(names, len) };
    let mut parsed = Vec::with_capacity(len);
    for (index, item) in raw_names.iter().enumerate() {
        let name = unsafe { item.as_str(&format!("names[{index}]"))? };
        parsed.push(name.to_owned());
    }

    let context = ffi_context()?;
    context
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

    Ok(Vec::new())
}

pub(crate) fn stop_all_instances() -> Result<Vec<u8>, FfiError> {
    let context = ffi_context()?;
    context
        .runtime
        .block_on(
            context
                .process_management
                .retain_owned_network_instances_by_name(Vec::new()),
        )
        .map_err(|error| FfiError::runtime(format!("failed to stop all instances: {error}")))?;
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

pub(crate) unsafe fn set_tun_fd(inst_name: YukariStr, fd: i32) -> Result<Vec<u8>, FfiError> {
    let inst_name = unsafe { inst_name.as_str("inst_name")? };
    let inst_id = resolve_instance_id_by_name(inst_name)?
        .ok_or_else(|| FfiError::not_found(format!("instance not found: {inst_name}")))?;

    ffi_context()?
        .manager
        .attach_tun_fd(inst_id, fd)
        .map_err(|e| FfiError::runtime(format!("failed to set tun fd: {e}")))?;

    Ok(Vec::new())
}
