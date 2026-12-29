#!/usr/bin/env bash
set -uo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root (sudo)" >&2; exit 1; }
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/common.sh"
load_config

mkdir -p "$DIR/logs"
LOG="$DIR/logs/patch-$(date +%Y%m%d-%H%M).log"

packages() { dpkg-query -W -f='${Package} ${Version}\n' | sort; }

status=success
error=""
before=$(packages)

if ! { apt-get update && unattended-upgrade -v; } >"$LOG" 2>&1; then
  status=failed
  error=$(tail -n 5 "$LOG")
fi

installed=$(comm -13 <(echo "$before") <(packages) | wc -l)
[[ -f /var/run/reboot-required ]] && reboot=true || reboot=false

send_webhook "$status" "$installed" "$reboot" "$error" 2>>"$LOG"

if [[ $reboot == true && $AUTO_REBOOT == true ]]; then
  echo "Reboot required, restarting" >>"$LOG"
  systemctl reboot
fi
