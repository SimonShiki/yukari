use crate::types::{
    YUKARI_ERR_AMBIGUOUS, YUKARI_ERR_CONFIG, YUKARI_ERR_INVALID_ARG, YUKARI_ERR_NOT_FOUND,
    YUKARI_ERR_RUNTIME, YukariResult, YukariStatus,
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

pub(crate) fn into_result(result: Result<Vec<u8>, FfiError>) -> YukariResult {
    match result {
        Ok(bytes) => YukariResult::ok_bytes(bytes),
        Err(err) => YukariResult::err(err.status, err.message),
    }
}
