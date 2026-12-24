use std::sync::{Arc, OnceLock};

use easytier::instance::factory::{
    NativeInstanceManager, NativeProcessManagement, native_instance_manager_with_runtime,
    native_process_management,
};
use tokio::runtime::{Builder, Runtime};

use crate::error::FfiError;

pub(crate) struct FfiContext {
    pub(crate) runtime: Runtime,
    pub(crate) manager: Arc<NativeInstanceManager>,
    pub(crate) process_management: NativeProcessManagement,
    pub(crate) events: crate::events::EventHub,
}

impl FfiContext {
    fn try_new() -> Result<Self, String> {
        let runtime = Builder::new_multi_thread()
            .enable_all()
            .build()
            .map_err(|err| format!("failed to build tokio runtime for yukari_ffi: {err}"))?;
        let manager = Arc::new(native_instance_manager_with_runtime(
            runtime.handle().clone(),
        ));
        let process_management = native_process_management(manager.clone(), Arc::new(()));
        let events = crate::events::EventHub::new(runtime.handle());
        Ok(Self {
            runtime,
            manager,
            process_management,
            events,
        })
    }
}

static FFI_CONTEXT: OnceLock<Result<FfiContext, String>> = OnceLock::new();

pub(crate) fn ffi_context() -> Result<&'static FfiContext, FfiError> {
    match FFI_CONTEXT.get_or_init(FfiContext::try_new) {
        Ok(context) => Ok(context),
        Err(message) => Err(FfiError::runtime(message.clone())),
    }
}

pub(crate) fn is_ambiguous_instance_error(message: &str) -> bool {
    message.contains("instances match")
}

pub(crate) fn resolve_instance_id_by_name(inst_name: &str) -> Result<Option<uuid::Uuid>, FfiError> {
    let context = ffi_context()?;
    easytier_core::management::resolve_optional_instance_by_name(
        context.manager.as_ref(),
        inst_name,
    )
    .map(|instance| instance.map(|instance| instance.instance_id()))
    .map_err(|error| {
        let message = error.to_string();
        if is_ambiguous_instance_error(&message) {
            FfiError::ambiguous(message)
        } else {
            FfiError::runtime(message)
        }
    })
}

#[cfg(test)]
pub(crate) fn find_instance_id_by_name(inst_name: &str) -> Option<uuid::Uuid> {
    resolve_instance_id_by_name(inst_name).ok().flatten()
}
