mod error;
mod events;
mod instance_api;
mod json_rpc;
mod logger;
mod logger_sink;
mod mobile_tun;
mod state;
mod stun;
mod types;

#[cfg(test)]
mod tests;

pub use types::{
    YUKARI_ERR_AMBIGUOUS, YUKARI_ERR_CONFIG, YUKARI_ERR_INVALID_ARG, YUKARI_ERR_NOT_FOUND,
    YUKARI_ERR_PANIC, YUKARI_ERR_RUNTIME, YUKARI_OK, YukariBuf, YukariEventNotifyCb, YukariResult,
    YukariStatus, YukariStr,
};

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_parse_config(cfg: YukariStr) -> YukariResult {
    crate::error::guard_result(|| unsafe { instance_api::parse_config(cfg) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_start_instance(cfg: YukariStr) -> YukariResult {
    crate::error::guard_result(|| unsafe { instance_api::start_instance(cfg) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_stop_instances(
    names: *const YukariStr,
    len: usize,
) -> YukariResult {
    crate::error::guard_result(|| unsafe { instance_api::stop_instances(names, len) })
}

#[unsafe(no_mangle)]
pub extern "C" fn yukari_stop_all_instances() -> YukariResult {
    crate::error::guard_result(instance_api::stop_all_instances)
}

#[unsafe(no_mangle)]
pub extern "C" fn yukari_collect_infos() -> YukariResult {
    crate::error::guard_result(instance_api::collect_infos)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_collect_instance_info(name: YukariStr) -> YukariResult {
    crate::error::guard_result(|| unsafe { instance_api::collect_instance_info(name) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_drain_instance_events(
    name: YukariStr,
    after_seq: u64,
    limit: usize,
) -> YukariResult {
    crate::error::guard_result(|| unsafe { events::drain_instance_events(name, after_seq, limit) })
}

#[unsafe(no_mangle)]
pub extern "C" fn yukari_set_event_callback(cb: YukariEventNotifyCb) {
    crate::error::guard_void(|| events::set_event_callback(cb))
}

#[unsafe(no_mangle)]
pub extern "C" fn yukari_recover_system_dns() -> YukariResult {
    crate::error::guard_result(instance_api::recover_system_dns)
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_get_mobile_tun_config(
    names: *const YukariStr,
    len: usize,
) -> YukariResult {
    crate::error::guard_result(|| unsafe { mobile_tun::get_mobile_tun_config(names, len) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_attach_mobile_tun_fd(
    fd: i32,
    names: *const YukariStr,
    len: usize,
) -> YukariResult {
    crate::error::guard_result(|| unsafe { mobile_tun::attach_mobile_tun_fd(fd, names, len) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_call_json_rpc(
    service_name: YukariStr,
    method_name: YukariStr,
    domain_name: YukariStr,
    payload_json: YukariStr,
) -> YukariResult {
    crate::error::guard_result(|| unsafe {
        json_rpc::call_json_rpc(service_name, method_name, domain_name, payload_json)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_probe_nat(
    udp_servers: *const YukariStr,
    udp_len: usize,
    tcp_servers: *const YukariStr,
    tcp_len: usize,
    timeout_ms: u32,
) -> YukariResult {
    crate::error::guard_result(|| unsafe {
        stun::probe_nat(udp_servers, udp_len, tcp_servers, tcp_len, timeout_ms)
    })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_init_logger(
    level: YukariStr,
    emit_platform_sink: bool,
) -> YukariResult {
    crate::error::guard_result(|| unsafe { logger::init_logger(level, emit_platform_sink) })
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_set_log_level(level: YukariStr) -> YukariResult {
    crate::error::guard_result(|| unsafe { logger::set_log_level(level) })
}

#[unsafe(no_mangle)]
pub extern "C" fn yukari_drain_runtime_logs(after_seq: u64, limit: usize) -> YukariResult {
    crate::error::guard_result(|| logger::drain_runtime_logs(after_seq, limit))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn yukari_buf_free(buf: YukariBuf) {
    crate::error::guard_void(|| unsafe { buf.free() })
}
