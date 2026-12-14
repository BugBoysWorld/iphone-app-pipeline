#!/bin/zsh -l
# Keeps the always-on Claude Code Remote Control session running in tmux.
# Installed to ~/Apps/_templates/tools/start-claude-rc.sh by setup.sh.
# The login agent runs it at login and every 5 minutes. Safe to run any number of times.

SESSION="apps"
LOG="$HOME/Library/Logs/claude-rc.log"

# Open Draw Things in the background (if installed) so its image API is ready.
if [ -d "/Applications/Draw Things.app" ] && ! pgrep -f "Draw Things.app/Contents/MacOS" >/dev/null; then
  open -g -a "Draw Things" 2>/dev/null
fi

if tmux has-session -t "$SESSION" 2>/dev/null; then
  exit 0
fi

if ! command -v claude >/dev/null 2>&1; then
  echo "$(date '+%F %T') claude not found on PATH; is ~/.local/bin in ~/.zprofile?" >> "$LOG"
  exit 1
fi

echo "$(date '+%F %T') starting tmux session '$SESSION'" >> "$LOG"
# --spawn same-dir skips the first-run "spawn mode" question, which would hang an unattended start.
# The loop restarts Claude if it exits (for example after Ctrl-C while attached), so the
# tmux session stays up. To leave an attached session, press Ctrl-B then D.
tmux new-session -d -s "$SESSION" -c "$HOME/Apps" /bin/zsh -lc '
  trap "" INT
  while true; do
    claude remote-control --spawn same-dir --name "iPhone Apps"
    echo
    echo "Claude exited. Restarting in 5 seconds. (To leave this window: Ctrl-B, then D.)"
    sleep 5
  done'
