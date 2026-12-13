use std::sync::Arc;

use crate::{error::FfiError, state::ffi_context, types::YukariStr};

pub(crate) unsafe fn call_json_rpc(
    service_name: YukariStr,
    method_name: YukariStr,
    domain_name: YukariStr,
    payload_json: YukariStr,
) -> Result<Vec<u8>, FfiError> {
    let service_name = unsafe { service_name.as_str("service_name")? };
    let method_name = unsafe { method_name.as_str("method_name")? };
    let domain_name = unsafe { domain_name.as_optional_str("domain_name")? };
    let payload_bytes = unsafe { payload_json.as_bytes("payload_json")? };

    let payload = serde_json::from_slice::<serde_json::Value>(payload_bytes)
        .map_err(|err| FfiError::invalid_arg(format!("failed to parse payload_json: {err}")))?;

    let context = ffi_context()?;
    let response = context
        .runtime
        .block_on(easytier_core::management::call_management_json_rpc(
            &context.manager,
            Arc::new(easytier::rpc_service::logger::NativeLoggerControl),
            service_name,
            method_name,
            domain_name,
            payload,
        ))
        .map_err(|err| FfiError::runtime(format!("RPC Error: {err}")))?;

    serde_json::to_vec(&response)
        .map_err(|err| FfiError::runtime(format!("failed to serialize RPC response: {err}")))
}
