#!/bin/bash
# ClaudeBar installer — Claude Code dashboard for the MacBook Pro Touch Bar.
#
#   curl -fsSL https://raw.githubusercontent.com/DanielIbraev/claude-touch-bar/main/install.sh | bash
#
# Options:  --no-hooks      don't add Claude Code hooks/statusline (Clawd still tracks sessions)
#           --from-source   build with swiftc instead of downloading the release
set -euo pipefail

REPO="DanielIbraev/claude-touch-bar"
DEST="$HOME/Applications/ClaudeBar.app"
DATA="$HOME/.claudebar"
PLIST="$HOME/Library/LaunchAgents/com.claudebar.touchbar.plist"
NO_HOOKS=0; FROM_SOURCE=0
for a in "$@"; do case "$a" in --no-hooks) NO_HOOKS=1 ;; --from-source) FROM_SOURCE=1 ;; esac; done

say() { printf '\033[38;5;173m✳\033[0m %s\n' "$*"; }
die() { printf '\033[31m✗\033[0m %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = "Darwin" ] || die "ClaudeBar is a macOS app."
pgrep -q TouchBarServer 2>/dev/null || say "Heads up: no Touch Bar detected on this Mac — installing anyway."

# Running from a checkout? (has build.sh next to this script)
HERE=""
if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "$(dirname "${BASH_SOURCE[0]}")/build.sh" ]; then
  HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
if [ -n "$HERE" ] && { [ "$FROM_SOURCE" = 1 ] || command -v swiftc >/dev/null; }; then
  say "Building from source…"
  (cd "$HERE" && ./build.sh)
  APP_SRC="$HERE/build/ClaudeBar.app"
elif [ "$FROM_SOURCE" = 1 ]; then
  command -v git >/dev/null || die "git is required for --from-source"
  say "Cloning and building…"
  git clone --depth 1 "https://github.com/$REPO.git" "$TMP/src" >/dev/null
  (cd "$TMP/src" && ./build.sh)
  APP_SRC="$TMP/src/build/ClaudeBar.app"
else
  say "Downloading the latest release…"
  curl -fsSL "https://github.com/$REPO/releases/latest/download/ClaudeBar.zip" -o "$TMP/ClaudeBar.zip" || die "Download failed"
  if curl -fsSL "https://github.com/$REPO/releases/latest/download/ClaudeBar.zip.sha256" -o "$TMP/sum" 2>/dev/null; then
    (cd "$TMP" && [ "$(shasum -a 256 ClaudeBar.zip | cut -d' ' -f1)" = "$(cut -d' ' -f1 sum)" ]) || die "Checksum mismatch — download corrupted, aborting."
    say "Checksum verified"
  fi
  ditto -x -k "$TMP/ClaudeBar.zip" "$TMP"
  APP_SRC="$TMP/ClaudeBar.app"
fi
[ -d "$APP_SRC" ] || die "Build/download didn't produce ClaudeBar.app"

say "Installing to $DEST"
launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || true
pkill -x ClaudeBar 2>/dev/null || true
mkdir -p "$HOME/Applications" "$DATA"
rm -rf "$DEST"
ditto "$APP_SRC" "$DEST"
cp "$DEST/Contents/Resources/scripts/hook.sh" "$DEST/Contents/Resources/scripts/statusline.sh" "$DATA/"
chmod +x "$DATA/"*.sh

if [ "$NO_HOOKS" = 0 ]; then
  SETTINGS="$HOME/.claude/settings.json"
  mkdir -p "$HOME/.claude"
  [ -f "$SETTINGS" ] && cp "$SETTINGS" "$SETTINGS.bak-claudebar"
  /usr/bin/python3 - "$SETTINGS" <<'PY'
import json, os, sys
path = sys.argv[1]
s = json.load(open(path)) if os.path.exists(path) and os.path.getsize(path) > 0 else {}
hook = os.path.expanduser("~/.claudebar/hook.sh")
hooks = s.setdefault("hooks", {})
for event, matcher in [("UserPromptSubmit", None), ("Stop", None), ("Notification", ""), ("PostToolUse", "*")]:
    entries = [e for e in hooks.get(event, []) if not any(".claudebar/hook.sh" in h.get("command", "") for h in e.get("hooks", []))]
    entry = {"hooks": [{"type": "command", "command": f"{hook} {event}", "timeout": 5}]}
    if matcher is not None:
        entry["matcher"] = matcher
    entries.append(entry)
    hooks[event] = entries
sl = s.get("statusLine")
if not sl or ".claudebar/statusline.sh" in sl.get("command", ""):
    s["statusLine"] = {"type": "command", "command": os.path.expanduser("~/.claudebar/statusline.sh")}
else:
    print("  (kept your existing statusLine — the plan-limit ring needs ~/.claudebar/statusline.sh)")
json.dump(s, open(path, "w"), indent=2)
PY
  say "Hooked into Claude Code (backup: ~/.claude/settings.json.bak-claudebar)"
fi

# Always on: start at login, restart if it ever crashes (a normal Quit stays quit).
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$PLIST" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>com.claudebar.touchbar</string>
    <key>ProgramArguments</key><array><string>$DEST/Contents/MacOS/ClaudeBar</string></array>
    <key>RunAtLoad</key><true/>
    <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
    <key>ThrottleInterval</key><integer>5</integer>
    <key>ProcessType</key><string>Interactive</string>
    <key>LimitLoadToSessionType</key><string>Aqua</string>
</dict>
</plist>
PL
launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || launchctl load "$PLIST" 2>/dev/null || open "$DEST"

say "ClaudeBar is running — look down at your Touch Bar 👇"
say "Customize: ~/.claudebar/config.json  (menu bar Clawd → Customize…)"
