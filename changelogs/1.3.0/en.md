---
breaking: true
---

# :rotating_light: Breaking changes

If you are upgrading from **1.2.1 or earlier** and use **Service mode**, please update the background service **immediately**. We did FFI redesign and lifecycle changes, which is not compatible with older service daemons.

# Overview

This release introduces `yukari-cli` with an integrated MCP server, live editing for running networks, a redesigned QR sharing flow, an online config editor on our website, listener port conflict checks with `:0` ephemeral port support, and a self-maintained `yukari_ffi` native layer with an updated EasyTier core.

## :sparkles: New features

* **Agent features**: Beside GUI, we also provides an individual agent-targeted CLI and skills. You can install them and let your favorite agent assist you to networking. read [documentations](https://yukari.simonshiki.top/guide/mcp-and-skills) for more info!
* **Edit running networks**: You can now modify and apply changes to a running network directly from its instance page without manually stopping it first.
* **Redesigned QR sharing**: Overhauled the QR sharing workflow with flexible direct-connection modes, reachable address entry and public IP detection, optional public key inclusion for secure-mode pinning, initial peer selection, and per-section toggles for Magic DNS, tunnel/transport, and custom STUN servers.
* **Ephemeral listener ports**: Listeners now accept port `0` to let the operating system assign an available ephemeral port automatically.
* **Listener port conflict prevention**: Added conflict detection across the UI, CLI, and core validator to catch overlapping local listener ports before starting a network.

## :hammer_and_wrench: Improvements

* **Self-maintained `yukari_ffi` and EasyTier update**: We now maintained our own FFI to take more control with EasyTier itself. Now the library have more robust error handling, less memory assignment and union returns. we also shrink unused features to made its size smaller.
* **Android mobile TUN migration**: We switched Android's VPN backend to EasyTier's built-in mobile TUN implementation to simplify the Android backend and VPN configuration code. If you facing bugs, welcome to create issues and let me know!
* **Improved compatibility**: We switched Linux release builds to Ubuntu 22.04 for broader glibc compatibility, and also made AppImage truly self-contained.

## :bug: Fixes

* fixes `YukariVpnService` disposal and resolved mobile TUN startup/teardown issues on Android.
