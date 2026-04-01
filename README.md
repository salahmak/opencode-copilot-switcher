# GitHub Copilot Account Switcher

GitHub Copilot Pro is tied to the individual account that purchased the subscription. If you have both a personal Copilot Pro subscription and a work/corporate Copilot Pro subscription (through an organization), you cannot use both simultaneously — you must switch accounts in OpenCode each time you want to use one or the other.

This script solves that problem by letting you save multiple GitHub Copilot authentication profiles as numbered slots and switch between them with a single command. Whether you need to toggle between your personal account and your work account, or manage any number of Copilot subscriptions, this tool makes it effortless.

A shell script for managing and switching between multiple GitHub Copilot accounts in [OpenCode](https://opencode.ai). Accounts are stored in numbered slots and can be switched directly or cycled through in sequence.

## How it works

The script reads and writes only the `github-copilot` key inside `auth.json`. All other providers stored in that file are left untouched. Before every switch, a timestamped backup of `auth.json` is written to the backups directory so you can always roll back.

Slot files are stored in a platform-appropriate config directory (see [Config directory](#config-directory) below):

```
<config-dir>/
├── slot1.json          # Account A credentials
├── slot2.json          # Account B credentials
├── slot3.json          # Account C credentials (optional)
├── current-slot        # Tracks which slot is active
└── backups/
    └── auth.20260401-120000-000000000.json
```

## Config directory

The script auto-selects the correct config directory for the current OS:

| Platform | Default path |
|---|---|
| **Linux** | `${XDG_CONFIG_HOME:-~/.config}/copilot-account-switcher` |
| **macOS** | `~/Library/Application Support/copilot-account-switcher` |
| **Windows** (Git Bash / MSYS2) | `%APPDATA%\copilot-account-switcher` |
| **WSL / other** | `${XDG_CONFIG_HOME:-~/.config}/copilot-account-switcher` |

On Linux/WSL the `$XDG_CONFIG_HOME` environment variable is honoured if set, per the [XDG Base Directory Specification](https://specifications.freedesktop.org/basedir-spec/latest/). On macOS, `~/Library/Application Support` is Apple's designated location for app data files. On Windows, `%APPDATA%` (the roaming profile) is used so config follows the user across domain-joined machines.

You can override the directory entirely with the `SLOTS_DIR` environment variable (see [Environment variables](#environment-variables)).

## Requirements

- `bash` 4+
- `python3` (used for JSON read/write; no third-party packages needed)

## First-time setup

1. Sign in with **Account A** in OpenCode.
2. Save it to slot 1:
   ```bash
   ./copilot-account-switcher.sh save 1
   ```
3. Sign in with **Account B** in OpenCode.
4. Save it to slot 2:
   ```bash
   ./copilot-account-switcher.sh save 2
   ```
5. Optionally add more accounts:
   ```bash
   ./copilot-account-switcher.sh save 3
   ./copilot-account-switcher.sh save 4
   ```
6. Switch or cycle between them freely:
   ```bash
   ./copilot-account-switcher.sh switch 1
   ./copilot-account-switcher.sh cycle
   ```

## Command reference

### `save <slot>`

Reads the `github-copilot` section from `auth.json` and saves it into the numbered slot file.

```bash
./copilot-account-switcher.sh save <slot>
```

| Argument | Type | Description |
|---|---|---|
| `slot` | positive integer | Slot number to save into (e.g. `1`, `2`, `10`). Creates or overwrites `slotN.json` in the config directory. |

**Example:**
```bash
./copilot-account-switcher.sh save 1   # Saves current auth to slot 1
./copilot-account-switcher.sh save 2   # Saves current auth to slot 2
```

**Notes:**
- Run this right after signing into a Copilot account in OpenCode, before switching to the next one.
- The saved slot file is written with `chmod 600` (owner read/write only).
- Exits with an error if `auth.json` has no `github-copilot` section.

---

### `switch <slot>`

Activates a previously saved slot by replacing the `github-copilot` section in `auth.json` with the contents of the slot file.

```bash
./copilot-account-switcher.sh switch <slot>
```

| Argument | Type | Description |
|---|---|---|
| `slot` | positive integer | Slot number to activate (must already be saved). |

**Example:**
```bash
./copilot-account-switcher.sh switch 1   # Activate slot 1
./copilot-account-switcher.sh switch 3   # Activate slot 3
```

**Notes:**
- A backup of `auth.json` is created in the `backups/` subdirectory of the config dir before every switch, named with a nanosecond timestamp to avoid collisions (e.g. `auth.20260401-153000-123456789.json`).
- Exits with an error if the requested slot has not been saved yet, and prints the `save` command needed to fix it.
- Updates `current-slot` in the config directory to record the active slot.

---

### `cycle`

Switches to the next initialized slot in ascending numeric order. Wraps around from the highest slot back to the lowest.

```bash
./copilot-account-switcher.sh cycle
```

No arguments.

**Example:**

With slots 1, 2, and 3 saved, repeated `cycle` calls rotate: `1 → 2 → 3 → 1 → ...`

```bash
./copilot-account-switcher.sh cycle   # → slot 2
./copilot-account-switcher.sh cycle   # → slot 3
./copilot-account-switcher.sh cycle   # → slot 1 (wrap)
```

**Notes:**
- On first run (no `current-slot` file), cycles to the lowest-numbered slot.
- Same backup behavior as `switch`.
- Exits with an error if no slots are saved.

---

### `list`

Prints all initialized slots and marks the currently active one.

```bash
./copilot-account-switcher.sh list
```

No arguments.

**Example output:**
```
slot 1: ready (current)
slot 2: ready
slot 3: ready
```

If no slots exist:
```
No initialized slots found. Create one with: ./copilot-account-switcher.sh save <slot>
```

---

### `status`

Prints a summary: the path to `auth.json`, the slots directory, the currently active slot, and the full slot list.

```bash
./copilot-account-switcher.sh status
```

No arguments.

**Example output:**
```
Auth file : /home/user/.local/share/opencode/auth.json
Slots dir : /home/user/.config/copilot-account-switcher
Backups   : /home/user/.config/copilot-account-switcher/backups
Current   : slot 2
slot 1: ready
slot 2: ready (current)
slot 3: ready
```

---

### `help`

Prints usage information and a short setup guide.

```bash
./copilot-account-switcher.sh help
# also: -h, --help, or no arguments
```

---

## Environment variables

All paths can be overridden with environment variables.

| Variable | Default | Description |
|---|---|---|
| `AUTH_FILE` | `~/.local/share/opencode/auth.json` | Path to the OpenCode auth file to read/write. |
| `SLOTS_DIR` | Platform config dir (see above) | Root directory for slot files, state, and backups. |
| `STATE_FILE` | `$SLOTS_DIR/current-slot` | File that records the currently active slot number. |
| `BACKUP_DIR` | `$SLOTS_DIR/backups` | Directory where pre-switch backups of `auth.json` are written. |
| `XDG_CONFIG_HOME` | `~/.config` | Linux/WSL only. Honoured per XDG spec when `SLOTS_DIR` is not set. |

The auth file path can also be set per-invocation with the `--auth-file` flag (takes precedence over `AUTH_FILE`):

```bash
./copilot-account-switcher.sh --auth-file /path/to/auth.json <command>
```

**Examples:**
```bash
# Use a non-default auth.json location (flag)
./copilot-account-switcher.sh --auth-file ~/my-opencode/auth.json status

# Use a non-default auth.json location (env var)
AUTH_FILE=~/my-opencode/auth.json ./copilot-account-switcher.sh status

# Use a custom slots directory
SLOTS_DIR=~/my-copilot-slots ./copilot-account-switcher.sh list

# Override XDG base on Linux
XDG_CONFIG_HOME=~/.local/config ./copilot-account-switcher.sh status
```

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Success |
| `1` | Usage error (invalid/missing argument, slot not initialized, `auth.json` not found) |
| `2` | `auth.json` has no `github-copilot` section |
| `3` | Slot file is not a JSON object |

## Security notes

- Slot files and `auth.json` are stored with `chmod 600` (owner-readable only).
- Backups are also `chmod 600`.
- The script never prints credential values; only slot numbers and file paths appear in output.

---

## Acknowledgements

This script is built for [OpenCode](https://opencode.ai) — an open-source AI coding assistant

## License

- [GPLv3 License](https://www.gnu.org/licenses/gpl-3.0.html)
