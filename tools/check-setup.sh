#!/bin/bash
# Checks the iPhone app pipeline setup. Read-only: changes nothing on the Mac
# (it makes one read-only request to App Store Connect to test the API key).
# Run:  bash ~/Apps/_templates/tools/check-setup.sh

PASS=0; FAIL=0; WARN=0
ok()   { printf "  \033[32m✔\033[0m %s\n" "$1"; PASS=$((PASS+1)); }
bad()  { printf "  \033[31m✘\033[0m %s\n" "$1"; FAIL=$((FAIL+1)); }
warn() { printf "  \033[33m!\033[0m %s\n" "$1"; WARN=$((WARN+1)); }
section() { printf "\n\033[1m%s\033[0m\n" "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }
perm() { stat -f "%Lp" "$1" 2>/dev/null; }

ASC="$HOME/.appstoreconnect"
APPS="$HOME/Apps"
T="$APPS/_templates"
LABEL="local.iphone-app-pipeline.claude-rc"

section "Apple developer account and API key"
if [ -d "$ASC" ]; then
  [ "$(perm "$ASC")" = "700" ] && ok "~/.appstoreconnect exists (private)" || warn "~/.appstoreconnect permissions are $(perm "$ASC"); run: chmod 700 ~/.appstoreconnect"
else
  bad "~/.appstoreconnect folder missing"
fi
P8=$(ls "$ASC"/AuthKey_*.p8 2>/dev/null | head -1)
if [ -n "$P8" ]; then
  [ "$(perm "$P8")" = "600" ] && ok "API key found: $(basename "$P8")" || warn "$(basename "$P8") permissions are $(perm "$P8"); run: chmod 600 \"$P8\""
else
  bad "No AuthKey_*.p8 in ~/.appstoreconnect"
fi
if [ -f "$ASC/env" ]; then
  for v in ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_PATH TEAM_ID; do
    val=$(grep -E "^$v=" "$ASC/env" | head -1 | cut -d= -f2- | tr -d '"' )
    if [ -z "$val" ] || [[ "$val" == *"…"* ]] || [[ "$val" == *"XXXX"* ]] || [[ "$val" == *"<you>"* ]]; then
      bad "env: $v is missing or still a placeholder"
    else
      ok "env: $v is set"
    fi
  done
  TE=$(grep -E "^TESTER_EMAIL=" "$ASC/env" | cut -d= -f2- | tr -d '"')
  [ -n "$TE" ] && ok "env: TESTER_EMAIL is set ($TE)" || warn "env: TESTER_EMAIL missing; 'Set up TestFlight' needs it (re-run setup.sh)"
  KP=$(grep -E "^ASC_KEY_PATH=" "$ASC/env" | cut -d= -f2- | tr -d '"')
  KP="${KP/#\~/$HOME}"
  [ -n "$KP" ] && { [ -f "$KP" ] && ok "ASC_KEY_PATH points to a real file" || bad "ASC_KEY_PATH points to a file that doesn't exist: $KP"; }
  KID=$(grep -E "^ASC_KEY_ID=" "$ASC/env" | cut -d= -f2- | tr -d '"')
  [ -n "$P8" ] && [ -n "$KID" ] && { [[ "$(basename "$P8")" == "AuthKey_$KID.p8" ]] && ok "Key ID matches the .p8 file name" || warn "ASC_KEY_ID ($KID) doesn't match the .p8 file name ($(basename "$P8"))"; }
  TEAM=$(grep -E "^TEAM_ID=" "$ASC/env" | cut -d= -f2- | tr -d '"')
else
  bad "~/.appstoreconnect/env missing"
fi
RUBY=""
for r in /opt/homebrew/opt/ruby/bin/ruby /usr/local/opt/ruby/bin/ruby /usr/bin/ruby; do [ -x "$r" ] && { RUBY="$r"; break; }; done
if [ -n "$RUBY" ] && [ -f "$T/tools/verify-asc-key.rb" ] && [ -n "${KID:-}" ] && [ -n "${KP:-}" ] && [ -f "${KP:-/nonexistent}" ]; then
  ISS=$(grep -E "^ASC_ISSUER_ID=" "$ASC/env" | cut -d= -f2- | tr -d '"')
  MSG=$("$RUBY" "$T/tools/verify-asc-key.rb" "$KID" "$ISS" "$KP" 2>&1)
  [ $? -eq 0 ] && ok "$MSG" || bad "API key test: $MSG"
else
  warn "Skipped the live API key test (needs ruby and the key files)"
fi
warn "Can't check from Terminal: Xcode > Settings > Accounts is signed in with your Apple ID (optional with an Admin key)"

section "Tools and rules"
if xcode-select -p 2>/dev/null | grep -q "Xcode.*\.app"; then
  ok "$(xcodebuild -version 2>/dev/null | head -1) selected"
  xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1 && ok "Xcode license accepted and first launch done" || bad "Xcode first launch not finished; run: sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch"
  xcodebuild -showsdks 2>/dev/null | grep -q iphoneos && ok "iOS SDK installed" || bad "iOS platform missing; run: xcodebuild -downloadPlatform iOS"
  xcrun simctl list devices available 2>/dev/null | grep -q "iPhone" && ok "iPhone simulators available" || bad "No iPhone simulators; run: xcodebuild -downloadPlatform iOS"
else
  bad "Full Xcode not selected (xcode-select -p: $(xcode-select -p 2>/dev/null)); run: sudo xcode-select -s /Applications/Xcode.app"
fi
for t in brew gh fastlane xcodegen tmux claude python3 git; do
  have "$t" && ok "$t installed" || bad "$t not found on PATH"
done
have gh && { gh auth status >/dev/null 2>&1 && ok "gh signed in as $(gh api user -q .login 2>/dev/null)" || bad "gh not signed in; run: gh auth login"; }
[ -n "$(git config --global user.name)" ] && [ -n "$(git config --global user.email)" ] && ok "git name and email set" || bad "git user.name or user.email not set"
[ -d "$HOME/.claude/skills/grill-me" ] && [ -f "$HOME/.claude/skills/grill-me/SKILL.md" ] && ok "grill-me skill installed" || bad "grill-me skill missing from ~/.claude/skills"

if [ -f "$APPS/CLAUDE.md" ]; then
  ok "~/Apps/CLAUDE.md exists"
  grep -qE "YOURPREFIX|YOUR_TEAM_ID|\{\{[A-Z_]+\}\}" "$APPS/CLAUDE.md" && bad "CLAUDE.md still has an unfilled placeholder" || ok "CLAUDE.md placeholders filled in"
  [ -n "$TEAM" ] && { grep -q "$TEAM" "$APPS/CLAUDE.md" && ok "CLAUDE.md Team ID matches env TEAM_ID" || warn "CLAUDE.md doesn't contain env TEAM_ID ($TEAM)"; }
else
  bad "~/Apps/CLAUDE.md missing"
fi
[ -f "$T/app-CLAUDE-template.md" ] && ok "app CLAUDE template in place" || bad "~/Apps/_templates/app-CLAUDE-template.md missing"
if [ -f "$APPS/.claude/settings.json" ]; then
  python3 -c "import json,sys;json.load(open(sys.argv[1]))" "$APPS/.claude/settings.json" 2>/dev/null && ok "~/Apps/.claude/settings.json is valid JSON" || bad "~/Apps/.claude/settings.json is not valid JSON"
else
  bad "~/Apps/.claude/settings.json missing"
fi

section "Always-on session"
SLEEP=$(pmset -g 2>/dev/null | awk '$1=="sleep"{print $2}')
[ "$SLEEP" = "0" ] && ok "System sleep is off" || bad "System sleep is $SLEEP min; turn on 'Prevent automatic sleeping' in Energy settings"
[ "$(pmset -g 2>/dev/null | awk '$1=="autorestart"{print $2}')" = "1" ] && ok "Restarts after power failure" || warn "autorestart is off; turn on 'Start up automatically after a power failure'"
[ "$(pmset -g 2>/dev/null | awk '$1=="womp"{print $2}')" = "1" ] && ok "Wake for network access is on" || warn "Wake for network access is off"
[ -x "$T/tools/start-claude-rc.sh" ] && ok "start-claude-rc.sh in place and executable" || bad "~/Apps/_templates/tools/start-claude-rc.sh missing or not executable"
launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1 && ok "Login agent loaded" || bad "Login agent $LABEL not loaded (re-run setup.sh)"
tmux has-session -t apps 2>/dev/null && ok "tmux session 'apps' is running" || bad "tmux session 'apps' not running"
[ -d /Applications/Tailscale.app ] && ok "Tailscale installed" || warn "Tailscale not installed (needed only for rescue access from the road)"
warn "Can't check from Terminal: Screen Sharing is on, and your phone has scanned the Remote Control QR code"

section "fastlane template"
F="$T/fastlane"
if [ -f "$F/Appfile" ]; then
  grep -qE "YOURPREFIX|\{\{PREFIX\}\}" "$F/Appfile" && bad "Appfile still has a prefix placeholder" || ok "Appfile prefix set: $(grep -o 'app_identifier("[^"]*")' "$F/Appfile")"
  grep -q "APPNAME" "$F/Appfile" && ok "Appfile keeps the APPNAME placeholder" || warn "Appfile has no APPNAME placeholder (Claude fills it per app)"
  grep -q 'ENV\["TEAM_ID"\]' "$F/Appfile" && ok "Appfile reads TEAM_ID from env" || warn "Appfile doesn't read TEAM_ID from env"
else
  bad "~/Apps/_templates/fastlane/Appfile missing"
fi
if [ -f "$F/Fastfile" ]; then
  for ln in beta register_bundle testflight_setup; do
    grep -q "lane :$ln" "$F/Fastfile" && ok "Fastfile has the $ln lane" || bad "Fastfile has no '$ln' lane (re-run setup.sh)"
  done
  if [ -n "$RUBY" ]; then "$RUBY" -c "$F/Fastfile" >/dev/null 2>&1 && ok "Fastfile syntax OK" || bad "Fastfile has a syntax error (check curly quotes from copy-paste)"; fi
  grep -q "[“”‘’]" "$F/Fastfile" "$F/Appfile" 2>/dev/null && bad "Curly quotes found in Fastfile/Appfile; replace them with straight quotes"
else
  bad "~/Apps/_templates/fastlane/Fastfile missing"
fi
[ -f "$F/.env" ] && grep -q "APP_SCHEME=" "$F/.env" && ok ".env with APP_SCHEME in place" || bad "~/Apps/_templates/fastlane/.env missing or has no APP_SCHEME line"

section "Draw Things (optional)"
[ -x "$T/tools/finish-image.sh" ] && ok "finish-image.sh in place" || bad "~/Apps/_templates/tools/finish-image.sh missing (re-run setup.sh)"
[ -x "$T/tools/gen-image.py" ] && ok "gen-image.py in place (HTTP fallback)" || warn "gen-image.py missing (only needed in HTTP mode)"
if [ -d "/Applications/Draw Things.app" ]; then
  ok "Draw Things installed"
  MC="$(curl -s -m 3 -o /dev/null -w '%{http_code}' http://127.0.0.1:7861/mcp 2>/dev/null)"
  if [ -n "$MC" ] && [ "$MC" != "000" ]; then
    ok "Draw Things MCP server answering on port 7861"
    claude mcp get drawthings >/dev/null 2>&1 && ok "drawthings MCP server registered with Claude Code" || bad "drawthings MCP server not registered; run: claude mcp add --scope user --transport http drawthings http://127.0.0.1:7861/mcp"
  elif curl -s -m 3 -o /dev/null http://127.0.0.1:7860; then
    warn "Draw Things is in HTTP mode (port 7860); MCP is recommended: Settings > API Server > Protocol: MCP"
  else
    warn "Draw Things server not answering; open the app and turn on Settings > API Server (Protocol: MCP)"
  fi
else
  warn "Draw Things not installed (optional; Claude uses placeholder icons without it)"
fi

section "Android (optional)"
AK="$HOME/.androidkeys"
if [ ! -f "$AK/env" ]; then
  warn "Android not set up (optional; run setup.sh and answer yes to Android)"
else
  aval() { grep -E "^$1=" "$AK/env" | head -1 | cut -d= -f2-; }
  [ "$(perm "$AK")" = "700" ] && ok "~/.androidkeys exists (private)" || warn "~/.androidkeys permissions are $(perm "$AK"); run: chmod 700 ~/.androidkeys"
  KS="$(aval ANDROID_KEYSTORE)"
  [ -f "$KS" ] && [ "$(perm "$KS")" = "600" ] && ok "Signing key in place" || bad "Signing key missing or not private: $KS"
  [ -n "$(aval ANDROID_STORE_PASSWORD)" ] && ok "Signing key password saved in env" || bad "ANDROID_STORE_PASSWORD missing from ~/.androidkeys/env"
  if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; then ok "Java: $("$JAVA_HOME/bin/java" -version 2>&1 | head -1)"; else bad "JAVA_HOME not set to a JDK (open a new Terminal window, or re-run setup.sh)"; fi
  [ -n "${ANDROID_HOME:-}" ] && [ -d "$ANDROID_HOME" ] && ok "ANDROID_HOME set" || bad "ANDROID_HOME not set (open a new Terminal window, or re-run setup.sh)"
  for t in sdkmanager adb emulator gradle firebase; do have "$t" && ok "$t installed" || bad "$t not found on PATH"; done
  if [ -n "${ANDROID_HOME:-}" ]; then
    ls "$ANDROID_HOME/platforms" 2>/dev/null | grep -q android- && ok "Android platform: $(ls "$ANDROID_HOME/platforms" | sort -V | tail -1)" || bad "No Android platform installed"
  fi
  have avdmanager && { avdmanager list avd -c 2>/dev/null | grep -qx "$(aval ANDROID_AVD)" && ok "Emulator '$(aval ANDROID_AVD)' exists" || warn "Emulator '$(aval ANDROID_AVD)' missing (smoke tests won't run)"; }
  FP="$(aval FIREBASE_PROJECT)"
  if have firebase; then
    if firebase projects:list --json 2>/dev/null | grep -q "\"projectId\": *\"$FP\""; then
      ok "Firebase signed in; project $FP found"
      firebase appdistribution:groups:list --project "$FP" 2>/dev/null | grep -qw friends && ok "Tester group 'friends' exists" || warn "No 'friends' tester group yet (App Distribution > Get started, then re-run setup.sh)"
    else
      bad "Firebase not signed in, or project $FP not found (run: firebase login)"
    fi
  fi
  [ -x "$T/tools/android.sh" ] && ok "android.sh in place" || bad "~/Apps/_templates/tools/android.sh missing"
fi

printf "\n\033[1mResult:\033[0m %d passed, %d warnings, %d failed\n" "$PASS" "$WARN" "$FAIL"
[ "$FAIL" -eq 0 ] && echo "Ready for your first app." || echo "Fix the ✘ items, then run this again."
