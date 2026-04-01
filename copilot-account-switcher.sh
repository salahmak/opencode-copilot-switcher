#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# Platform-aware config directory resolution
#
#   Linux   : ${XDG_CONFIG_HOME:-~/.config}/copilot-account-switcher
#   macOS   : ~/Library/Application Support/copilot-account-switcher
#   Windows : %APPDATA%/copilot-account-switcher  (Git Bash / MSYS2)
#   Other   : falls back to XDG convention
#
# All paths can be overridden via environment variables (see usage).
# ---------------------------------------------------------------------------
_default_config_dir() {
  local app="opencode-copilot-switcher"
  case "${OSTYPE:-}" in
    darwin*)
      printf '%s' "$HOME/Library/Application Support/$app"
      ;;
    msys* | cygwin* | mingw*)
      printf '%s' "${APPDATA:-$HOME/AppData/Roaming}/$app"
      ;;
    *)
      printf '%s' "${XDG_CONFIG_HOME:-$HOME/.config}/$app"
      ;;
  esac
}

AUTH_FILE="${AUTH_FILE:-$HOME/.local/share/opencode/auth.json}"
SLOTS_DIR="${SLOTS_DIR:-$(_default_config_dir)}"
STATE_FILE="${STATE_FILE:-$SLOTS_DIR/current-slot}"
BACKUP_DIR="${BACKUP_DIR:-$SLOTS_DIR/backups}"

slot_file() {
  local slot="$1"
  if ! [[ "$slot" =~ ^[1-9][0-9]*$ ]]; then
    echo "Invalid slot '$slot'. Use a positive integer (1..N)." >&2
    exit 1
  fi
  printf "%s/slot%s.json" "$SLOTS_DIR" "$slot"
}

ensure_layout() {
  mkdir -p "$SLOTS_DIR" "$BACKUP_DIR"
  if [[ ! -f "$AUTH_FILE" ]]; then
    echo "auth.json not found at: $AUTH_FILE" >&2
    exit 1
  fi
}

python_extract_slot='import json,sys
auth_path, slot_path = sys.argv[1], sys.argv[2]
with open(auth_path, "r", encoding="utf-8") as f:
    data = json.load(f)
copilot = data.get("github-copilot")
if not copilot:
    print("github-copilot section not found in auth.json", file=sys.stderr)
    sys.exit(2)
with open(slot_path, "w", encoding="utf-8") as f:
    json.dump(copilot, f, indent=2)
    f.write("\n")
'

python_switch_slot='import json,sys
auth_path, slot_path = sys.argv[1], sys.argv[2]
with open(auth_path, "r", encoding="utf-8") as f:
    data = json.load(f)
with open(slot_path, "r", encoding="utf-8") as f:
    slot = json.load(f)
if not isinstance(slot, dict):
    print("Slot data must be a JSON object", file=sys.stderr)
    sys.exit(3)
data["github-copilot"] = slot
with open(auth_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
'

save_slot() {
  local slot="$1"
  local file
  file="$(slot_file "$slot")"
  python3 -c "$python_extract_slot" "$AUTH_FILE" "$file"
  chmod 600 "$file"
  echo "Saved current github-copilot auth into slot $slot"
}

list_slots() {
  local any=0
  local file base num marker current=""

  [[ -f "$STATE_FILE" ]] && current="$(tr -d '[:space:]' < "$STATE_FILE")"

  shopt -s nullglob
  for file in "$SLOTS_DIR"/slot*.json; do
    base="${file##*/}"
    num="${base#slot}"
    num="${num%.json}"
    if [[ "$num" =~ ^[1-9][0-9]*$ ]]; then
      marker=""
      [[ "$num" == "$current" ]] && marker=" (current)"
      echo "slot $num: ready$marker"
      any=1
    fi
  done
  shopt -u nullglob

  if [[ "$any" -eq 0 ]]; then
    echo "No initialized slots found. Create one with: $0 save <slot>"
  fi
}

next_initialized_slot() {
  local current="$1"
  local -a slots=()
  local file base num

  shopt -s nullglob
  for file in "$SLOTS_DIR"/slot*.json; do
    base="${file##*/}"
    num="${base#slot}"
    num="${num%.json}"
    if [[ "$num" =~ ^[1-9][0-9]*$ ]]; then
      slots+=("$num")
    fi
  done
  shopt -u nullglob

  if [[ "${#slots[@]}" -eq 0 ]]; then
    echo "No initialized slots found. Save at least one with: $0 save <slot>" >&2
    exit 1
  fi

  IFS=$'\n' slots=($(printf "%s\n" "${slots[@]}" | sort -n))

  local i
  for i in "${!slots[@]}"; do
    if [[ "${slots[$i]}" == "$current" ]]; then
      if (( i + 1 < ${#slots[@]} )); then
        printf "%s" "${slots[$((i+1))]}"
      else
        printf "%s" "${slots[0]}"
      fi
      return 0
    fi
  done

  printf "%s" "${slots[0]}"
}

set_slot() {
  local slot="$1"
  local file
  file="$(slot_file "$slot")"

  if [[ ! -f "$file" ]]; then
    echo "Slot $slot is not initialized: $file" >&2
    echo "Run: $0 save $slot" >&2
    exit 1
  fi

  local ts backup
  ts="$(date +%Y%m%d-%H%M%S-%N)"
  backup="$BACKUP_DIR/auth.$ts.json"
  cp "$AUTH_FILE" "$backup"
  chmod 600 "$backup"

  python3 -c "$python_switch_slot" "$AUTH_FILE" "$file"
  chmod 600 "$AUTH_FILE"
  echo "$slot" > "$STATE_FILE"
  chmod 600 "$STATE_FILE"

  echo "Switched github-copilot account to slot $slot"
  echo "Backup created: $backup"
}

cycle_slot() {
  local current next
  if [[ -f "$STATE_FILE" ]]; then
    current="$(tr -d '[:space:]' < "$STATE_FILE")"
  else
    current=""
  fi

  next="$(next_initialized_slot "$current")"

  set_slot "$next"
}

status() {
  local current="unknown"
  [[ -f "$STATE_FILE" ]] && current="$(tr -d '[:space:]' < "$STATE_FILE")"
  echo "Auth file : $AUTH_FILE"
  echo "Slots dir : $SLOTS_DIR"
  echo "Backups   : $BACKUP_DIR"
  if [[ "$current" =~ ^[1-9][0-9]*$ ]]; then
    echo "Current   : slot $current"
  else
    echo "Current   : unknown"
  fi
  list_slots
}

usage() {
  cat <<'EOF'
GitHub Copilot account switcher (N slots)

Usage:
  ./copilot-account-switcher.sh [--auth-file <path>] <command> [args]

Options:
  --auth-file <path>  Path to auth.json (overrides AUTH_FILE env var)

Commands:
  save <slot>   Save current auth.json github-copilot section to a slot (1..N)
  switch <slot> Switch auth.json github-copilot section to selected slot
  cycle         Switch to next initialized slot (wraps around)
  list          List initialized slots
  status        Show slot setup and current slot

Suggested setup:
  1) Login with account A in OpenCode
  2) ./copilot-account-switcher.sh save 1
  3) Login with account B in OpenCode
  4) ./copilot-account-switcher.sh save 2
  5) (Optional) Login with account C and save 3, etc.
  6) Use switch/cycle to move between accounts

Notes:
  - Script only changes "github-copilot" key in auth.json.
  - A timestamped backup of auth.json is created on every switch.
  - Default auth.json location: ~/.local/share/opencode/auth.json
EOF
}

main() {
  if [[ "${1:-}" == "--auth-file" ]]; then
    [[ -n "${2:-}" ]] || { echo "--auth-file requires a path argument" >&2; usage; exit 1; }
    AUTH_FILE="$2"
    shift 2
  fi

  local cmd="${1:-}"
  case "$cmd" in
    save)
      ensure_layout
      [[ -n "${2:-}" ]] || { usage; exit 1; }
      save_slot "$2"
      ;;
    switch)
      ensure_layout
      [[ -n "${2:-}" ]] || { usage; exit 1; }
      set_slot "$2"
      ;;
    cycle)
      ensure_layout
      cycle_slot
      ;;
    list)
      ensure_layout
      list_slots
      ;;
    status)
      ensure_layout
      status
      ;;
    -h|--help|help|"")
      usage
      ;;
    *)
      echo "Unknown command: $cmd" >&2
      usage
      exit 1
      ;;
  esac
}

main "$@"
