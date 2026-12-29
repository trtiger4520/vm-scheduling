#!/usr/bin/env bash
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "Run as root (sudo)" >&2; exit 1; }
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
UNIT=vm-scheduling-patch
ORIGINS=/etc/apt/apt.conf.d/52vm-scheduling

if [[ ${1:-} == --uninstall ]]; then
  systemctl disable --now "$UNIT.timer" 2>/dev/null || true
  rm -f "/etc/systemd/system/$UNIT.service" "/etc/systemd/system/$UNIT.timer" "$ORIGINS"
  systemctl daemon-reload
  systemctl enable --now apt-daily-upgrade.timer
  echo "Uninstalled: timer removed, built-in unattended upgrades restored"
  exit 0
fi

source "$DIR/common.sh"
load_config

apt-get update
apt-get install -y unattended-upgrades curl python3

# Stock config allows only the -security pocket; "all" appends -updates
if [[ $UPDATE_TYPE == all ]]; then
  cat >"$ORIGINS" <<'EOF'
Unattended-Upgrade::Allowed-Origins:: "${distro_id}:${distro_codename}-updates";
EOF
else
  rm -f "$ORIGINS"
fi

[[ $SCHEDULE_DAY == SAT ]] && dow=Sat || dow=Sun
[[ $SCHEDULE == monthly-first ]] && days='*-*-01..07' || days='*-*-*'

cat >"/etc/systemd/system/$UNIT.service" <<EOF
[Unit]
Description=vm-scheduling patch run
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart="$DIR/patch.sh"
EOF

cat >"/etc/systemd/system/$UNIT.timer" <<EOF
[Unit]
Description=vm-scheduling patch schedule

[Timer]
OnCalendar=$dow $days $SCHEDULE_TIME:00

[Install]
WantedBy=timers.target
EOF

chmod +x "$DIR/patch.sh"
systemctl daemon-reload
systemctl enable --now "$UNIT.timer"
# Disable the built-in upgrade run last, only after the replacement timer is active
systemctl disable --now apt-daily-upgrade.timer

send_webhook test 0 false ""
echo "Installed: $UNIT.timer runs '$dow $days $SCHEDULE_TIME', update type '$UPDATE_TYPE'"
