#ifndef YUKARI_FFI_H
#define YUKARI_FFI_H

#include <stdarg.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>

typedef struct KeyValuePair {
  const char *key;
  const char *value;
} KeyValuePair;

#ifdef __cplusplus
extern "C" {
#endif // __cplusplus

int parse_config(const char *cfg_str);

int run_network_instance(const char *cfg_str);

int retain_network_instance(const char *const *inst_names, size_t length);

int delete_network_instance(const char *const *inst_names, size_t length);

int list_instance(struct KeyValuePair *infos, size_t max_length);

int collect_network_infos(struct KeyValuePair *infos, size_t max_length);

int set_tun_fd(const char *inst_name, int fd);

int call_json_rpc(const char *service_name,
                  const char *method_name,
                  const char *domain_name,
                  const char *payload_json,
                  const char **out_response_json);

void get_error_msg(const char **out);

void free_string(const char *s);

#ifdef __cplusplus
}  // extern "C"
#endif  // __cplusplus

#endif  /* YUKARI_FFI_H */
