# Sourced by install.sh and patch.sh, which set DIR to the script directory

check() {
  local key=$1 value=${!1:-}
  shift
  local allowed
  for allowed; do [[ $value == "$allowed" ]] && return; done
  echo "$key must be one of: $* (got '$value')" >&2
  exit 1
}

load_config() {
  [[ -f "$DIR/.env" ]] || { echo ".env not found: $DIR/.env" >&2; exit 1; }
  local key value
  # Parsed instead of sourced so the file cannot run commands; tr drops CR from Windows editors
  while IFS='=' read -r key value || [[ -n $key ]]; do
    [[ $key =~ ^[A-Z_]+$ ]] && export "$key=$value"
  done < <(tr -d '\r' <"$DIR/.env")

  check UPDATE_TYPE security all
  check SCHEDULE monthly-first weekly
  check SCHEDULE_DAY SAT SUN
  check AUTO_REBOOT true false
  [[ ${SCHEDULE_TIME:-} =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] ||
    { echo "SCHEDULE_TIME must be HH:MM (got '${SCHEDULE_TIME:-}')" >&2; exit 1; }
}

# send_webhook STATUS INSTALLED REBOOT_REQUIRED(true|false) ERROR
send_webhook() {
  local generic discord
  { read -r generic; read -r discord; } < <(python3 - "$@" <<'PY'
import datetime, json, os, socket, sys

status, installed, reboot, error = sys.argv[1:5]
host = socket.gethostname()
print(json.dumps({
    "host": host,
    "os": "ubuntu",
    "status": status,
    "update_type": os.environ["UPDATE_TYPE"],
    "installed": int(installed),
    "reboot_required": reboot == "true",
    "error": error,
    "time": datetime.datetime.now().astimezone().isoformat(),
}))
text = f"[{status}] {host} ubuntu: installed={installed} reboot_required={reboot}"
if error:
    text += "\n" + error[:1500]  # Discord rejects content longer than 2000 characters
print(json.dumps({"content": text}))
PY
  )
  post "${ACTIVEPIECES_WEBHOOK_URL:-}" "$generic"
  post "${DISCORD_WEBHOOK_URL:-}" "$discord"
}

post() {
  [[ -n $1 ]] || return 0
  curl -fsS -m 30 -H 'Content-Type: application/json' -d "$2" "$1" >/dev/null ||
    echo "Webhook failed" >&2  # URL omitted: it carries the webhook token
}
