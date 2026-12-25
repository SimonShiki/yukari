#ifndef YUKARI_FFI_H
#define YUKARI_FFI_H

#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

#define YUKARI_OK 0

#define YUKARI_ERR_INVALID_ARG 1

#define YUKARI_ERR_CONFIG 2

#define YUKARI_ERR_NOT_FOUND 3

#define YUKARI_ERR_AMBIGUOUS 4

#define YUKARI_ERR_RUNTIME 5

#define YUKARI_ERR_PANIC 6

typedef int32_t YukariStatus;

/**
 * Optional notification callback invoked when any instance starts, stops,
 * or emits a runtime event. Pass null to unregister.
 */
typedef void (*YukariEventNotifyCb)(void);

/**
 * Borrowed UTF-8/byte slice passed from the caller for the duration of a call.
 */
typedef struct YukariStr {
  const uint8_t *ptr;
  size_t len;
} YukariStr;

/**
 * Owned byte buffer allocated by `yukari_ffi` and released via `yukari_buf_free`.
 */
typedef struct YukariBuf {
  const uint8_t *ptr;
  size_t len;
} YukariBuf;

/**
 * Unified return value for every FFI operation.
 */
typedef struct YukariResult {
  YukariStatus status;
  struct YukariBuf data;
} YukariResult;

#ifdef __cplusplus
extern "C" {
#endif // __cplusplus

struct YukariResult yukari_parse_config(struct YukariStr cfg);

struct YukariResult yukari_start_instance(struct YukariStr cfg);

struct YukariResult yukari_stop_instances(const struct YukariStr *names, size_t len);

struct YukariResult yukari_stop_all_instances(void);

struct YukariResult yukari_collect_infos(void);

struct YukariResult yukari_collect_instance_info(struct YukariStr name);

struct YukariResult yukari_drain_instance_events(struct YukariStr name,
                                                 uint64_t after_seq,
                                                 size_t limit);

void yukari_set_event_callback(YukariEventNotifyCb cb);

struct YukariResult yukari_recover_system_dns(void);

struct YukariResult yukari_get_mobile_tun_config(const struct YukariStr *names, size_t len);

struct YukariResult yukari_attach_mobile_tun_fd(int32_t fd,
                                                const struct YukariStr *names,
                                                size_t len);

struct YukariResult yukari_call_json_rpc(struct YukariStr service_name,
                                         struct YukariStr method_name,
                                         struct YukariStr domain_name,
                                         struct YukariStr payload_json);

struct YukariResult yukari_probe_nat(const struct YukariStr *udp_servers,
                                     size_t udp_len,
                                     const struct YukariStr *tcp_servers,
                                     size_t tcp_len,
                                     uint32_t timeout_ms);

struct YukariResult yukari_init_logger(struct YukariStr level, bool emit_platform_sink);

struct YukariResult yukari_set_log_level(struct YukariStr level);

struct YukariResult yukari_drain_runtime_logs(uint64_t after_seq, size_t limit);

void yukari_buf_free(struct YukariBuf buf);

#ifdef __cplusplus
}  // extern "C"
#endif  // __cplusplus

#endif  /* YUKARI_FFI_H */
