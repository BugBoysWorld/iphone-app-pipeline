#!/bin/bash
# iphone-app-pipeline: one-time setup for building iPhone apps with Claude Code
# from anywhere, built on this Mac and shipped to TestFlight.
#
# Usage:  ./setup.sh            set up (safe to run again; it skips what's done)
#         ./setup.sh --dry-run  ask the questions and show what would change, change nothing
#
# Written for macOS's built-in bash 3.2: no associative arrays or ${var,,}.

set -u

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
APPS="$HOME/Apps"
T="$APPS/_templates"
ASC="$HOME/.appstoreconnect"
CONF_DIR="$HOME/.config/iphone-app-pipeline"
CONF="$CONF_DIR/config"
LABEL="local.iphone-app-pipeline.claude-rc"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
STAMP="$(date +%Y%m%d-%H%M%S)"
DRY=0

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY=1 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg"; exit 2 ;;
  esac
done

# ---------- output helpers ----------
B=$'\033[1m'; G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; D=$'\033[2m'; N=$'\033[0m'
STEP_NO=0; STEP_TOTAL=10
step() { STEP_NO=$((STEP_NO+1)); printf "\n${B}[%d/%d] %s${N}\n" "$STEP_NO" "$STEP_TOTAL" "$1"; }
ok()   { printf "  ${G}✔${N} %s\n" "$1"; }
info() { printf "  %s\n" "$1"; }
warn() { printf "  ${Y}!${N} %s\n" "$1"; }
die()  { printf "\n  ${R}✘ %s${N}\n\n" "$1"; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }
MANUAL=()   # manual steps still open, printed at the end
todo() { MANUAL+=("$1"); }

# run CMD...  (prints instead of running in --dry-run)
run() {
  if [ "$DRY" -eq 1 ]; then printf "  ${D}[dry-run] %s${N}\n" "$*"; return 0; fi
  "$@"
}

# ask VAR "Question" "default" "regex" "hint"
ask() {
  local var="$1" q="$2" def="${3:-}" re="${4:-}" hint="${5:-}" ans
  [ -z "$hint" ] && hint="That doesn't look right."
  while true; do
    if [ -n "$def" ]; then printf "  %s ${D}[%s]${N}: " "$q" "$def"; else printf "  %s: " "$q"; fi
    IFS= read -r ans
    ans="${ans:-$def}"
    # trim spaces
    ans="$(printf '%s' "$ans" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    if [ -z "$ans" ]; then warn "This one is required."; continue; fi
    if [ -n "$re" ] && ! printf '%s' "$ans" | grep -Eq "$re"; then warn "$hint Try again."; continue; fi
    printf -v "$var" '%s' "$ans"
    return 0
  done
}

# yesno "Question" y|n  -> returns 0 for yes
yesno() {
  local q="$1" def="${2:-y}" ans hint="[Y/n]"
  [ "$def" = "n" ] && hint="[y/N]"
  printf "  %s %s " "$q" "$hint"
  IFS= read -r ans
  ans="${ans:-$def}"
  case "$ans" in y|Y|yes|YES|Yes) return 0 ;; *) return 1 ;; esac
}

pause() { printf "  %s " "${1:-Press Enter to continue.}"; IFS= read -r _; }

# Escape a value for use as a sed replacement with | as the delimiter.
sedesc() { printf '%s' "$1" | sed -e 's/[\\|&]/\\&/g'; }

# render TEMPLATE > stdout, filling {{PLACEHOLDERS}}
render() {
  sed -e "s|{{NAME}}|$(sedesc "$NAME")|g" \
      -e "s|{{PREFIX}}|$(sedesc "$PREFIX")|g" \
      -e "s|{{TEAM_ID}}|$(sedesc "$TEAM_ID")|g" \
      -e "s|{{GH_OWNER}}|$(sedesc "$GH_OWNER")|g" \
      -e "s|{{LABEL}}|$(sedesc "$LABEL")|g" \
      -e "s|{{HOME}}|$(sedesc "$HOME")|g" \
      "$1"
}

# install_file SOURCE DEST MODE
# New file: write it. Same content: skip. Different: show the diff and ask (keeps a .bak copy).
install_file() {
  local src="$1" dest="$2" mode="${3:-644}" short="${2/#$HOME/~}"
  if [ -f "$dest" ] && cmp -s "$src" "$dest"; then
    ok "$short (already up to date)"
    [ "$DRY" -eq 0 ] && chmod "$mode" "$dest"
    return 0
  fi
  if [ -f "$dest" ]; then
    warn "$short already exists and is different:"
    diff -u "$dest" "$src" | sed -n '3,40p' | sed 's/^/      /'
    if [ "$DRY" -eq 1 ]; then printf "  ${D}[dry-run] would ask to replace %s${N}\n" "$short"; return 0; fi
    if yesno "Replace it with the new version? (a copy of yours is kept as .bak)" n; then
      cp -p "$dest" "$dest.bak.$STAMP"
    else
      info "Kept your version of $short"
      return 0
    fi
  fi
  if [ "$DRY" -eq 1 ]; then printf "  ${D}[dry-run] would write %s${N}\n" "$short"; return 0; fi
  mkdir -p "$(dirname "$dest")"
  cp "$src" "$dest" && chmod "$mode" "$dest" && ok "$short"
}

# install_rendered TEMPLATE DEST MODE
install_rendered() {
  local tmp; tmp="$(mktemp)"
  render "$1" > "$tmp"
  install_file "$tmp" "$2" "${3:-644}"
  rm -f "$tmp"
}

# add_line FILE LINE  (append once)
add_line() {
  local file="$1" line="$2"
  grep -qsF "$line" "$file" && return 0
  if [ "$DRY" -eq 1 ]; then printf "  ${D}[dry-run] would add to %s: %s${N}\n" "${file/#$HOME/~}" "$line"; return 0; fi
  printf '\n%s\n' "$line" >> "$file"
  ok "Added to ${file/#$HOME/~}: $line"
}

printf "\n${B}iPhone app pipeline setup${N}\n"
[ "$DRY" -eq 1 ] && printf "${Y}Dry run: nothing will be installed or changed.${N}\n"
printf "${D}You'll be asked before anything needs your password. Ctrl-C stops at any time; running again picks up where you left off.${N}\n"

# =====================================================================
step "Checking this Mac"
[ "$(uname -s)" = "Darwin" ] || die "This only runs on macOS."
ok "macOS $(sw_vers -productVersion)"
if [ "$(uname -m)" = "arm64" ]; then ok "Apple Silicon"; else warn "Intel Mac: this should work, but it's only been tested on Apple Silicon."; fi
for f in templates/CLAUDE.md templates/app-CLAUDE.md templates/settings.json templates/launchagent.plist \
         templates/fastlane/Appfile templates/fastlane/Fastfile templates/fastlane/.env \
         tools/check-setup.sh tools/gen-image.py tools/start-claude-rc.sh tools/verify-asc-key.rb; do
  [ -f "$REPO_DIR/$f" ] || die "Missing $f. Run setup.sh from inside the cloned repo."
done
ok "Repo files present"

# =====================================================================
step "Command-line tools and Homebrew"
if xcode-select -p >/dev/null 2>&1; then
  ok "Command Line Tools installed"
else
  info "Apple's Command Line Tools (git, compilers) are needed first."
  run xcode-select --install
  [ "$DRY" -eq 0 ] && pause "A macOS window opened. Click Install, wait for it to finish, then press Enter."
  xcode-select -p >/dev/null 2>&1 || [ "$DRY" -eq 1 ] || die "Command Line Tools still missing. Finish that install, then run ./setup.sh again."
fi

if ! have brew; then
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
fi
if have brew; then
  ok "Homebrew installed"
else
  info "Homebrew installs the other tools. Its installer asks for your Mac password."
  if yesno "Install Homebrew now?" y; then
    run /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -x "$b" ] && eval "$("$b" shellenv)" && break; done
  fi
  have brew || [ "$DRY" -eq 1 ] || die "Homebrew is required. Install it from https://brew.sh, then run ./setup.sh again."
fi
if have brew; then
  BREW_BIN="$(command -v brew)"
  add_line "$HOME/.zprofile" "eval \"\$($BREW_BIN shellenv)\""
fi
add_line "$HOME/.zprofile" 'export PATH="$HOME/.local/bin:$PATH"'
export PATH="$HOME/.local/bin:$PATH"

MISSING=()
for p in gh fastlane xcodegen tmux; do have "$p" || MISSING+=("$p"); done
if [ ${#MISSING[@]} -eq 0 ]; then
  ok "gh, fastlane, xcodegen and tmux installed"
else
  info "Installing: ${MISSING[*]}"
  run brew install "${MISSING[@]}" || die "brew install failed. Fix the error above, then run ./setup.sh again."
  [ "$DRY" -eq 0 ] && ok "Installed ${MISSING[*]}"
fi

# =====================================================================
step "Xcode"
XCODE="$(ls -d /Applications/Xcode*.app 2>/dev/null | head -1)"
while [ -z "$XCODE" ]; do
  info "Xcode isn't installed. It comes from the Mac App Store (free, but a large download)."
  if [ "$DRY" -eq 1 ]; then printf "  ${D}[dry-run] would open the App Store page for Xcode${N}\n"; XCODE="(dry-run)"; break; fi
  yesno "Open the App Store page for Xcode now?" y && open "macappstore://apps.apple.com/app/xcode/id497799835"
  pause "Install Xcode, open it once and let it finish installing components, then press Enter. (Ctrl-C to stop and run ./setup.sh later.)"
  XCODE="$(ls -d /Applications/Xcode*.app 2>/dev/null | head -1)"
done
if [ "$XCODE" != "(dry-run)" ]; then
  ok "Found $(basename "$XCODE")"
  if ! xcode-select -p 2>/dev/null | grep -q "\.app/Contents/Developer"; then
    info "Pointing the command-line tools at Xcode (needs your password)."
    run sudo xcode-select -s "$XCODE/Contents/Developer"
  fi
  if xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
    ok "Xcode license accepted and first launch done"
  else
    info "Accepting the Xcode license and finishing first launch (needs your password)."
    run sudo xcodebuild -license accept
    run sudo xcodebuild -runFirstLaunch
  fi
  if xcrun simctl list runtimes 2>/dev/null | grep -q "iOS"; then
    ok "iOS simulator runtime installed"
  else
    info "Downloading the iOS platform and simulator. This can take a while."
    run xcodebuild -downloadPlatform iOS || warn "iOS platform download failed; try it in Xcode > Settings > Components."
  fi
  [ "$DRY" -eq 0 ] && ok "$(xcodebuild -version 2>/dev/null | head -1)"
fi

# =====================================================================
step "Claude Code"
if have claude; then
  ok "Claude Code installed ($(claude --version 2>/dev/null | head -1))"
else
  info "Installing Claude Code with Anthropic's installer."
  run /bin/bash -c "curl -fsSL https://claude.ai/install.sh | bash"
  hash -r
  have claude || [ "$DRY" -eq 1 ] || die "Claude Code didn't install. See https://code.claude.com/docs, then run ./setup.sh again."
fi
if [ "$DRY" -eq 0 ]; then
  if ! yesno "Have you already signed in to Claude Code on this Mac?" n; then
    info "Open a new Terminal window and run:  claude"
    info "Sign in with your Claude account, then type /exit."
    pause "Press Enter here when you've signed in."
  fi
fi

# =====================================================================
step "GitHub"
if gh auth status >/dev/null 2>&1; then
  ok "gh signed in as $(gh api user -q .login 2>/dev/null)"
else
  info "Sign in to GitHub so Claude can create a private repo for each app."
  run gh auth login --hostname github.com --git-protocol https --web
  gh auth status >/dev/null 2>&1 || [ "$DRY" -eq 1 ] || die "GitHub sign-in didn't finish. Run ./setup.sh again."
fi
if [ -z "$(git config --global user.name)" ]; then
  ask GIT_NAME "Your name for git commits" "" ""
  run git config --global user.name "$GIT_NAME"
fi
if [ -z "$(git config --global user.email)" ]; then
  ask GIT_EMAIL "Your email for git commits" "" "^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$" "That isn't an email address."
  run git config --global user.email "$GIT_EMAIL"
fi
ok "git commits as $(git config --global user.name 2>/dev/null) <$(git config --global user.email 2>/dev/null)>"

# =====================================================================
step "Your details"
# Defaults: last run's answers, then the existing env file, then sensible guesses. Nothing secret is saved here.
NAME=""; PREFIX=""; TEAM_ID=""; GH_OWNER=""; ASC_KEY_ID=""; ASC_ISSUER_ID=""; TESTER_EMAIL=""
# shellcheck disable=SC1090
[ -f "$CONF" ] && . "$CONF"
envval() { grep -E "^$1=" "$ASC/env" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'; }
[ -z "$TEAM_ID" ] && TEAM_ID="$(envval TEAM_ID)"
[ -z "$ASC_KEY_ID" ] && ASC_KEY_ID="$(envval ASC_KEY_ID)"
[ -z "$ASC_ISSUER_ID" ] && ASC_ISSUER_ID="$(envval ASC_ISSUER_ID)"
[ -z "$NAME" ] && NAME="$(git config --global user.name 2>/dev/null | awk '{print $1}')"
[ -z "$GH_OWNER" ] && GH_OWNER="$(gh api user -q .login 2>/dev/null)"
[ -z "$TESTER_EMAIL" ] && TESTER_EMAIL="$(envval TESTER_EMAIL)"
[ -z "$TESTER_EMAIL" ] && TESTER_EMAIL="$(git config --global user.email 2>/dev/null)"

info "Where to find these:"
info "  Team ID: developer.apple.com > Account > Membership details (10 characters)"
info "  Key ID and Issuer ID: App Store Connect > Users and Access > Integrations > App Store Connect API"
info "  The key must be a Team key with the ${B}Admin${N} role. App Manager can't do cloud signing,"
info "  and a key's role can't be changed later."
echo
ask NAME     "Your first name (used in Claude's rules)" "$NAME" "^[^|{}]+$" "Letters only, please."
ask TEAM_ID  "Apple Team ID" "$TEAM_ID" "^[A-Z0-9]{10}$" "A Team ID is 10 capital letters and digits."
ask PREFIX   "Bundle ID prefix (reverse domain, e.g. com.yourname)" "$PREFIX" "^[a-z][a-z0-9-]*(\.[a-z0-9-]+)+$" "Use lowercase like com.yourname."
ask GH_OWNER "GitHub account for app repos" "$GH_OWNER" "^[A-Za-z0-9-]+$" "Just the account name, no URL."
ask ASC_KEY_ID "App Store Connect Key ID" "$ASC_KEY_ID" "^[A-Z0-9]{10}$" "A Key ID is 10 capital letters and digits."
ask TESTER_EMAIL "Your Apple ID email (added to each app's TestFlight group)" "$TESTER_EMAIL" "^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$" "That isn't an email address."
ask ASC_ISSUER_ID "App Store Connect Issuer ID" "$ASC_ISSUER_ID" "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$" "The Issuer ID looks like 12345678-abcd-1234-abcd-1234567890ab."

# Find the .p8 key file.
KEY_DEST="$ASC/AuthKey_$ASC_KEY_ID.p8"
P8=""
for c in "$KEY_DEST" "$HOME/Downloads/AuthKey_$ASC_KEY_ID.p8" "$HOME/Desktop/AuthKey_$ASC_KEY_ID.p8"; do
  [ -f "$c" ] && { P8="$c"; break; }
done
if [ -n "$P8" ]; then
  ok "Found key file ${P8/#$HOME/~}"
else
  OTHERS="$(ls "$HOME"/Downloads/AuthKey_*.p8 "$HOME"/Desktop/AuthKey_*.p8 "$ASC"/AuthKey_*.p8 2>/dev/null | tr '\n' ' ')"
  [ -n "$OTHERS" ] && warn "Found key files, but none named AuthKey_$ASC_KEY_ID.p8: $OTHERS"
  while [ -z "$P8" ]; do
    printf "  Drag the AuthKey_%s.p8 file into this window (or type its path), then press Enter: " "$ASC_KEY_ID"
    IFS= read -r p
    p="$(printf '%s' "$p" | sed -e "s/^[[:space:]]*//" -e "s/[[:space:]]*$//" -e "s/^'//" -e "s/'$//" -e 's/^"//' -e 's/"$//' -e 's/\\ / /g')"
    p="${p/#\~/$HOME}"
    if [ -f "$p" ]; then P8="$p"; else warn "No file at $p"; fi
  done
fi
grep -q "BEGIN PRIVATE KEY" "$P8" || die "${P8/#$HOME/~} doesn't look like an App Store Connect key (.p8)."
case "$(basename "$P8")" in
  "AuthKey_$ASC_KEY_ID.p8") ;;
  *) warn "The file name doesn't contain Key ID $ASC_KEY_ID. Make sure it's the right key."
     yesno "Use it anyway?" n || die "Stopped. Download the key that matches Key ID $ASC_KEY_ID, then run ./setup.sh again." ;;
esac

if [ "$DRY" -eq 0 ]; then
  mkdir -p "$CONF_DIR"
  cat > "$CONF" <<EOF
# Last answers to iphone-app-pipeline setup.sh (no secrets)
NAME='$(printf '%s' "$NAME" | sed "s/'/'\\\\''/g")'
PREFIX='$PREFIX'
TEAM_ID='$TEAM_ID'
GH_OWNER='$GH_OWNER'
ASC_KEY_ID='$ASC_KEY_ID'
ASC_ISSUER_ID='$ASC_ISSUER_ID'
TESTER_EMAIL='$TESTER_EMAIL'
EOF
  ok "Saved your answers as defaults for next time (${CONF/#$HOME/~})"
fi

# =====================================================================
step "Writing files"
# API key and env (private, never in a repo)
if [ "$DRY" -eq 1 ]; then
  printf "  ${D}[dry-run] would create ~/.appstoreconnect (700), copy the key there (600) and write env${N}\n"
else
  mkdir -p "$ASC" && chmod 700 "$ASC"
  if [ "$P8" != "$KEY_DEST" ]; then
    cp "$P8" "$KEY_DEST" && ok "Copied key to ${KEY_DEST/#$HOME/~}"
    todo "Delete the downloaded copy of the key: ${P8/#$HOME/~} (a private copy now lives in ~/.appstoreconnect)"
  fi
  chmod 600 "$KEY_DEST"
  TMP_ENV="$(mktemp)"
  printf 'ASC_KEY_ID=%s\nASC_ISSUER_ID=%s\nASC_KEY_PATH=%s\nTEAM_ID=%s\nTESTER_EMAIL=%s\n' "$ASC_KEY_ID" "$ASC_ISSUER_ID" "$KEY_DEST" "$TEAM_ID" "$TESTER_EMAIL" > "$TMP_ENV"
  install_file "$TMP_ENV" "$ASC/env" 600
  rm -f "$TMP_ENV"
fi

# Rules, templates and tools
[ "$DRY" -eq 0 ] && mkdir -p "$APPS/.claude" "$T/fastlane" "$T/tools"
install_rendered "$REPO_DIR/templates/CLAUDE.md"          "$APPS/CLAUDE.md"
install_file     "$REPO_DIR/templates/settings.json"      "$APPS/.claude/settings.json"
install_rendered "$REPO_DIR/templates/app-CLAUDE.md"      "$T/app-CLAUDE-template.md"
install_rendered "$REPO_DIR/templates/fastlane/Appfile"   "$T/fastlane/Appfile"
install_file     "$REPO_DIR/templates/fastlane/Fastfile"  "$T/fastlane/Fastfile"
install_file     "$REPO_DIR/templates/fastlane/.env"      "$T/fastlane/.env"
for t in check-setup.sh gen-image.py start-claude-rc.sh verify-asc-key.rb; do
  install_file "$REPO_DIR/tools/$t" "$T/tools/$t" 755
done

# grill-me skill (Matt Pocock, MIT)
if [ -f "$HOME/.claude/skills/grill-me/SKILL.md" ]; then
  ok "grill-me skill already installed"
else
  info "Installing the grill-me skill from github.com/mattpocock/skills"
  if [ "$DRY" -eq 1 ]; then
    printf "  ${D}[dry-run] would copy grill-me into ~/.claude/skills${N}\n"
  else
    TMP_SK="$(mktemp -d)"
    if git clone -q --depth 1 https://github.com/mattpocock/skills "$TMP_SK/skills" 2>/dev/null; then
      SRC="$(find "$TMP_SK/skills" -type d -name grill-me -not -path '*/.git/*' | head -1)"
      if [ -n "$SRC" ] && [ -f "$SRC/SKILL.md" ]; then
        mkdir -p "$HOME/.claude/skills" && cp -R "$SRC" "$HOME/.claude/skills/" && ok "grill-me skill installed"
      else
        warn "Couldn't find grill-me in that repo; it may have moved. Claude will grill you without it."
      fi
    else
      warn "Couldn't download the skills repo. Claude will grill you without the skill."
    fi
    rm -rf "$TMP_SK"
  fi
fi

# Live API key test
RUBY=""
for r in /opt/homebrew/opt/ruby/bin/ruby /usr/local/opt/ruby/bin/ruby /usr/bin/ruby; do [ -x "$r" ] && { RUBY="$r"; break; }; done
if [ "$DRY" -eq 0 ] && [ -n "$RUBY" ]; then
  if MSG="$("$RUBY" "$T/tools/verify-asc-key.rb" "$ASC_KEY_ID" "$ASC_ISSUER_ID" "$KEY_DEST" 2>&1)"; then
    ok "$MSG"
  else
    warn "$MSG"
    todo "Fix the App Store Connect API key (see the warning above), then run ./setup.sh again"
  fi
fi

# =====================================================================
step "Keeping the Mac reachable"
install_rendered "$REPO_DIR/templates/launchagent.plist" "$PLIST" 644
if [ "$DRY" -eq 1 ]; then
  printf "  ${D}[dry-run] would load the login agent %s${N}\n" "$LABEL"
else
  xattr -c "$PLIST" "$T/tools/start-claude-rc.sh" 2>/dev/null
  launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
  if launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || launchctl print "gui/$(id -u)/$LABEL" >/dev/null 2>&1; then
    ok "Login agent loaded: keeps 'claude remote-control' running in tmux"
  else
    warn "Couldn't load the login agent. Try: launchctl bootstrap gui/\$(id -u) $PLIST"
  fi
  sleep 3
  if tmux has-session -t apps 2>/dev/null; then
    ok "tmux session 'apps' is running"
  else
    warn "tmux session 'apps' didn't start yet; see ~/Library/Logs/claude-rc.log"
  fi
fi

SLEEP_NOW="$(pmset -g 2>/dev/null | awk '$1=="sleep"{print $2}')"
AR_NOW="$(pmset -g 2>/dev/null | awk '$1=="autorestart"{print $2}')"
WOMP_NOW="$(pmset -g 2>/dev/null | awk '$1=="womp"{print $2}')"
if [ "$SLEEP_NOW" = "0" ] && [ "$AR_NOW" = "1" ] && [ "$WOMP_NOW" = "1" ]; then
  ok "Never sleeps, wakes for network, restarts after power failure"
else
  info "Remote Control only works while the Mac is awake."
  if yesno "Turn off system sleep, turn on wake-for-network and restart-after-power-failure? (needs your password)" y; then
    run sudo pmset -a sleep 0 womp 1 autorestart 1 && [ "$DRY" -eq 0 ] && ok "Power settings updated (the display can still sleep)"
  else
    todo "System Settings > Energy: prevent sleep, wake for network access, start up after power failure"
  fi
fi

info "Screen Sharing and Tailscale let you rescue the Mac from the road if the session hangs."
if [ "$DRY" -eq 0 ] && yesno "Open the Sharing settings to turn on Screen Sharing?" y; then
  open "x-apple.systempreferences:com.apple.Sharing-Settings.extension" 2>/dev/null || open "/System/Library/PreferencePanes/SharingPref.prefPane"
fi
todo "Turn on Screen Sharing (System Settings > General > Sharing), if you haven't"
if [ -d "/Applications/Tailscale.app" ]; then
  ok "Tailscale installed"
else
  if [ "$DRY" -eq 0 ] && yesno "Open the Tailscale download page? (optional)" n; then open "https://tailscale.com/download/mac"; fi
  todo "Optional: install Tailscale on the Mac and iPhone for rescue access"
fi

# =====================================================================
step "Draw Things (optional, for icons and images)"
if [ -d "/Applications/Draw Things.app" ]; then
  ok "Draw Things installed"
  if curl -s -m 3 -o /dev/null http://127.0.0.1:7860; then
    ok "Draw Things API answering"
  else
    todo "In Draw Things: download and load a model (FLUX.1 schnell is fast), then Settings > turn on API Server (port 7860)"
  fi
else
  info "Without Draw Things, Claude gives each app a plain placeholder icon."
  if [ "$DRY" -eq 0 ] && yesno "Open the Draw Things download page?" n; then open "https://drawthings.ai"; fi
  todo "Optional: install Draw Things, load a model, and turn on Settings > API Server"
fi

# =====================================================================
step "Checking everything"
if [ "$DRY" -eq 1 ]; then
  printf "  ${D}[dry-run] would run ~/Apps/_templates/tools/check-setup.sh${N}\n"
else
  bash "$T/tools/check-setup.sh"
fi

printf "\n${B}Still to do by hand${N}\n"
todo "Install TestFlight and the Claude app on your iPhone, signed in with the same accounts"
todo "Connect your phone: run  tmux attach -t apps , answer any first-run questions, press the spacebar and scan the QR code. Ctrl-B then D leaves it running."
i=1
for m in "${MANUAL[@]}"; do printf "  %d. %s\n" "$i" "$m"; i=$((i+1)); done
printf "\nThen, from the Claude app on your phone: Code > the 'iPhone Apps' session > \"New app: HelloPipeline — one screen with today's date and a tap counter.\"\n\n"
