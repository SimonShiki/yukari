pub type YukariStatus = i32;

/// Optional notification callback invoked when any instance starts, stops,
/// or emits a runtime event. Pass null to unregister.
pub type YukariEventNotifyCb = Option<unsafe extern "C" fn()>;

pub const YUKARI_OK: YukariStatus = 0;
pub const YUKARI_ERR_INVALID_ARG: YukariStatus = 1;
pub const YUKARI_ERR_CONFIG: YukariStatus = 2;
pub const YUKARI_ERR_NOT_FOUND: YukariStatus = 3;
pub const YUKARI_ERR_AMBIGUOUS: YukariStatus = 4;
pub const YUKARI_ERR_RUNTIME: YukariStatus = 5;
pub const YUKARI_ERR_PANIC: YukariStatus = 6;

use crate::error::FfiError;

/// Borrowed UTF-8/byte slice passed from the caller for the duration of a call.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct YukariStr {
    pub ptr: *const u8,
    pub len: usize,
}

impl YukariStr {
    pub(crate) unsafe fn as_bytes<'a>(self, name: &str) -> Result<&'a [u8], FfiError> {
        if self.len == 0 {
            return Ok(&[]);
        }
        if self.ptr.is_null() {
            return Err(FfiError::invalid_arg(format!("{name} is null")));
        }
        if self.len > isize::MAX as usize {
            return Err(FfiError::invalid_arg(format!("{name} length is invalid")));
        }
        Ok(unsafe { std::slice::from_raw_parts(self.ptr, self.len) })
    }

    pub(crate) unsafe fn as_str<'a>(self, name: &str) -> Result<&'a str, FfiError> {
        let bytes = unsafe { self.as_bytes(name)? };
        std::str::from_utf8(bytes)
            .map_err(|err| FfiError::invalid_arg(format!("{name} is not valid UTF-8: {err}")))
    }

    pub(crate) unsafe fn as_optional_str<'a>(
        self,
        name: &str,
    ) -> Result<Option<&'a str>, FfiError> {
        if self.ptr.is_null() && self.len == 0 {
            return Ok(None);
        }
        unsafe { self.as_str(name) }.map(Some)
    }
}

pub(crate) unsafe fn parse_str_array(
    items: *const YukariStr,
    len: usize,
    name: &str,
) -> Result<Vec<String>, FfiError> {
    if len == 0 {
        return Ok(Vec::new());
    }
    if len > isize::MAX as usize / size_of::<YukariStr>() {
        return Err(FfiError::invalid_arg(format!("invalid {name} length")));
    }
    if items.is_null() {
        return Err(FfiError::invalid_arg(format!("{name} is null")));
    }
    if !(items as usize).is_multiple_of(align_of::<YukariStr>()) {
        return Err(FfiError::invalid_arg(format!(
            "{name} pointer is unaligned"
        )));
    }

    let raw_items = unsafe { std::slice::from_raw_parts(items, len) };
    let mut parsed = Vec::with_capacity(len);
    for (index, item) in raw_items.iter().enumerate() {
        let value = unsafe { item.as_str(&format!("{name}[{index}]"))? };
        parsed.push(value.to_owned());
    }
    Ok(parsed)
}

/// Owned byte buffer allocated by `yukari_ffi` and released via `yukari_buf_free`.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct YukariBuf {
    pub ptr: *const u8,
    pub len: usize,
}

impl YukariBuf {
    pub(crate) const fn empty() -> Self {
        Self {
            ptr: std::ptr::null(),
            len: 0,
        }
    }

    pub(crate) fn from_vec(bytes: Vec<u8>) -> Self {
        if bytes.is_empty() {
            return Self::empty();
        }
        let boxed: Box<[u8]> = bytes.into_boxed_slice();
        let len = boxed.len();
        // Preserve unique write/dealloc provenance through `*mut u8`.
        let ptr = Box::into_raw(boxed) as *mut u8 as *const u8;
        Self { ptr, len }
    }

    pub(crate) unsafe fn free(self) {
        if self.ptr.is_null() || self.len == 0 {
            return;
        }
        let slice_ptr = std::ptr::slice_from_raw_parts_mut(self.ptr as *mut u8, self.len);
        let _ = unsafe { Box::from_raw(slice_ptr) };
    }
}

/// Unified return value for every FFI operation.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct YukariResult {
    pub status: YukariStatus,
    pub data: YukariBuf,
}

impl YukariResult {
    pub(crate) fn ok_bytes(bytes: Vec<u8>) -> Self {
        Self {
            status: YUKARI_OK,
            data: YukariBuf::from_vec(bytes),
        }
    }

    pub(crate) fn err(status: YukariStatus, message: String) -> Self {
        Self {
            status,
            data: YukariBuf::from_vec(message.into_bytes()),
        }
    }
}
