#!/bin/sh
# Mirrors zsh PROMPT: user@host, cwd, git branch (kakoune/terraform/lambda parts omitted)
input=$(cat)
j() { printf '%s' "$input" | jq -r "$1" 2>/dev/null; }  # no jq -> empty output
dir=$(j '.workspace.current_dir // .cwd'); [ -n "$dir" ] || dir=$PWD
branch=$(git -C "$dir" --no-optional-locks branch --show-current 2>/dev/null)
short=$(printf '%s' "$dir" | sed "s|^$HOME|~|")
# Report the same dir to the terminal with OSC 7 (Rex splits open there). Claude's
# stdout here is the statusline, so write to Claude's tty instead.
tty=$(ps -o tty= -p $PPID | tr -d ' ')
case $tty in ''|'??') ;; *)
  printf '\033]7;file://%s%s\033\\' "$(hostname)" \
    "$(printf '%s' "$dir" | jq -Rr 'split("/") | map(@uri) | join("/")')" > "/dev/$tty" 2>/dev/null ;;
esac
printf '\033[32m%s@%s\033[0m \033[33m%s\033[0m' "$(whoami)" "$(hostname -s)" "$short"
[ -n "$branch" ] && printf ' \033[91m %s\033[0m' "$branch"

# usage segment: "120k/1M · 12% · $1.23", each part omitted if its field is missing/null
used=$(j '.context_window.total_input_tokens // empty')
size=$(j '.context_window.context_window_size // empty')
pct=$(j '.context_window.used_percentage // empty')
cost=$(j '.cost.total_cost_usd // empty')
tok() { awk -v n="$1" 'BEGIN{ if (n>=1000000) printf "%.3gM", n/1000000; else if (n>=1000) printf "%.0fk", n/1000; else printf "%d", n }'; }
seg=""
add() { seg="${seg:+$seg · }$1"; }
[ -n "$used" ] && [ -n "$size" ] && add "$(tok "$used")/$(tok "$size")"
[ -n "$pct" ] && add "$(printf '%.0f' "$pct")%"
[ -n "$cost" ] && add "$(printf '$%.2f' "$cost")"
[ -n "$seg" ] && printf ' \033[2m· %s\033[0m' "$seg"
exit 0
