#!/bin/zsh -l
# Android helper for the app pipeline. Run from the app's folder (~/Apps/<Name>), which has android/ inside.
#
#   android.sh register         register the app with Firebase App Distribution (once per app)
#   android.sh test             debug build + unit tests (the "green" check)
#   android.sh smoke            install on the emulator, launch, screenshot to design/android-screenshot.png
#   android.sh ship ["notes"]   signed release build, upload to the testers group, tag android-build-N
#
# Settings come from ~/.androidkeys/env (written by setup.sh). Never print that file.

set -u
ENVF="$HOME/.androidkeys/env"
[ -f "$ENVF" ] || { echo "No $ENVF. Run setup.sh and answer yes to Android."; exit 1; }
set -a; . "$ENVF"; set +a

APP_DIR="$(pwd)"
AND="$APP_DIR/android"
[ -d "$AND" ] || { echo "No android/ folder in $APP_DIR. Run this from the app's folder."; exit 1; }
[ -x "$AND/gradlew" ] || { echo "android/gradlew missing. Create it with: (cd android && gradle wrapper)"; exit 1; }

say()  { print -r -- "$*"; }
fail() { print -r -- "✘ $*"; exit 1; }

package_name() {
  grep -E '^[[:space:]]*applicationId[[:space:]]*=' "$AND/app/build.gradle.kts" 2>/dev/null | head -1 | sed -E 's/.*"([^"]+)".*/\1/'
}

app_name() { basename "$APP_DIR"; }

firebase_app_id() {
  [ -f "$AND/firebase-app-id" ] && { cat "$AND/firebase-app-id"; return; }
  local pkg; pkg="$(package_name)"
  firebase apps:list ANDROID --project "$FIREBASE_PROJECT" --json 2>/dev/null | python3 -c '
import json, sys
pkg = sys.argv[1]
try:
    data = json.load(sys.stdin).get("result", [])
except Exception:
    data = []
for a in data:
    if a.get("packageName") == pkg:
        print(a.get("appId")); break
' "$pkg"
}

ios_version() {
  # Keep Android's version name in step with the iPhone app's MARKETING_VERSION.
  grep -E '^[[:space:]]*MARKETING_VERSION:' "$APP_DIR/project.yml" 2>/dev/null | head -1 | sed -E 's/.*:[[:space:]]*"?([^"]+)"?[[:space:]]*$/\1/'
}

next_build_number() {
  local last
  last="$(git -C "$APP_DIR" tag -l 'android-build-*' | sed 's/android-build-//' | sort -n | tail -1)"
  echo $(( ${last:-0} + 1 ))
}

cmd="${1:-}"; shift 2>/dev/null
case "$cmd" in

register)
  pkg="$(package_name)"; [ -n "$pkg" ] || fail "No applicationId in android/app/build.gradle.kts"
  id="$(firebase_app_id)"
  if [ -z "$id" ]; then
    say "Registering $pkg with Firebase project $FIREBASE_PROJECT..."
    firebase apps:create ANDROID "$(app_name)" --package-name "$pkg" --project "$FIREBASE_PROJECT" >/dev/null || fail "firebase apps:create failed"
    id="$(firebase_app_id)"
    [ -n "$id" ] || fail "Created the app but couldn't read its app ID back"
  fi
  print -r -- "$id" > "$AND/firebase-app-id"
  say "✔ Firebase app for $pkg: $id (saved in android/firebase-app-id; commit it)"
  ;;

test)
  (cd "$AND" && ./gradlew --quiet assembleDebug testDebugUnitTest) || fail "Debug build or unit tests failed"
  say "✔ Debug build and unit tests passed"
  ;;

smoke)
  pkg="$(package_name)"; [ -n "$pkg" ] || fail "No applicationId in android/app/build.gradle.kts"
  (cd "$AND" && ./gradlew --quiet assembleDebug) || fail "Debug build failed"
  apk="$(ls "$AND"/app/build/outputs/apk/debug/*.apk 2>/dev/null | head -1)"
  [ -n "$apk" ] || fail "No debug APK found"
  started=0
  if ! adb devices | grep -qE '^emulator-[0-9]+\s+device'; then
    say "Starting the emulator (headless)..."
    emulator -avd "${ANDROID_AVD:-pipeline_phone}" -no-window -no-audio -no-boot-anim -no-snapshot-save >/tmp/emulator.log 2>&1 &
    started=1
    adb wait-for-device
    for i in {1..90}; do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 2; done
  fi
  adb install -r "$apk" >/dev/null || fail "adb install failed"
  adb logcat -c
  activity="$(adb shell cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$pkg" 2>/dev/null | tr -d '\r' | tail -1)"
  case "$activity" in */*) ;; *) fail "Couldn't find the launcher activity for $pkg" ;; esac
  adb shell am start -W -n "$activity" >/dev/null 2>&1
  sleep 6
  mkdir -p "$APP_DIR/design"
  adb exec-out screencap -p > "$APP_DIR/design/android-screenshot.png"
  if adb shell pidof "$pkg" >/dev/null 2>&1; then
    say "✔ App launched on the emulator; screenshot: design/android-screenshot.png"
    ok=1
  else
    say "✘ App isn't running after launch. Crash log:"
    adb logcat -d -s AndroidRuntime:E | tail -30
    ok=0
  fi
  [ "$started" = "1" ] && adb emu kill >/dev/null 2>&1
  [ "$ok" = "1" ] || exit 1
  ;;

ship)
  notes="${1:-}"
  id="$(firebase_app_id)"; [ -n "$id" ] || fail "Not registered with Firebase yet. Run: android.sh register"
  [ -z "$(git -C "$APP_DIR" status --porcelain)" ] || fail "Uncommitted changes. Commit first, then ship."
  n="$(next_build_number)"
  vname="$(ios_version)"; vname="${vname:-1.0}"
  say "Building Android $vname ($n)..."
  (cd "$AND" && ./gradlew --quiet assembleRelease -PversionCode="$n" -PversionName="$vname") || fail "Release build failed"
  apk="$(ls "$AND"/app/build/outputs/apk/release/*.apk 2>/dev/null | grep -v unsigned | head -1)"
  [ -n "$apk" ] || fail "No signed release APK. Check the signingConfigs block in android/app/build.gradle.kts"
  [ -z "$notes" ] && notes="$(git -C "$APP_DIR" log -1 --pretty=%s)"
  firebase appdistribution:distribute "$apk" --app "$id" --project "$FIREBASE_PROJECT" \
    --groups "${FIREBASE_GROUP:-friends}" --release-notes "Version $vname ($n): $notes" \
    || fail "Upload to Firebase failed. If it says App Distribution isn't set up, open console.firebase.google.com > App Distribution > Get started, then ship again."
  git -C "$APP_DIR" tag "android-build-$n" && git -C "$APP_DIR" push -q origin "android-build-$n"
  say "✔ Android $vname ($n) sent to the '${FIREBASE_GROUP:-friends}' testers; tagged android-build-$n"
  ;;

*)
  sed -n '2,8p' "$0"; exit 2 ;;
esac
