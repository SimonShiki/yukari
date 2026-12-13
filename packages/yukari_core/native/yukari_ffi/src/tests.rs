use std::{sync::mpsc, time::Duration};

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
    let id_c = Uuid::from_u128(3);
    let raw = easytier::instance::factory::MobileTunConfig {
        instance_ids: vec![id_b, id_a],
        addresses: vec!["10.1.0.1/24".to_owned()],
        routes: vec!["10.1.0.0/24".to_owned()],
        dns: Some("100.100.100.101".to_owned()),
        rejected: vec![easytier::instance::factory::MobileTunMemberError {
            instance_id: id_c,
            error: "route conflict".to_owned(),
        }],
    };
    let translated = mobile_tun::translate_mobile_tun_config(
        raw,
        |id| match id {
            id if id == id_a => "alpha".to_owned(),
            id if id == id_b => "beta".to_owned(),
            id if id == id_c => "gamma".to_owned(),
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
        vec![
            mobile_tun::MobileTunMemberErrorPayload {
                instance_name: "missing".to_owned(),
                error: "instance not found".to_owned(),
            },
            mobile_tun::MobileTunMemberErrorPayload {
                instance_name: "gamma".to_owned(),
                error: "route conflict".to_owned(),
            },
        ]
    );
}

#[test]
fn call_json_rpc_returns_logger_response_and_rejects_bad_inputs() {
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
