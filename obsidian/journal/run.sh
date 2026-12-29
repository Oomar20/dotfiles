#!/usr/bin/env bash
# Morning journal job: summarizes yesterday's Claude Code sessions into the Obsidian vault.
# JOURNAL_BASE / JOURNAL_VAULT point it at copies for a test run.
set -uo pipefail


export JOURNAL_BASE="${JOURNAL_BASE:-$HOME/.local/share/claude-journal}"
export JOURNAL_VAULT="${JOURNAL_VAULT:-$HOME/Obsidian/Notes}"
BASE="$JOURNAL_BASE"
VAULT="$JOURNAL_VAULT"
LOG="$BASE/logs/$(date +%F).log"
mkdir -p "$BASE/logs" "$BASE/backups" "$BASE/work"
chmod 700 "$BASE"  # backups and logs hold private notes
exec >>"$LOG" 2>&1
echo "=== run $(date -Is)"

notify() { notify-send -a "Claude Journal" -i "$BASE/icon.svg" "Claude Journal" "$1" || true; }

# Only one run at a time (the timer and a manual run could overlap).
exec 9>"$BASE/.lock"
flock -n 9 || { echo "another run is active, stopping"; exit 0; }

# 1. Gather the finished days that aren't written yet.
days=$(python3 -I "$BASE/extract.py" prepare) || { notify "Couldn't read sessions, see log"; exit 1; }
echo "days: ${days:-none}"

# The logical date (a day starts at 05:00), the weekly review still due, pages over their word budget,
# and the open items the user ticked or deleted.
context=$(python3 -I "$BASE/extract.py" context) || { notify "Couldn't read the vault, see log"; exit 1; }
{ read -r today; read -r week; read -r over; read -r closed; } <<<"$context"
echo "today: $today | weekly review due: $week | over budget: $over"
echo "closed open items: $closed"

# Notes saved from app/web chats, waiting to be filed.
mkdir -p "$VAULT/Inbox/Processed" "$VAULT/Projects/Master's 2027" "$VAULT/Life" "$VAULT/Reference"
mapfile -t inbox < <(find "$VAULT/Inbox" -maxdepth 1 -type f -name '*.md' ! -name 'README.md' ! -name '*.sync-conflict-*' | sort)
inbox_list=none
if [ ${#inbox[@]} -gt 0 ]; then inbox_list=$(printf '"%s" ' "${inbox[@]}"); fi
echo "inbox: ${#inbox[@]} note(s)"

# Nothing new and today's brief is there: don't pay for a model run.
if [ -z "$days" ] && [ ${#inbox[@]} -eq 0 ] && [ "$week" = no ] && grep -qs '^## Morning brief' "$VAULT/Journals/$today.md"; then
  python3 -I "$BASE/extract.py" finish
  echo "nothing to do"
  exit 0
fi

# 2. Back up the vault's notes (keep 14 backups).
backup="$BASE/backups/vault-$(date +%F-%H%M%S).tgz"
tar -czf "$backup" -C "$VAULT" --exclude='.obsidian' --exclude='.st*' --exclude='.trash' --exclude='*.png' . --transform='s,^\./,,' || { notify "Backup failed, skipped today's run"; exit 1; }
find "$BASE/backups" -maxdepth 1 -name 'vault-*.tgz' -printf '%T@ %p\n' | sort -rn | tail -n +15 | cut -d' ' -f2- | xargs -r -d '\n' rm --

# When were app/web chats last saved to the Inbox? (the chat-sync prompt runs by hand)
sync_file="$VAULT/Inbox/_last-sync.txt"
if [ -s "$sync_file" ] && last_sync=$(date -d "$(head -1 "$sync_file")" +%s 2>/dev/null); then
  sync_info="$(date -d "@$last_sync" +%d-%m), $(( ($(date +%s) - last_sync) / 86400 )) days ago"
else
  sync_info="never"
fi
echo "last chat sync: $sync_info"
export SYNC_INFO="$sync_info"  # finish puts the reminder in Monday's brief

conflicts=$(find "$VAULT" -name '*.sync-conflict-*' -not -path '*/.stversions/*' | wc -l)
[ "$conflicts" -eq 0 ] || echo "sync conflicts in the vault: $conflicts"

# 3. Let Claude write the journal (edits limited to the vault, user pages denied).
# At login the network can take a moment; wait up to 2 minutes for it.
for _ in $(seq 24); do
  curl -so /dev/null --max-time 5 https://api.anthropic.com && break
  sleep 5
done

prompt=$(<"$BASE/prompt.md")
prompt=${prompt//'~/.local/share/claude-journal'/"$BASE"}
prompt=${prompt//'~/Obsidian/Notes'/"$VAULT"}
prompt=${prompt//TODAY_PLACEHOLDER/"$today"}
prompt=${prompt//WEEK_PLACEHOLDER/"$week"}
prompt=${prompt//BUDGET_PLACEHOLDER/"$over"}
prompt=${prompt//CLOSED_PLACEHOLDER/"$closed"}
prompt=${prompt//INBOX_PLACEHOLDER/"$inbox_list"}

cd "$VAULT" || exit 1
errors="$BASE/work/claude-stderr.txt"
# The time limit is below the service's own, so a hang still reaches the failure message.
result=$(timeout 25m claude -p "$prompt" \
  --model sonnet \
  --permission-mode dontAsk \
  --strict-mcp-config \
  --tools "Read,Glob,Grep,Edit,Write" \
  --add-dir "$BASE/work" \
  --allowedTools "Read" "Glob" "Grep" "Edit(/$VAULT/Journals/**)" "Edit(/$VAULT/Projects/**)" "Edit(/$VAULT/Life/**)" "Edit(/$VAULT/Reference/**)" "Edit(/$VAULT/Deadlines.md)" "Edit(/$VAULT/My Map.canvas)" \
  --disallowedTools "Bash" "WebFetch" "WebSearch" "Edit(/$VAULT/Mine/**)" "Edit(/$VAULT/Home.md)" "Edit(/$VAULT/Today.md)" "Edit(/$VAULT/.obsidian/**)" \
  < /dev/null 9>&- 2>"$errors")
status=$?
cat "$errors"
echo "claude exit $status: $result"
# The sign-in lapses about monthly; say so on screen while there is still time.
login=$(grep -m1 -o 'this sign-in [^.]*' "$errors")

# 4. Safety checks: canvas must still be valid JSON.
if ! python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$VAULT/My Map.canvas"; then
  tar -xzf "$backup" -C "$VAULT" "My Map.canvas"
  echo "canvas was broken, restored from $backup"
fi

if [ $status -ne 0 ]; then
  if grep -qiE 'log ?in|sign-in|authenticat|OAuth|401' <<<"$result $(cat "$errors")"; then
    notify "Journal run failed. If the sign-in ended, run: claude auth login"
  else
    notify "Journal run failed, will retry (log: $LOG)"
  fi
  exit 1
fi

# 5. Check what was written, fill the journal properties, point Today.md at the brief, save the state.
problems=$(python3 -I "$BASE/extract.py" finish "$backup")
finished=$?
[ -z "$problems" ] || echo "check: $problems"

context=$(python3 -I "$BASE/extract.py" context) && echo "still over budget: $(sed -n 3p <<<"$context")"

for f in "${inbox[@]}"; do mv --backup=numbered -- "$f" "$VAULT/Inbox/Processed/"; done
notify "$(tail -1 <<<"${result:-Journal updated}")${problems:+
Check: $problems}${login:+
Claude: $login. Run: claude auth login}"
exit $finished
