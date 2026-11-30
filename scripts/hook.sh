#!/bin/sh
# ClaudeBar hook — tells the Touch Bar what Claude Code is doing.
# Appends one small JSON line to ~/.claudebar/events.jsonl. Never blocks Claude, never prints.
EV="$1"
DIR="$HOME/.claudebar"
[ -d "$DIR" ] || mkdir -p "$DIR"
IN=$(cat)
HEAD=$(printf '%s' "$IN" | head -c 4096)
field() { printf '%s' "$HEAD" | grep -o "\"$1\" *: *\"[^\"]*\"" | head -1 | sed 's/^[^:]*: *"//; s/"$//' | tr -d '\\' | cut -c1-160; }
printf '{"ts":%s,"event":"%s","sid":"%s","ntype":"%s","msg":"%s"}\n' \
  "$(date +%s)" "$EV" "$(field session_id)" "$(field notification_type)" "$(field message)" >> "$DIR/events.jsonl"
exit 0
