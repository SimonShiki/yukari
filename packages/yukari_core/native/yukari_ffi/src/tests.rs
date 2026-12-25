use std::{
    sync::{
        atomic::{AtomicUsize, Ordering},
        mpsc,
    },
    time::{Duration, Instant},
};

use easytier::common::config::{ConfigFileControl, ConfigLoader as _, TomlConfigLoader};
use serde_json::Value;
use uuid::Uuid;

use crate::{
    error::guard_result,
    state::{ffi_context, find_instance_id_by_name},
    *,
};

fn str_arg(value: &str) -> YukariStr {
    YukariStr {
        ptr: value.as_ptr(),
        len: value.len(),
    }
}

static LOGGER_TEST_LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());

struct LoggerLevelGuard;

impl Drop for LoggerLevelGuard {
    fn drop(&mut self) {
        let _ = take_result_bytes(unsafe { yukari_set_log_level(str_arg("info")) });
    }
}

fn null_str() -> YukariStr {
    YukariStr {
        ptr: std::ptr::null(),
        len: 0,
    }
}

fn take_result_bytes(result: YukariResult) -> Result<Vec<u8>, (YukariStatus, String)> {
    let bytes = if result.data.len == 0 || result.data.ptr.is_null() {
        Vec::new()
    } else {
        unsafe { std::slice::from_raw_parts(result.data.ptr, result.data.len) }.to_vec()
    };
    unsafe { yukari_buf_free(result.data) };
    if result.status == YUKARI_OK {
        Ok(bytes)
    } else {
        Err((
            result.status,
            String::from_utf8_lossy(&bytes).into_owned(),
        ))
    }
}

#[test]
fn parse_config_validates_toml_utf8_and_null_pointers() {
    let valid = r#"
        inst_name = "test"
        network = "test_network"
    "#;
    assert!(take_result_bytes(unsafe { yukari_parse_config(str_arg(valid)) }).is_ok());

    let (status, msg) =
        take_result_bytes(unsafe { yukari_parse_config(str_arg("invalid = [")) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_CONFIG);
    assert!(msg.contains("failed to parse config"));

    let invalid_utf8 = YukariStr {
        ptr: [0xff, 0xfe].as_ptr(),
        len: 2,
    };
    let (status, msg) =
        take_result_bytes(unsafe { yukari_parse_config(invalid_utf8) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("not valid UTF-8"));

    let null_nonzero = YukariStr {
        ptr: std::ptr::null(),
        len: 4,
    };
    let (status, msg) =
        take_result_bytes(unsafe { yukari_parse_config(null_nonzero) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("cfg is null"));
}

#[test]
fn parse_config_runs_easytier_semantic_validators() {
    for (case, config) in [
        ("udp fec mtu", "[flags]\nenable_udp_fec = true\nmtu = 32\n"),
        (
            "managed credentials without secret",
            "[network_identity]\nnetwork_name = \"mesh\"\n\n[secure_mode]\nenabled = true\n\n[[managed_credentials]]\ncredential_id = \"c1\"\ncredential_secret = \"secret\"\nexpiry_unix = 2000000000\n",
        ),
        (
            "invalid dns rdata",
            "[dns]\ndomain = \"mesh.test.\"\n\n[[dns.zone]]\norigin = \"example.test.\"\n\n[[dns.zone.records]]\nname = \"a\"\ntype = \"A\"\nvalue = \"not-an-ip\"\n",
        ),
        ("invalid tcp whitelist", "tcp_whitelist = [\"9000-8000\"]\n"),
    ] {
        let (status, _) =
            take_result_bytes(unsafe { yukari_parse_config(str_arg(config)) }).unwrap_err();
        assert_eq!(status, YUKARI_ERR_CONFIG, "expected rejection for {case}");
    }
}

#[test]
fn start_collect_stop_and_stop_all_lifecycle() {
    let id_a = Uuid::new_v4();
    let id_b = Uuid::new_v4();
    let name_a = format!("yukari-ffi-a-{id_a}");
    let name_b = format!("yukari-ffi-b-{id_b}");
    let cfg_a = format!("instance_name = \"{name_a}\"\nflags.no_tun = true\n");
    let cfg_b = format!("instance_name = \"{name_b}\"\nflags.no_tun = true\n");

    assert!(take_result_bytes(unsafe { yukari_start_instance(str_arg(&cfg_a)) }).is_ok());
    assert!(take_result_bytes(unsafe { yukari_start_instance(str_arg(&cfg_b)) }).is_ok());

    let collected_bytes = take_result_bytes(yukari_collect_infos()).unwrap();
    let collected: Value = serde_json::from_slice(&collected_bytes).unwrap();
    let obj = collected.as_object().unwrap();
    assert!(obj.contains_key(&name_a));
    assert!(obj.contains_key(&name_b));

    let stop_a = [str_arg(&name_a)];
    assert!(
        take_result_bytes(unsafe { yukari_stop_instances(stop_a.as_ptr(), stop_a.len()) }).is_ok()
    );
    assert!(find_instance_id_by_name(&name_a).is_none());
    assert!(find_instance_id_by_name(&name_b).is_some());

    assert!(take_result_bytes(yukari_stop_all_instances()).is_ok());
    assert!(find_instance_id_by_name(&name_b).is_none());
}

#[test]
fn mobile_tun_validates_inputs_reports_non_mobile_and_translates_config() {
    let (status, msg) =
        take_result_bytes(unsafe { yukari_get_mobile_tun_config(std::ptr::null(), 1) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("names is null"));

    let (status, msg) =
        take_result_bytes(unsafe { yukari_attach_mobile_tun_fd(7, std::ptr::null(), 1) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("names is null"));

    let names = [str_arg("alpha")];
    let (status, msg) =
        take_result_bytes(unsafe { yukari_get_mobile_tun_config(names.as_ptr(), names.len()) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_RUNTIME);
    assert!(msg.contains("mobile"));

    let (status, msg) =
        take_result_bytes(unsafe { yukari_attach_mobile_tun_fd(7, names.as_ptr(), names.len()) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_RUNTIME);
    assert!(msg.contains("mobile"));

    let id_a = Uuid::from_u128(1);
    let id_b = Uuid::from_u128(2);
    let raw = easytier::instance::factory::MobileTunConfig {
        instance_ids: vec![id_b, id_a],
        addresses: vec!["10.1.0.1/24".to_owned()],
        routes: vec!["10.1.0.0/24".to_owned()],
        dns: Some("100.100.100.101".to_owned()),
        rejected: Vec::new(),
    };
    let translated = mobile_tun::translate_mobile_tun_config(
        raw,
        |id| match id {
            id if id == id_a => "alpha".to_owned(),
            id if id == id_b => "beta".to_owned(),
            other => other.to_string(),
        },
        vec![mobile_tun::MobileTunMemberErrorPayload {
            instance_name: "missing".to_owned(),
            error: "instance not found".to_owned(),
        }],
    );
    assert_eq!(translated.instance_names, vec!["beta", "alpha"]);
    assert_eq!(translated.addresses, vec!["10.1.0.1/24"]);
    assert_eq!(translated.routes, vec!["10.1.0.0/24"]);
    assert_eq!(translated.dns.as_deref(), Some("100.100.100.101"));
    assert_eq!(
        translated.rejected,
        vec![mobile_tun::MobileTunMemberErrorPayload {
            instance_name: "missing".to_owned(),
            error: "instance not found".to_owned(),
        }]
    );
}

#[test]
fn call_json_rpc_returns_logger_response_and_rejects_bad_inputs() {
    let _lock = LOGGER_TEST_LOCK
        .lock()
        .unwrap_or_else(|err| err.into_inner());
    let _guard = LoggerLevelGuard;
    let _ = take_result_bytes(unsafe { yukari_set_log_level(str_arg("info")) });
    let bytes = take_result_bytes(unsafe {
        yukari_call_json_rpc(
            str_arg("api.logger.LoggerRpcService"),
            str_arg("get_logger_config"),
            null_str(),
            str_arg("{}"),
        )
    })
    .unwrap();
    let response: Value = serde_json::from_slice(&bytes).unwrap();
    assert!(response.get("level").is_some());

    let (status, msg) = take_result_bytes(unsafe {
        yukari_call_json_rpc(
            str_arg("api.manage.WebClientService"),
            str_arg("list_network_instance"),
            null_str(),
            str_arg("{}"),
        )
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_RUNTIME);
    assert!(msg.contains("not exposed"));

    let (status, msg) = take_result_bytes(unsafe {
        yukari_call_json_rpc(
            str_arg("api.logger.LoggerRpcService"),
            str_arg("get_logger_config"),
            null_str(),
            str_arg("{"),
        )
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("failed to parse payload_json"));
}

#[test]
fn stop_instances_validates_inputs_and_rejects_ambiguous_names() {
    assert!(take_result_bytes(unsafe { yukari_stop_instances(std::ptr::null(), 0) }).is_ok());

    let (status, msg) =
        take_result_bytes(unsafe { yukari_stop_instances(std::ptr::null(), 1) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("names is null"));

    let bad_item = [YukariStr {
        ptr: std::ptr::null(),
        len: 1,
    }];
    let (status, _) =
        take_result_bytes(unsafe { yukari_stop_instances(bad_item.as_ptr(), bad_item.len()) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);

    let duplicate_name = format!("duplicate-{}", Uuid::new_v4());
    let instance_ids = [Uuid::new_v4(), Uuid::new_v4()];
    let context = ffi_context().unwrap();
    for instance_id in instance_ids {
        let config = TomlConfigLoader::default();
        config.set_id(instance_id);
        config.set_inst_name(duplicate_name.clone());
        context
            .manager
            .run_network_instance(config, ConfigFileControl::STATIC_CONFIG)
            .unwrap();
    }

    let names = [str_arg(&duplicate_name)];
    let (status, msg) =
        take_result_bytes(unsafe { yukari_stop_instances(names.as_ptr(), names.len()) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_AMBIGUOUS);
    assert!(msg.contains("2 instances match"));
    assert!(
        instance_ids
            .iter()
            .all(|id| context.manager.instance(*id).is_some())
    );

    context
        .runtime
        .block_on(
            context
                .process_management
                .delete_owned_network_instances(instance_ids.to_vec()),
        )
        .unwrap();
}

#[test]
fn ffi_process_management_uses_manager_mutation_lock() {
    let context = ffi_context().unwrap();
    let manager_guard = context.manager.mutation_lock().blocking_lock_owned();
    let (done_tx, done_rx) = mpsc::channel();
    let waiter = std::thread::spawn(move || {
        let context = ffi_context().unwrap();
        context
            .runtime
            .block_on(
                context
                    .process_management
                    .delete_owned_network_instances(Vec::new()),
            )
            .unwrap();
        done_tx.send(()).unwrap();
    });

    assert!(done_rx.recv_timeout(Duration::from_millis(100)).is_err());
    drop(manager_guard);
    done_rx.recv_timeout(Duration::from_secs(5)).unwrap();
    waiter.join().unwrap();
}

#[test]
fn buf_free_ignores_empty_and_null_and_guard_preserves_panic_message() {
    unsafe {
        yukari_buf_free(YukariBuf::empty());
        yukari_buf_free(YukariBuf {
            ptr: [1u8, 2, 3].as_ptr(),
            len: 0,
        });
    }

    let (status, msg) =
        take_result_bytes(guard_result(|| panic!("boom in ffi"))).unwrap_err();
    assert_eq!(status, YUKARI_ERR_PANIC);
    assert!(msg.contains("boom in ffi"));
}

#[test]
fn recover_system_dns_is_safe_noop_without_recovery_state() {
    assert!(take_result_bytes(yukari_recover_system_dns()).is_ok());
}

#[test]
fn collect_instance_info_lifecycle() {
    let name_a = format!("yukari-ffi-info-a-{}", Uuid::new_v4());
    let name_b = format!("yukari-ffi-info-b-{}", Uuid::new_v4());
    let cfg_a = format!("instance_name = \"{name_a}\"\nflags.no_tun = true\n");
    let cfg_b = format!("instance_name = \"{name_b}\"\nflags.no_tun = true\n");

    let null_nonzero = YukariStr {
        ptr: std::ptr::null(),
        len: 4,
    };
    let (status, _) =
        take_result_bytes(unsafe { yukari_collect_instance_info(null_nonzero) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);

    let (status, _) =
        take_result_bytes(unsafe { yukari_collect_instance_info(str_arg(&name_a)) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_NOT_FOUND);

    assert!(take_result_bytes(unsafe { yukari_start_instance(str_arg(&cfg_a)) }).is_ok());
    assert!(take_result_bytes(unsafe { yukari_start_instance(str_arg(&cfg_b)) }).is_ok());

    let info_bytes =
        take_result_bytes(unsafe { yukari_collect_instance_info(str_arg(&name_a)) }).unwrap();
    let info: Value = serde_json::from_slice(&info_bytes).unwrap();
    assert!(info.get("running").is_some());

    let stop_a = [str_arg(&name_a)];
    assert!(
        take_result_bytes(unsafe { yukari_stop_instances(stop_a.as_ptr(), stop_a.len()) }).is_ok()
    );
    let (status, _) =
        take_result_bytes(unsafe { yukari_collect_instance_info(str_arg(&name_a)) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_NOT_FOUND);
    assert!(take_result_bytes(unsafe { yukari_collect_instance_info(str_arg(&name_b)) }).is_ok());

    let stop_b = [str_arg(&name_b)];
    assert!(
        take_result_bytes(unsafe { yukari_stop_instances(stop_b.as_ptr(), stop_b.len()) }).is_ok()
    );
}

#[test]
fn event_ring_buffer_drain_cursor_cap_and_dropped() {
    let mut buffer = events::InstanceEventBuffer::default();
    let total = (events::EVENT_BUFFER_CAPACITY + 5) as u64;
    for i in 0..total {
        buffer.push(easytier::common::global_ctx::GlobalCtxEvent::PeerAdded(
            i as u32,
        ));
    }

    let overflow = buffer.drain(0, 10);
    assert_eq!(overflow.latest_seq, total);
    assert!(overflow.dropped);
    assert_eq!(overflow.events.len(), 10);
    assert_eq!(overflow.events.first().unwrap().seq, 6);
    assert_eq!(overflow.events.last().unwrap().seq, 15);

    let next_page = buffer.drain(15, 10);
    assert!(!next_page.dropped);
    assert_eq!(next_page.events.first().unwrap().seq, 16);
    assert_eq!(next_page.events.last().unwrap().seq, 25);

    let caught_up = buffer.drain(total, 10);
    assert!(!caught_up.dropped);
    assert!(caught_up.events.is_empty());

    let zero_limit = buffer.drain(15, 0);
    assert!(!zero_limit.dropped);
    assert!(zero_limit.events.is_empty());

    buffer.record_lag(5);
    let lagged = buffer.drain(total, 10);
    assert!(lagged.dropped);
    assert_eq!(lagged.latest_seq, total + 5);
}

#[test]
fn drain_instance_events_notifies_callback_and_cleans_up_on_stop() {
    static NOTIFY_COUNT: AtomicUsize = AtomicUsize::new(0);

    unsafe extern "C" fn on_event() {
        NOTIFY_COUNT.fetch_add(1, Ordering::SeqCst);
    }

    struct CallbackGuard;
    impl Drop for CallbackGuard {
        fn drop(&mut self) {
            yukari_set_event_callback(None);
        }
    }

    NOTIFY_COUNT.store(0, Ordering::SeqCst);
    yukari_set_event_callback(Some(on_event));
    let _guard = CallbackGuard;

    let name = format!("yukari-ffi-evt-{}", Uuid::new_v4());
    let cfg = format!("instance_name = \"{name}\"\nflags.no_tun = true\n");
    assert!(take_result_bytes(unsafe { yukari_start_instance(str_arg(&cfg)) }).is_ok());
    let instance_id = find_instance_id_by_name(&name).unwrap();

    let deadline = Instant::now() + Duration::from_secs(5);
    let context = ffi_context().unwrap();
    while Instant::now() < deadline {
        if context
            .manager
            .instance(instance_id)
            .is_some_and(|inst| inst.is_ready())
        {
            break;
        }
        std::thread::sleep(Duration::from_millis(20));
    }

    let patch_payload = serde_json::json!({
        "instance": { "instance_selector": { "name": name } },
        "patch": { "hostname": "patched" }
    })
    .to_string();
    assert!(
        take_result_bytes(unsafe {
            yukari_call_json_rpc(
                str_arg("api.config.ConfigRpcService"),
                str_arg("PatchConfig"),
                null_str(),
                str_arg(&patch_payload),
            )
        })
        .is_ok()
    );

    let mut latest_seq = 0u64;
    let mut saw_patched = false;
    let deadline = Instant::now() + Duration::from_secs(5);
    while Instant::now() < deadline && !saw_patched {
        let bytes =
            take_result_bytes(unsafe { yukari_drain_instance_events(str_arg(&name), 0, 200) })
                .unwrap();
        let drained: Value = serde_json::from_slice(&bytes).unwrap();
        latest_seq = drained["latest_seq"].as_u64().unwrap();
        for entry in drained["events"].as_array().unwrap() {
            assert!(entry["seq"].as_u64().unwrap() >= 1);
            assert!(entry["timestamp_ms"].as_i64().unwrap() > 0);
            if entry["event"].get("ConfigPatched").is_some() {
                saw_patched = true;
            }
        }
        if !saw_patched {
            std::thread::sleep(Duration::from_millis(20));
        }
    }
    assert!(saw_patched);
    assert!(latest_seq >= 1);
    assert!(NOTIFY_COUNT.load(Ordering::SeqCst) >= 1);

    let empty_bytes = take_result_bytes(unsafe {
        yukari_drain_instance_events(str_arg(&name), latest_seq, 200)
    })
    .unwrap();
    let empty: Value = serde_json::from_slice(&empty_bytes).unwrap();
    assert!(!empty["dropped"].as_bool().unwrap());
    assert!(empty["events"].as_array().unwrap().is_empty());

    let stop = [str_arg(&name)];
    assert!(take_result_bytes(unsafe { yukari_stop_instances(stop.as_ptr(), stop.len()) }).is_ok());

    let (status, _) =
        take_result_bytes(unsafe { yukari_drain_instance_events(str_arg(&name), 0, 200) })
            .unwrap_err();
    assert_eq!(status, YUKARI_ERR_NOT_FOUND);
    assert!(!ffi_context().unwrap().events.has_instance(instance_id));
}

#[test]
fn probe_nat_validates_arguments() {
    let (status, msg) = take_result_bytes(unsafe {
        yukari_probe_nat(std::ptr::null(), 0, std::ptr::null(), 0, 0)
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("timeout_ms"));

    let (status, msg) = take_result_bytes(unsafe {
        yukari_probe_nat(std::ptr::null(), 1, std::ptr::null(), 0, 1000)
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("udp_servers is null"));

    let (status, msg) = take_result_bytes(unsafe {
        yukari_probe_nat(std::ptr::null(), 0, std::ptr::null(), 1, 1000)
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("tcp_servers is null"));

    let invalid_utf8 = [YukariStr {
        ptr: [0xff, 0xfe].as_ptr(),
        len: 2,
    }];
    let (status, msg) = take_result_bytes(unsafe {
        yukari_probe_nat(invalid_utf8.as_ptr(), 1, std::ptr::null(), 0, 1000)
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("not valid UTF-8"));

    let blank = [str_arg("   ")];
    let (status, msg) = take_result_bytes(unsafe {
        yukari_probe_nat(blank.as_ptr(), 1, std::ptr::null(), 0, 1000)
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    assert!(msg.contains("must not be empty"));
}

#[test]
fn probe_nat_times_out_when_server_is_silent() {
    let silent = std::net::UdpSocket::bind("127.0.0.1:0").unwrap();
    let addr = silent.local_addr().unwrap().to_string();
    let udp = [str_arg(&addr)];

    let started = Instant::now();
    let (status, msg) = take_result_bytes(unsafe {
        yukari_probe_nat(udp.as_ptr(), udp.len(), std::ptr::null(), 0, 100)
    })
    .unwrap_err();
    assert_eq!(status, YUKARI_ERR_RUNTIME);
    assert!(msg.contains("timed out"));
    assert!(started.elapsed() < Duration::from_secs(2));
}

#[test]
fn runtime_log_buffer_drain_cursor_cap_and_dropped() {
    let mut buffer = logger::RuntimeLogBuffer::new();
    let total = (logger::RUNTIME_LOG_BUFFER_CAPACITY + 5) as u64;
    for i in 0..total {
        buffer.push(1000 + i as i64, log::Level::Info, "test::buf", &format!("msg-{i}"));
    }

    let overflow = buffer.drain(0, 10);
    assert_eq!(overflow.latest_seq, total);
    assert!(overflow.dropped);
    assert_eq!(overflow.entries.len(), 10);
    assert_eq!(overflow.entries.first().unwrap().seq, 6);
    assert_eq!(overflow.entries.last().unwrap().seq, 15);

    let next_page = buffer.drain(15, 10);
    assert!(!next_page.dropped);
    assert_eq!(next_page.entries.first().unwrap().seq, 16);
    assert_eq!(next_page.entries.last().unwrap().seq, 25);

    let caught_up = buffer.drain(total, 10);
    assert!(!caught_up.dropped);
    assert!(caught_up.entries.is_empty());

    let zero_limit = buffer.drain(15, 0);
    assert!(!zero_limit.dropped);
    assert!(zero_limit.entries.is_empty());

    let max_cursor = buffer.drain(u64::MAX, 10);
    assert!(!max_cursor.dropped);
    assert!(max_cursor.entries.is_empty());
}

#[test]
fn logger_init_level_control_drain_and_rpc_lifecycle() {
    let _lock = LOGGER_TEST_LOCK
        .lock()
        .unwrap_or_else(|err| err.into_inner());
    let _guard = LoggerLevelGuard;

    let (status, _) =
        take_result_bytes(unsafe { yukari_init_logger(str_arg("bogus"), false) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);
    let (status, _) =
        take_result_bytes(unsafe { yukari_set_log_level(str_arg("bogus")) }).unwrap_err();
    assert_eq!(status, YUKARI_ERR_INVALID_ARG);

    assert!(take_result_bytes(unsafe { yukari_init_logger(str_arg("info"), false) }).is_ok());
    assert!(take_result_bytes(unsafe { yukari_init_logger(str_arg("warn"), false) }).is_ok());
    let cfg_bytes = take_result_bytes(unsafe {
        yukari_call_json_rpc(
            str_arg("api.logger.LoggerRpcService"),
            str_arg("get_logger_config"),
            null_str(),
            str_arg("{}"),
        )
    })
    .unwrap();
    let cfg: Value = serde_json::from_slice(&cfg_bytes).unwrap();
    assert_eq!(cfg["level"], "WARNING");

    assert!(take_result_bytes(unsafe { yukari_set_log_level(str_arg("info")) }).is_ok());
    let marker = Uuid::new_v4().to_string();
    let initial: Value =
        serde_json::from_slice(&take_result_bytes(yukari_drain_runtime_logs(0, 0)).unwrap())
            .unwrap();
    let start_seq = initial["latest_seq"].as_u64().unwrap();

    let t_info = format!("tracing-info-{marker}");
    let l_info = format!("log-info-{marker}");
    let t_debug = format!("tracing-debug-{marker}");
    let l_debug = format!("log-debug-{marker}");
    tracing::info!(target: "yukari_test", answer = 7, "{t_info}");
    log::info!(target: "yukari_test", "{l_info}");
    tracing::debug!(target: "yukari_test", "{t_debug}");
    log::debug!(target: "yukari_test", "{l_debug}");

    let drained_info: Value = serde_json::from_slice(
        &take_result_bytes(yukari_drain_runtime_logs(start_seq, 200)).unwrap(),
    )
    .unwrap();
    let entries_info = drained_info["entries"].as_array().unwrap();
    assert_eq!(
        entries_info
            .iter()
            .filter(|e| e["message"].as_str().is_some_and(|m| m.contains(&t_info)))
            .count(),
        1
    );
    assert_eq!(
        entries_info
            .iter()
            .filter(|e| e["message"].as_str().is_some_and(|m| m.contains(&l_info)))
            .count(),
        1
    );
    assert!(
        !entries_info
            .iter()
            .any(|e| e["message"].as_str().is_some_and(|m| m.contains(&t_debug)))
    );
    assert!(
        !entries_info
            .iter()
            .any(|e| e["message"].as_str().is_some_and(|m| m.contains(&l_debug)))
    );

    let after_info_seq = drained_info["latest_seq"].as_u64().unwrap();
    assert!(take_result_bytes(unsafe { yukari_set_log_level(str_arg("debug")) }).is_ok());
    tracing::debug!(target: "yukari_test", "{t_debug}");
    log::debug!(target: "yukari_test", "{l_debug}");

    let drained_debug: Value = serde_json::from_slice(
        &take_result_bytes(yukari_drain_runtime_logs(after_info_seq, 200)).unwrap(),
    )
    .unwrap();
    let entries_debug = drained_debug["entries"].as_array().unwrap();
    for needle in [&t_debug, &l_debug] {
        let entry = entries_debug
            .iter()
            .find(|e| e["message"].as_str().is_some_and(|m| m.contains(needle)))
            .expect("debug record should be captured");
        assert!(entry["seq"].as_u64().unwrap() > after_info_seq);
        assert!(entry["timestamp_ms"].as_i64().unwrap() > 0);
        assert_eq!(entry["level"], "debug");
        assert_eq!(entry["target"], "yukari_test");
    }

    let after_debug_seq = drained_debug["latest_seq"].as_u64().unwrap();
    assert!(take_result_bytes(unsafe { yukari_set_log_level(str_arg("off")) }).is_ok());
    tracing::error!(target: "yukari_test", "off-tracing-error-{marker}");
    log::error!(target: "yukari_test", "off-log-error-{marker}");
    let drained_off: Value = serde_json::from_slice(
        &take_result_bytes(yukari_drain_runtime_logs(after_debug_seq, 200)).unwrap(),
    )
    .unwrap();
    assert!(
        !drained_off["entries"]
            .as_array()
            .unwrap()
            .iter()
            .any(|e| e["message"].as_str().is_some_and(|m| m.contains(&marker)))
    );

    let after_off_seq = drained_off["latest_seq"].as_u64().unwrap();
    assert!(
        take_result_bytes(unsafe {
            yukari_call_json_rpc(
                str_arg("api.logger.LoggerRpcService"),
                str_arg("set_logger_config"),
                null_str(),
                str_arg(r#"{"level":"TRACE"}"#),
            )
        })
        .is_ok()
    );
    let trace_cfg: Value = serde_json::from_slice(
        &take_result_bytes(unsafe {
            yukari_call_json_rpc(
                str_arg("api.logger.LoggerRpcService"),
                str_arg("get_logger_config"),
                null_str(),
                str_arg("{}"),
            )
        })
        .unwrap(),
    )
    .unwrap();
    assert_eq!(trace_cfg["level"], "TRACE");

    let t_trace = format!("tracing-trace-{marker}");
    tracing::trace!(target: "yukari_test", "{t_trace}");
    let drained_trace: Value = serde_json::from_slice(
        &take_result_bytes(yukari_drain_runtime_logs(after_off_seq, 200)).unwrap(),
    )
    .unwrap();
    assert!(
        drained_trace["entries"]
            .as_array()
            .unwrap()
            .iter()
            .any(|e| e["level"] == "trace"
                && e["message"].as_str().is_some_and(|m| m.contains(&t_trace)))
    );

    assert!(
        take_result_bytes(unsafe {
            yukari_call_json_rpc(
                str_arg("api.logger.LoggerRpcService"),
                str_arg("set_logger_config"),
                null_str(),
                str_arg(r#"{"level":"DISABLED"}"#),
            )
        })
        .is_ok()
    );
    let disabled_cfg: Value = serde_json::from_slice(
        &take_result_bytes(unsafe {
            yukari_call_json_rpc(
                str_arg("api.logger.LoggerRpcService"),
                str_arg("get_logger_config"),
                null_str(),
                str_arg("{}"),
            )
        })
        .unwrap(),
    )
    .unwrap();
    assert!(
        disabled_cfg.get("level").is_none() || disabled_cfg["level"] == "DISABLED",
        "unexpected disabled level payload: {disabled_cfg}"
    );
}
