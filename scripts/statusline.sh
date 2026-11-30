#!/bin/sh
# ClaudeBar statusline — saves Claude Code's status JSON (incl. plan rate limits) for the Touch Bar,
# then prints a compact status line: model · 5h % · 7d %.
DIR="$HOME/.claudebar"
[ -d "$DIR" ] || mkdir -p "$DIR"
IN=$(cat)
printf '%s' "$IN" > "$DIR/statusline.tmp" && mv -f "$DIR/statusline.tmp" "$DIR/statusline.json"
model=$(printf '%s' "$IN" | grep -o '"display_name" *: *"[^"]*"' | head -1 | sed 's/.*: *"//; s/"$//')
pct() { printf '%s' "$IN" | grep -o "\"$1\" *: *{[^}]*}" | grep -o '"used_percentage" *: *[0-9.]*' | head -1 | sed 's/.*: *//'; }
five=$(pct five_hour); week=$(pct seven_day)
out="${model:-Claude}"
[ -n "$five" ] && out="$out · 5h $(printf '%.0f' "$five")%"
[ -n "$week" ] && out="$out · 7d $(printf '%.0f' "$week")%"
printf '%s' "$out"
