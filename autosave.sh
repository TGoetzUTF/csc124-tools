#!/usr/bin/env bash
#
# CSC 124 autosave — saves a snapshot (a local git commit) of the assignment
# folder every couple of minutes, but only when something changed.
# Snapshots stay in the workspace; `submit` uploads them with the next submission.
#
#   bash autosave.sh /home/coder/Week6-ArkManager &
#
# Started by `submit`, and (optionally) by the workspace template at startup.
# Only one copy runs per workspace: starting a new one stops the old one.

set -u

dir="${1:-}"
[ -n "$dir" ] && [ -d "$dir" ] || { echo "usage: autosave.sh <assignment folder>"; exit 1; }

INTERVAL="${CSC124_AUTOSAVE_INTERVAL:-120}"   # seconds between checks
PIDFILE="$HOME/.csc124-autosave.pid"
DIRFILE="$HOME/.csc124-autosave-dir"
PAUSE="$HOME/.csc124-autosave.pause"           # submit creates this while it runs

# Replace any older copy.
old=$(cat "$PIDFILE" 2>/dev/null || true)
if [ -n "$old" ] && [ "$old" != "$$" ] && kill -0 "$old" 2>/dev/null; then
  kill "$old" 2>/dev/null
fi
echo "$$" > "$PIDFILE"
(cd "$dir" && pwd) > "$DIRFILE"

cd "$dir" || exit 1

if [ ! -d .git ]; then
  git init -q -b main 2>/dev/null || { git init -q; git branch -M main 2>/dev/null || true; }
fi
if [ ! -f .gitignore ]; then
  cat > .gitignore <<'IGNORE'
# Build output
bin/
obj/
# Hidden folders and files (editor settings, caches), except the ones we need
/.*
!/.gitignore
!/.github/
IGNORE
fi

while true; do
  sleep "$INTERVAL"

  # A newer autosave took over: stop.
  [ "$(cat "$PIDFILE" 2>/dev/null)" = "$$" ] || exit 0

  # submit is running. Ignore a pause file older than 10 minutes, in case
  # submit was killed before it could remove it.
  if [ -f "$PAUSE" ] && [ -z "$(find "$PAUSE" -mmin +10 2>/dev/null)" ]; then
    continue
  fi
  [ -f .git/index.lock ] && continue

  git add -A >/dev/null 2>&1 || continue
  git diff --cached --quiet 2>/dev/null && continue

  stat=$(git diff --cached --shortstat 2>/dev/null | sed 's/^ *//')
  name=$(git config user.name 2>/dev/null || true)
  email=$(git config user.email 2>/dev/null || true)
  git -c user.name="${name:-CSC 124 Autosave}" -c user.email="${email:-autosave@csc124.local}" \
      commit -q -m "Autosave $(date '+%Y-%m-%d %H:%M') - $stat" >/dev/null 2>&1
done
