#!/bin/bash
# Removes ClaudeBar and restores the normal Touch Bar.  Add --keep-config to keep ~/.claudebar/config.json.
set -uo pipefail
PLIST="$HOME/Library/LaunchAgents/com.claudebar.touchbar.plist"
launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null
rm -f "$PLIST"
pkill -x ClaudeBar
rm -rf "$HOME/Applications/ClaudeBar.app"
/usr/bin/python3 - "$HOME/.claude/settings.json" <<'PY'
import json, os, sys
path = sys.argv[1]
if not os.path.exists(path): sys.exit()
s = json.load(open(path))
hooks = s.get("hooks", {})
for ev in list(hooks):
    hooks[ev] = [e for e in hooks[ev] if not any(".claudebar/hook.sh" in h.get("command", "") for h in e.get("hooks", []))]
    if not hooks[ev]: del hooks[ev]
if "hooks" in s and not hooks: s.pop("hooks")
if ".claudebar/statusline.sh" in s.get("statusLine", {}).get("command", ""): s.pop("statusLine")
json.dump(s, open(path, "w"), indent=2)
PY
if [ "${1:-}" = "--keep-config" ]; then
  find "$HOME/.claudebar" -mindepth 1 ! -name config.json -delete 2>/dev/null
else
  rm -rf "$HOME/.claudebar"
fi
echo "ClaudeBar removed — your Touch Bar is back to normal."
