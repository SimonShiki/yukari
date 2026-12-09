# `yukari_cli` (`yukari-cli`)

User-space CLI and MCP (Model Context Protocol) stdio server for [Yukari](../../README.md).

## How to use
Install Yukari and enter `yukari-cli` on your console.
If you're developer, use `dart packages/yukari_cli/bin/yukari_cli.dart` under project root.

## CLI Usage

Global options:
- `--data-dir <path>`: Override the Yukari data directory (defaults to the same application support directory as the Flutter app).
- `--json`: Emit machine-readable JSON to `stdout`.
- `--quiet` (`-q`): Suppress non-essential human-readable output.

### Read-Only Commands

- `yukari-cli status` — Service reachability, version, and saved/running network summary.
- `yukari-cli network list` — List saved networks (`id`, `networkName`, `status`, `memberCount`, `autoStart`, `hasSecret`).
- `yukari-cli network inspect <network>` — Redacted network details, local virtual IPs, peers, proxy networks, port forwards, and recent events.
- `yukari-cli network peers <network>` — Remote peer table (`peerId`, `hostname`, `connectionType`, `latencyMs`, `protocols`, `natType`, `virtualIpv4`, `virtualIpv6`, `rxBytes`, `txBytes`, `fecActive`).
- `yukari-cli config validate [file | <network>] [--format toml|json]` — Validate syntax, fields, local port conflicts, and `privilegedSetting()` policy.
- `yukari-cli config export <network> [--format toml|json] [--include-secrets]` — Export config (redacted by default; pass `--include-secrets` to include raw secrets).
- `yukari-cli diagnose [network] [--probe-nat]` — Summarize service reachability, port conflicts, policy violations, failed instances, and relay peer ratio. External STUN probing runs only with `--probe-nat`.

### Write & Lifecycle Commands

- `yukari-cli network create <name> [--id] [--hostname] [--ipv4] [--dhcp/--no-dhcp] [--peer ...] [--listener ...] [--auto-start] [--secret | --secret-env]`
- `yukari-cli network update <network> [--name] [--hostname] [--ipv4] [--dhcp/--no-dhcp] [--auto-start/--no-auto-start] [--add-peer ...] [--remove-peer ...] [--add-listener ...] [--remove-listener ...] [--mtu] [--expected-updated-at]`
- `yukari-cli network delete <network> [--stop] [--expected-updated-at]`
- `yukari-cli network start <network>` — Run local `privilegedSetting()` pre-check, then start via IPC.
- `yukari-cli network stop <network... | --all>` — Stop specified networks or all running networks.
- `yukari-cli network restart <network>` — Run local `privilegedSetting()` pre-check, then stop and start via IPC.
- `yukari-cli config import <file | -> [--name] [--id] [--format toml|json] [--auto-start]`
- `yukari-cli config apply <network> <file | -> [--format toml|json] [--expected-updated-at]`

### MCP Server

- `yukari-cli mcp [--allow-write] [--data-dir <path>]` — Run the MCP stdio server (read-only by default).

### Exit Codes

- `0`: Success
- `1`: Runtime or IPC error
- `2`: Background service unavailable (`ServiceUnavailableException`)
- `3`: Validation, network resolution, optimistic concurrency conflict, or security policy error
- `64`: CLI usage error

### Secret Redaction

Except for `yukari-cli config export --include-secrets`, all CLI and MCP outputs redact:
- `networkSecret` → `hasSecret: bool`
- `vpnPortal.wireguardPrivateKey` → `hasPrivateKey: bool`
- `secureMode.localPrivateKey` → omitted (`enabled` and `localPublicKey` kept)
- `managedCredentials[*].secret` → omitted (metadata kept)

## MCP Client Configuration

By default, `yukari-cli mcp` registers only 4 read-only tools:
- `yukari_get_status`
- `yukari_inspect_network`
- `yukari_diagnose_connectivity`
- `yukari_validate_config`

Pass `--allow-write` to also register:
- `yukari_set_network_state` (`start` / `stop` / `restart`)
- `yukari_create_network`
- `yukari_update_network` (secret-preserving patch + optional `expectedUpdatedAt`)
- `yukari_delete_network`

### Claude Desktop (`claude_desktop_config.json`)

```json
{
  "mcpServers": {
    "yukari": {
      "command": "yukari-cli",
      "args": ["mcp"]
    }
  }
}
```

### Cursor (`.cursor/mcp.json`)

```json
{
  "mcpServers": {
    "yukari": {
      "command": "yukari-cli",
      "args": ["mcp", "--allow-write"]
    }
  }
}
```

### Claude Code

```bash
claude mcp add yukari -- yukari-cli mcp
```
