#!/bin/bash
# Removes what setup.sh added, asking before each part.
# Never touches your apps in ~/Apps/<Name>, their GitHub repos, or the Homebrew tools.

set -u
B=$'\033[1m'; G=$'\033[32m'; N=$'\033[0m'
ok() { printf "  ${G}✔${N} %s\n" "$1"; }
yesno() { local a; printf "  %s [y/N] " "$1"; IFS= read -r a; case "$a" in y|Y|yes) return 0 ;; *) return 1 ;; esac; }

APPS="$HOME/Apps"
LABELS="local.iphone-app-pipeline.claude-rc com.bugboysworld.claude-rc"

printf "\n${B}Uninstall the iPhone app pipeline${N}\n\n"

if yesno "Stop the always-on Claude session and remove its login agent?"; then
  for l in $LABELS; do
    launchctl bootout "gui/$(id -u)/$l" 2>/dev/null
    rm -f "$HOME/Library/LaunchAgents/$l.plist"
  done
  tmux kill-session -t apps 2>/dev/null
  ok "Login agent removed and session stopped"
fi

if yesno "Remove the templates and tools in ~/Apps/_templates?"; then
  rm -rf "$APPS/_templates" && ok "Removed ~/Apps/_templates"
fi

if yesno "Remove the standing rules (~/Apps/CLAUDE.md and ~/Apps/.claude)? Your app folders stay."; then
  rm -f "$APPS/CLAUDE.md"; rm -rf "$APPS/.claude"
  ok "Removed the standing rules"
fi

if yesno "Remove the grill-me skill from ~/.claude/skills?"; then
  rm -rf "$HOME/.claude/skills/grill-me" && ok "Removed grill-me"
fi

if yesno "Remove saved setup answers (~/.config/iphone-app-pipeline)?"; then
  rm -rf "$HOME/.config/iphone-app-pipeline" && ok "Removed saved answers"
fi

if yesno "Delete your App Store Connect API key and env (~/.appstoreconnect)? Revoke the key in App Store Connect too."; then
  rm -rf "$HOME/.appstoreconnect" && ok "Removed ~/.appstoreconnect"
fi

if yesno "Delete the Android signing key and env (~/.androidkeys)? Only if you have a backup or will never update those apps again."; then
  rm -rf "$HOME/.androidkeys" && ok "Removed ~/.androidkeys"
fi

printf "\nLeft in place: your apps in ~/Apps, their GitHub repos, Xcode, Homebrew and its tools,\n"
printf "Claude Code, the Android SDK, your Firebase project, and your power settings (change those in System Settings > Energy).\n\n"
