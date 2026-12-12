#![cfg(feature = "c-abi")]
mod error;
mod instance_api;
mod json_rpc;
mod state;
mod strings;
mod types;

#[cfg(test)]
mod tests;

pub use types::KeyValuePair;

use std::ffi::{c_char, c_int};

#[unsafe(no_mangle)]
pub unsafe extern "C" fn parse_config(cfg_str: *const c_char) -> c_int {
    crate::error::guard(-1, || unsafe { instance_api::parse_config(cfg_str) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn run_network_instance(cfg_str: *const c_char) -> c_int {
    crate::error::guard(-1, || unsafe {
        instance_api::run_network_instance(cfg_str)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn retain_network_instance(
    inst_names: *const *const c_char,
    length: usize,
) -> c_int {
    crate::error::guard(-1, || unsafe {
        instance_api::retain_network_instance(inst_names, length)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn delete_network_instance(
    inst_names: *const *const c_char,
    length: usize,
) -> c_int {
    crate::error::guard(-1, || unsafe {
        instance_api::delete_network_instance(inst_names, length)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn list_instance(infos: *mut KeyValuePair, max_length: usize) -> c_int {
    crate::error::guard(-1, || unsafe {
        instance_api::list_instance(infos, max_length)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn collect_network_infos(
    infos: *mut KeyValuePair,
    max_length: usize,
) -> c_int {
    crate::error::guard(-1, || unsafe {
        instance_api::collect_network_infos(infos, max_length)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn set_tun_fd(inst_name: *const c_char, fd: c_int) -> c_int {
    crate::error::guard(-1, || unsafe { instance_api::set_tun_fd(inst_name, fd) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn call_json_rpc(
    service_name: *const c_char,
    method_name: *const c_char,
    domain_name: *const c_char,
    payload_json: *const c_char,
    out_response_json: *mut *const c_char,
) -> c_int {
    crate::error::guard(-1, || unsafe {
        json_rpc::call_json_rpc(
            service_name,
            method_name,
            domain_name,
            payload_json,
            out_response_json,
        )
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn get_error_msg(out: *mut *const c_char) {
    crate::error::guard((), || {
        if out.is_null() {
            return;
        }
        unsafe { error::get_error_msg(out) }
    })
}

#[unsafe(no_mangle)]
pub extern "C" fn free_string(s: *const c_char) {
    crate::error::guard((), || error::free_string(s))
}
