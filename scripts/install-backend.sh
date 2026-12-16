#!/bin/bash
set -euo pipefail

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Please run as root: sudo $0" >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BACKEND_DIR="$REPO_DIR/backend"
TARGET_USER="${SUDO_USER:-$(id -un)}"

if [[ ! $TARGET_USER =~ ^[a-z_][a-z0-9_-]*$ ]]; then
  echo "Refusing unsafe username for sudoers rule: $TARGET_USER" >&2
  exit 1
fi

TMP_SUDOERS="$(mktemp)"
trap 'rm -f "$TMP_SUDOERS"' EXIT

cat >"$TMP_SUDOERS" <<SUDOERS_EOF
# Scoped passwordless mode switching for the diego1751.multinet Omarchy bar plugin
$TARGET_USER ALL=(root) NOPASSWD: /usr/local/bin/omarchy-multinet set-mode auto, /usr/local/bin/omarchy-multinet set-mode auto --json, /usr/local/bin/omarchy-multinet set-mode link1, /usr/local/bin/omarchy-multinet set-mode link1 --json, /usr/local/bin/omarchy-multinet set-mode link2, /usr/local/bin/omarchy-multinet set-mode link2 --json, /usr/local/bin/omarchy-multinet set-mode iface-*, /usr/local/bin/omarchy-multinet set-mode iface\:*, /usr/local/bin/omarchy-multinet set-mode net\:*, /usr/local/bin/omarchy-multinet refresh, /usr/local/bin/omarchy-multinet refresh --json, /usr/local/bin/omarchy-multinet probe-and-apply, /usr/local/bin/omarchy-multinet probe-and-apply --json
SUDOERS_EOF

visudo -cf "$TMP_SUDOERS"

install -m 0644 "$BACKEND_DIR/99-omarchy-multinet.conf" /etc/sysctl.d/99-omarchy-multinet.conf
install -m 0755 "$BACKEND_DIR/omarchy-multinet" /usr/local/bin/omarchy-multinet
install -m 0755 "$BACKEND_DIR/95-omarchy-multinet" /etc/NetworkManager/dispatcher.d/95-omarchy-multinet
install -m 0644 "$BACKEND_DIR/omarchy-multinet.service" /etc/systemd/system/omarchy-multinet.service
install -m 0644 "$BACKEND_DIR/omarchy-multinet.timer" /etc/systemd/system/omarchy-multinet.timer
install -m 0440 "$TMP_SUDOERS" /etc/sudoers.d/omarchy-multinet

mkdir -p /var/lib/omarchy-multinet
if [[ ! -f /var/lib/omarchy-multinet/mode ]] || ! grep -Eq "^(auto|link1|link2|(iface[:\-]|net:)[A-Za-z0-9_.:-]+)$" /var/lib/omarchy-multinet/mode; then
  printf "auto\n" >/var/lib/omarchy-multinet/mode
fi

sysctl --system >/dev/null
systemctl daemon-reload
systemctl enable --now omarchy-multinet.timer
/usr/local/bin/omarchy-multinet probe-and-apply
/usr/local/bin/omarchy-multinet status
