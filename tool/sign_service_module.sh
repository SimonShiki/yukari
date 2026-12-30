#!/usr/bin/env bash
set -euo pipefail

[ -n "${SIGNING_KEY:-}" ] || { echo "SERVICE_MODULE_SIGNING_KEY is not set" >&2; exit 1; }

umask 077
key="${RUNNER_TEMP:-/tmp}/signing-key.pem"
digest="${RUNNER_TEMP:-/tmp}/digest"
trap 'rm -f "$key" "$digest"' EXIT

printf '%s\n' "$SIGNING_KEY" > "$key"
zip="build/service_module/yukari-service-module.zip"
openssl dgst -sha256 -binary "$zip" > "$digest"
openssl pkeyutl -sign -inkey "$key" -rawin -in "$digest" -out "$zip.sig"
