---
breaking: true
---

# :rotating_light: Breaking changes

If you are upgrading from **1.3.0 or earlier** and use **Service mode**, please update the background service **immediately**. We moved instance updates to event-driven IPC notifications and added new RPC endpoints for hot-patching, ACL stats, runtime logs, and STUN probing, which older service daemons do not support.

We also dropped Linux **AppImage** builds in this release since Service mode cannot be used in AppImage builds. If you were using the AppImage, please switch to our `.deb`, `.rpm`, or pacman packages, or use the new [install script](https://yukari.simonshiki.top/install.sh) on our website.

# Overview

This release brings an ACL editor with live traffic inspection, managed credentials and guest QR sharing, config hot-reloading for running networks, runtime-level EasyTier logging, an in-app update checker alongside a new changelog page on our website, event-driven instance updates, a refined UI design, and an updated EasyTier `2.7.2` core.

## :sparkles: New features

* **Access control (ACL) editor and live status**: Added an ACL editor for inbound, outbound, and forward rule chains, group declarations, device group membership, and WireGuard VPN portal clients, along with built-in scenario templates and TOML/JSON import and export. On a running network, you can inspect live rule hit counts, matched traffic, and active connection tracking from the ACL status view.
* **Managed credentials**: You can now manage issued peer credentials directly from a running network's instance page. Connected peers are matched against their credentials with live lease countdowns, while pending or expired credentials are shown separately. Leases can be renewed, permissions edited (groups, relay access, allowed proxy CIDRs, reusable or one-time), and credentials revoked or cleaned up without restarting the network.
* **Guest QR sharing**: Added a guest share mode for inviting temporary visitors without exposing your network secret. Guest mode can turn on secure mode right from the share screen, issue a time-limited or one-time guest credential, automatically pin your device's public key, and show the guest QR again later from the credential menu.
* **Hot-reload for running networks**: Changes to fields that support hot-reloading on a running network are now applied live without restarting the instance. Fields that cannot be hot-patched still fall back to restart-to-apply.
* **Runtime-level logging**: Added process-wide EasyTier runtime logging with configurable log levels (off by default) in Settings, plus a live Runtime Logs viewer with pause/resume, level filters, search, copy, and file export in both App mode and Service mode.
* **In-app update checker and website changelog**: Yukari can now check for new stable releases on startup (toggleable in Settings) or manually from the About page, showing a banner on Home and a release-notes dialog when an update is available. We also added a [Changelog page](https://yukari.simonshiki.top/changelog) on our website with localized notes, SHA-256 checksums, and downloads for both stable and canary builds.
* **Linux install script**: Added an interactive one-line installer (`curl -fsSL https://yukari.simonshiki.top/install.sh | sh`) that detects your distro and architecture, verifies the package SHA-256 checksum, and installs using your system package manager.

## :hammer_and_wrench: Improvements

* **Event-driven instance updates and UI performance**: Replaced periodic instance polling with native event callbacks and IPC push notifications, and trimmed unnecessary widget rebuilds across the Networks, Instance, ACL, Bookmarks, App Proxy, and QR Share pages.
* **EasyTier `2.7.2` update and lighter Windows bundle**: Updated the bundled EasyTier core to `2.7.2-f7186de7`. On Windows, `Packet.dll` and `WinDivert64.sys` are no longer required.
* **Unified STUN NAT probing**: Replaced our separate Dart STUN probe with EasyTier's own native STUN collector across the app, background service, and `yukari-cli`, supporting both UDP and TCP NAT detection and multiple public IPs.
* **Stricter config validation**: Wired EasyTier's own config and ACL semantic validators into `parse_config` so issues like invalid UDP FEC MTU, DNS records, whitelists, or unknown keys under `[flags]` are caught before starting a network.
* **Smarter Android service module installs**: Failed KernelSU/Magisk installs no longer delete the downloaded module archive right away. On retry, the cached archive is not re-downloaded if its signature still matches.
* **ACL group secret redaction**: `yukari-cli` and MCP responses now redact `acl.group.declares[*].groupSecret` alongside existing secrets.
* **High-contrast theme and dynamic color refresh**: Added support for system high-contrast themes and refreshed dynamic system colors when returning to the app or changing brightness.
* **Unified M3E components and iconography**: Migrated dialogs, banners, progress indicators, lists, and action sheets to Material 3 Expressive components with consistent rounded icons across the app (including matching FAB menu icons on Bookmarks and Networks) and clearer outlined form fields.
* **Better accessibility and reduced motion**: Added missing semantics, tooltips, and larger touch targets, ensured disabled ACL rules keep full opacity on their switches, and respected the system reduced-motion setting across transitions, menus, and animations.
* **Refined Home dashboard**: Added one-tap IP copying with feedback, a direct dismiss button on the update banner, a navigation cue on the Networks card, tabular figures for live metrics, and balanced card padding.
* **Richer network cards and cleaner instance logs**: Running network cards now show the virtual IP and peer count summary, and the Edit action on the instance Logs tab moves to the app bar so it never overlaps the back-to-top button.
* **Searchable Advanced network settings**: Added a search filter that auto-expands matching sections and displays reactive customized-item badges on section headers.
* **Improved wide and compact navigation layouts**: Redesigned the wide Networks view with side-by-side rounded surface panes, higher-contrast selected status badges and start/stop buttons, seamless system-bar backgrounds on tablets, and a collapsed rail on desktop; nested routes now hide the bottom bar on compact screens while keeping the rail on wider ones.

## :bug: Fixes

* Fixed importing TOML configs with bare IPv4 addresses without a subnet prefix.
* Fixed DHCPv6 subnet CIDR validation to match EasyTier's unicast requirements (`fc00::/7` and `2000::/3`).
