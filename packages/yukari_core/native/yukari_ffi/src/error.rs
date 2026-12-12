use std::{
    cell::RefCell,
    ffi::{CString, c_char},
};

thread_local! {
    static ERROR_MSG: RefCell<Vec<u8>> = const { RefCell::new(Vec::new()) };
}

pub(crate) fn set_error_msg(msg: &str) {
    ERROR_MSG.with(|cell| {
        let mut buf = cell.borrow_mut();
        buf.clear();
        buf.extend_from_slice(msg.as_bytes());
    });
}

fn thread_local_error_msg() -> Option<String> {
    ERROR_MSG.with(|cell| {
        let buf = cell.borrow();
        if buf.is_empty() {
            None
        } else {
            Some(String::from_utf8_lossy(&buf).into_owned())
        }
    })
}

pub(crate) unsafe fn get_error_msg(out: *mut *const c_char) {
    let cstr = thread_local_error_msg().and_then(|msg| CString::new(msg).ok());
    unsafe {
        *out = match cstr {
            Some(s) => s.into_raw() as *const c_char,
            None => std::ptr::null(),
        };
    }
}

pub(crate) fn free_string(s: *const c_char) {
    if s.is_null() {
        return;
    }
    unsafe {
        let _ = CString::from_raw(s as *mut c_char);
    }
}

pub(crate) fn guard<T>(fallback: T, action: impl FnOnce() -> T + std::panic::UnwindSafe) -> T {
    std::panic::catch_unwind(action).unwrap_or_else(|_| {
        set_error_msg("panic in yukari_ffi");
        fallback
    })
}

#[test]
fn panic_returns_failure() {
    assert_eq!(guard(-1, || panic!("test")), -1);
    assert_eq!(
        thread_local_error_msg().as_deref(),
        Some("panic in yukari_ffi")
    );
}
