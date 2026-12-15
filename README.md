# Multi-Network (`diego1751.multinet`)

An Omarchy shell bar widget and native Linux policy-routing backend that monitors all active Ethernet and Wi-Fi uplinks, combines them simultaneously with dynamic weighted ECMP, pins latency-sensitive UDP flows to the lowest-latency healthy link via `nftables` + `fwmark`, and handles failover automatically.

## Features

- **Automatic Dual/Multi-Uplink Mode (`auto`):**
  - Discovers all connected Ethernet and Wi-Fi interfaces via NetworkManager.
  - Probes each uplink independently (`ping -I <iface>`) for latency, jitter, and packet loss.
  - Configures per-interface policy routing tables (`1000 + ifindex`) and `ip rule from <src_ip>` rules (IPv4 & IPv6) to prevent asymmetric routing.
  - Distributes TCP / multi-connection flows across all healthy active links using weighted Linux ECMP (`net.ipv4.fib_multipath_hash_policy = 1`).
  - Pins latency-sensitive non-LAN UDP flows (voice, video, gaming, QUIC) and SSH to the lowest-latency healthy interface using `nftables` (`table inet omarchy_multinet`) + `fwmark 0x64` + `postrouting masquerade`.
  - Automatically drops failed links from ECMP and shifts traffic/DNS (`systemd-resolved`) to healthy interfaces every 20 seconds and on NetworkManager link events.
- **Omarchy Top Bar Widget (`diego1751.multinet`):**
  - Displays live status icons for Ethernet + Wi-Fi interfaces and current routing mode (`AUTO`, `FIBER`, `SPEC`, or pinned device).
  - Shows a popup card with the active default route, UDP low-latency pin target, per-interface latency/loss/ECMP share, one-click toggles between `Auto Combo`, `Google Fiber`, `Spectrum`, or pinning any specific interface, plus a `WI-FI NETWORKS` switcher to connect or switch saved Wi-Fi SSIDs while Ethernet stays connected.
  - Non-privileged QML widget: reads `/run/omarchy-multinet/status.json` and uses a narrowly scoped `sudoers.d` rule for mode switches.

## Repository Layout

- `manifest.json` — Omarchy plugin manifest (`diego1751.multinet`)
- `BarWidget.qml`, `Model.js`, `i18n/en.json` — Non-privileged Quickshell bar widget
- `backend/` — `omarchy-multinet` CLI, sysctl config, NetworkManager dispatcher, and systemd unit/timer
- `scripts/install-backend.sh` — Installs the native routing backend and scoped sudoers rule
- `scripts/uninstall-backend.sh` — Completely removes the backend and restores default NetworkManager routing

## Installation

### 1. Install and enable the Omarchy bar plugin

From a published git repository:

```bash
omarchy plugin add https://github.com/diego1751/omarchy-multinet.git --enable
```

Or validate a local checkout first:

```bash
omarchy plugin validate .
```

### 2. Install the native routing backend (requires root)

```bash
cd ~/.config/omarchy/plugins/diego1751.multinet
sudo ./scripts/install-backend.sh
```

What `install-backend.sh` installs:
- `/usr/local/bin/omarchy-multinet`
- `/etc/sysctl.d/99-omarchy-multinet.conf` (`rp_filter=2`, `fib_multipath_hash_policy=1`)
- `/etc/NetworkManager/dispatcher.d/95-omarchy-multinet`
- `/etc/systemd/system/omarchy-multinet.{service,timer}`
- `/etc/sudoers.d/omarchy-multinet` (scoped `NOPASSWD` only for mode switches and probes by your user)

## CLI Usage

```bash
omarchy-multinet status
omarchy-multinet status --json
sudo omarchy-multinet set-mode auto
sudo omarchy-multinet set-mode google
sudo omarchy-multinet set-mode spectrum
sudo omarchy-multinet set-mode iface-enp6s0
```

## Uninstall / Revert

```bash
sudo ~/.config/omarchy/plugins/diego1751.multinet/scripts/uninstall-backend.sh
omarchy plugin remove diego1751.multinet
```

## License

MIT — see [LICENSE](LICENSE).

## Why This Plugin Exists & Measured Results

### Problem & Solution
- **Issue:** On multi-homed Linux setups with both Ethernet and Wi-Fi active, default route metrics and asymmetric return paths can send traffic over a higher-latency or lossy Wi-Fi link, drop replies when two uplinks are active at once, or block switching to another Wi-Fi network while Ethernet is plugged in.
- **Solution:** `diego1751.multinet` pairs a non-privileged top-bar widget with a root routing backend (`omarchy-multinet`) that sets per-interface policy tables (`1000 + ifindex`), source-IP rules (`ip rule from <src_ip>`), loose `rp_filter=2`, Layer-4 ECMP hashing (`fib_multipath_hash_policy=1`), and `nftables` (`inet omarchy_multinet`) `fwmark 0x64` pinning for non-LAN UDP and SSH traffic to the lowest-latency healthy link.

### Measured Behavior & When It Helps vs. Hurts
- **Helps:** Protects latency-sensitive UDP and SSH flows via `UDP-PIN` (`fwmark 0x64`) on the lowest-latency link (`enp6s0`), maintains automatic failover and parallel ECMP flow capacity, and exposes live latency/loss/weight telemetry plus quick mode or Wi-Fi switching from the Omarchy top bar.
- **Watch-Out:** When a secondary Wi-Fi link has `0%` packet loss (below the `20%` `DEGRADED` cutoff) but higher round-trip time than Ethernet (for example, `38.22 ms` on `enp6s0` vs. `149.08 ms` on `wlp5s0` in a live probe run), weighted ECMP can still assign a small share (`weight 2` vs. `weight 7`) to the slower link. Use `google` mode (or pin the wired interface) when you want non-pinned TCP flows to avoid high-latency Wi-Fi completely.
