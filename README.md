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
