use std::any::Any;

use crate::types::{
    YUKARI_ERR_AMBIGUOUS, YUKARI_ERR_CONFIG, YUKARI_ERR_INVALID_ARG, YUKARI_ERR_NOT_FOUND,
    YUKARI_ERR_PANIC, YUKARI_ERR_RUNTIME, YukariResult, YukariStatus,
};

#[derive(Debug)]
pub(crate) struct FfiError {
    pub(crate) status: YukariStatus,
    pub(crate) message: String,
}

impl FfiError {
    pub(crate) fn invalid_arg(message: impl Into<String>) -> Self {
        Self {
            status: YUKARI_ERR_INVALID_ARG,
            message: message.into(),
        }
    }

    pub(crate) fn config(message: impl Into<String>) -> Self {
        Self {
            status: YUKARI_ERR_CONFIG,
            message: message.into(),
        }
    }

    pub(crate) fn not_found(message: impl Into<String>) -> Self {
        Self {
            status: YUKARI_ERR_NOT_FOUND,
            message: message.into(),
        }
    }

    pub(crate) fn ambiguous(message: impl Into<String>) -> Self {
        Self {
            status: YUKARI_ERR_AMBIGUOUS,
            message: message.into(),
        }
    }

    pub(crate) fn runtime(message: impl Into<String>) -> Self {
        Self {
            status: YUKARI_ERR_RUNTIME,
            message: message.into(),
        }
    }
}

fn panic_message(payload: &(dyn Any + Send)) -> String {
    if let Some(msg) = payload.downcast_ref::<&str>() {
        format!("panic in yukari_ffi: {msg}")
    } else if let Some(msg) = payload.downcast_ref::<String>() {
        format!("panic in yukari_ffi: {msg}")
    } else {
        "panic in yukari_ffi".to_string()
    }
}

pub(crate) fn guard_result(
    action: impl FnOnce() -> Result<Vec<u8>, FfiError> + std::panic::UnwindSafe,
) -> YukariResult {
    match std::panic::catch_unwind(action) {
        Ok(Ok(bytes)) => YukariResult::ok_bytes(bytes),
        Ok(Err(err)) => YukariResult::err(err.status, err.message),
        Err(payload) => YukariResult::err(YUKARI_ERR_PANIC, panic_message(payload.as_ref())),
    }
}

pub(crate) fn guard_void(action: impl FnOnce() + std::panic::UnwindSafe) {
    let _ = std::panic::catch_unwind(action);
}
