use std::time::Duration;

use easytier::{
    common::stun::{default_udp_stun_servers, runtime_stun_info_collector},
    proto::common::{NatType, StunInfo},
};
use easytier_core::{connectivity::stun::StunInfoProvider as _, socket::SocketContext};
use serde::Serialize;

use crate::{
    error::FfiError,
    state::ffi_context,
    types::{YukariStr, parse_str_array},
};

const POLL_INTERVAL: Duration = Duration::from_millis(25);

#[derive(Serialize)]
struct ProbeNatResponse {
    udp_nat_type: i32,
    tcp_nat_type: i32,
    public_ip: Vec<String>,
    min_port: u32,
    max_port: u32,
}

impl From<StunInfo> for ProbeNatResponse {
    fn from(info: StunInfo) -> Self {
        Self {
            udp_nat_type: info.udp_nat_type,
            tcp_nat_type: info.tcp_nat_type,
            public_ip: info.public_ip,
            min_port: info.min_port,
            max_port: info.max_port,
        }
    }
}

fn validate_servers(servers: &[String], name: &str) -> Result<(), FfiError> {
    for (index, server) in servers.iter().enumerate() {
        if server.trim().is_empty() {
            return Err(FfiError::invalid_arg(format!(
                "{name}[{index}] must not be empty"
            )));
        }
    }
    Ok(())
}

fn is_complete(info: &StunInfo, probe_tcp: bool) -> bool {
    if info.last_update_time <= 0 {
        return false;
    }
    if !probe_tcp {
        return true;
    }
    let unknown = NatType::Unknown as i32;
    info.udp_nat_type != unknown && info.tcp_nat_type != unknown
}

pub(crate) unsafe fn probe_nat(
    udp_servers: *const YukariStr,
    udp_len: usize,
    tcp_servers: *const YukariStr,
    tcp_len: usize,
    timeout_ms: u32,
) -> Result<Vec<u8>, FfiError> {
    if timeout_ms == 0 {
        return Err(FfiError::invalid_arg("timeout_ms must be greater than 0"));
    }

    let parsed_udp = unsafe { parse_str_array(udp_servers, udp_len, "udp_servers")? };
    let parsed_tcp = unsafe { parse_str_array(tcp_servers, tcp_len, "tcp_servers")? };
    validate_servers(&parsed_udp, "udp_servers")?;
    validate_servers(&parsed_tcp, "tcp_servers")?;

    let custom_udp = !parsed_udp.is_empty();
    let probe_tcp = !parsed_tcp.is_empty();
    let effective_udp = if custom_udp {
        parsed_udp
    } else {
        default_udp_stun_servers()
    };

    let context = ffi_context()?;
    let info = context.runtime.block_on(async {
        let collector = runtime_stun_info_collector(SocketContext::default());
        collector.set_stun_servers(effective_udp);
        collector.set_tcp_stun_servers(parsed_tcp);
        if custom_udp {
            collector.set_stun_servers_v6(Vec::new());
        }

        // First call starts the collector's UDP/TCP probe tasks on this runtime.
        let _ = collector.get_stun_info();

        let wait = async {
            loop {
                let current = collector.get_stun_info();
                if is_complete(&current, probe_tcp) {
                    return current;
                }
                tokio::time::sleep(POLL_INTERVAL).await;
            }
        };

        match tokio::time::timeout(Duration::from_millis(u64::from(timeout_ms)), wait).await {
            Ok(info) => Ok(info),
            Err(_) => {
                let partial = collector.get_stun_info();
                if partial.last_update_time > 0 {
                    Ok(partial)
                } else {
                    Err(FfiError::runtime("STUN NAT probe timed out"))
                }
            }
        }
    })?;

    serde_json::to_vec(&ProbeNatResponse::from(info))
        .map_err(|e| FfiError::runtime(format!("failed to serialize STUN probe result: {e}")))
}
