#!/bin/bash
set -euo pipefail

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  echo "Please run as root: sudo $0" >&2
  exit 1
fi

if [[ -x /usr/local/bin/omarchy-multinet ]]; then
  /usr/local/bin/omarchy-multinet teardown || true
fi

systemctl disable --now omarchy-multinet.timer omarchy-multinet.service 2>/dev/null || true

rm -f \
  /usr/local/bin/omarchy-multinet \
  /etc/sysctl.d/99-omarchy-multinet.conf \
  /etc/NetworkManager/dispatcher.d/95-omarchy-multinet \
  /etc/systemd/system/omarchy-multinet.service \
  /etc/systemd/system/omarchy-multinet.timer \
  /etc/sudoers.d/omarchy-multinet

rm -rf /var/lib/omarchy-multinet /run/omarchy-multinet

systemctl daemon-reload
sysctl --system >/dev/null
systemctl restart NetworkManager 2>/dev/null || true

echo "Removed omarchy-multinet backend and restored default NetworkManager routing."
