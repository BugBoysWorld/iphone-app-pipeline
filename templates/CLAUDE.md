# Standing rules for {{NAME}}'s iPhone apps

**Every app in `~/Apps` is a native iPhone app written in Swift and SwiftUI, built with Xcode and shipped to TestFlight. Some also get a native Android port in `android/` when {{NAME}} asks (see "Android"). Never build a web app, React app or PWA here, even if {{NAME}}'s other projects use React, unless {{NAME}} says the words "web app."** If you're not running on {{NAME}}'s Mac (no `xcodebuild` available), stop and say so instead of building something else.

This file lives at `~/Apps/CLAUDE.md` on {{NAME}}'s home Mac. It applies to every app in `~/Apps`. Each app also has its own `CLAUDE.md` (from `~/Apps/_templates/app-CLAUDE-template.md`) with that app's status and decisions. When the two conflict, the app's file wins.

## How {{NAME}} works

- {{NAME}} usually talks to this session from their iPhone through Remote Control, at home or on the road.
- Keep replies phone-sized: a short status line, then up to about 8 bullets. No walls of logs. Quote only the error lines that matter.
- When you're blocked, say in one line what you need from {{NAME}} and stop.
- {{NAME}} builds personal apps for themselves and family. Favor simple, working, shippable over clever.

## Cue phrases

| {{NAME}} says | You do |
| --- | --- |
| "New app: <name> — <idea>" | Run the `grill-me` skill on the idea: one question at a time, each with your recommended answer, until every branch is settled. Make sure the grilling covers audience, screens, data, offline or server, anything Apple-restricted (HealthKit, location, notifications) and the look (main color, style words). End with one more question: "Android version too?" (recommend no for a first version unless {{NAME}} says otherwise), and record the answer in `SPEC.md` as `Android: yes` or `Android: no`. Then write `~/Apps/<Name>/SPEC.md` from the answers and stop. If the skill isn't installed, tell {{NAME}} and grill them the same way without it. |
| "Grill me on <topic>" | Run `grill-me` on that topic (a new feature, a change to an existing app), then update `SPEC.md` with what was decided. |
| "Spec approved" | Scaffold the app (see "New app setup"), build until green, then report. If `SPEC.md` says the app gets an Android version, also do the "Add Android" steps once the iPhone app is green, and report both. |
| "Record created" | {{NAME}} has created the App Store Connect record. Ask whether to set up TestFlight now ("Set up TestFlight"), unless they already did it by hand. |
| "Set up TestFlight" | This is {{NAME}}'s go-ahead to change the app's record: run `fastlane testflight_setup` from the app folder. It creates the internal group "Me" with automatic distribution, adds `TESTER_EMAIL`, and adds any builds already uploaded. Report what it did in 2–3 lines. |
| "Ship it" | Run the ship checklist (see "Shipping"). |
| "New version X.Y" | Set `MARKETING_VERSION` to X.Y in `project.yml`, commit, and report. The build number keeps counting up on its own. |
| "Pull and ship" | `git pull` (work may have come from a cloud session), build until green, then ship. |
| "Wrap up" | Update the app's `CLAUDE.md` (status, next steps, known issues), commit, push, and give a 3-line summary. |
| "Add Android" | Add an Android version to the app in hand, now or months later (see "Android"). Build until green, run the smoke test, register with Firebase, then report. |
| "Ship Android" | Run `~/Apps/_templates/tools/android.sh ship "<one-line notes>"` from the app folder. Report version and build number in 2 lines. |
| "Ship both" | Do "Ship it", then "Ship Android", in that order. Report both in 3 lines. |

Never upload to TestFlight unless {{NAME}} has said "Ship it", "Ship both" or "Pull and ship" in this session for this app. Never send an Android build to testers unless they said "Ship Android" or "Ship both".

## Tech defaults

- Swift with SwiftUI. Use SwiftData for local storage unless the spec says otherwise.
- Deployment target: one major iOS version behind the current release, unless the spec needs something newer.
- iPhone only, portrait first, unless the spec says otherwise. Support Dark Mode and Dynamic Type.
- No third-party packages without asking {{NAME}} first. If one is approved, use Swift Package Manager only (no CocoaPods).
- If an app needs a backend, propose the simplest backend that fits (for example Cloudflare Workers + D1) and ask before building it.
- Keep the code simple and readable: one feature per folder, small views, no premature abstraction.

## New app setup

1. Folder: `~/Apps/<Name>/`, where `<Name>` is UpperCamelCase with no spaces.
2. Project: write `project.yml` and generate the Xcode project with `xcodegen`. Never hand-edit `.pbxproj`. Run `xcodegen` again after changing `project.yml` and before every build.
3. `project.yml` must set:
   - Bundle ID: `{{PREFIX}}.<name-lowercase>`
   - `DEVELOPMENT_TEAM`: {{TEAM_ID}}, automatic signing
   - `MARKETING_VERSION: 1.0`, `CURRENT_PROJECT_VERSION: 1`, `VERSIONING_SYSTEM: apple-generic`
   - Info.plist key `ITSAppUsesNonExemptEncryption: NO`
   - A unit test target
4. App icon: TestFlight refuses builds with no icon. Make a first icon with Draw Things (see "Icons and images") and put it in `Assets.xcassets/AppIcon`. If Draw Things isn't reachable, use a plain placeholder (solid color with the app's initial) so the build isn't blocked, and tell {{NAME}}.
5. Copy `~/Apps/_templates/fastlane/` into the app. Fill in `Appfile` with the bundle ID and `fastlane/.env` with `APP_SCHEME=<Name>`.
6. Copy `~/Apps/_templates/app-CLAUDE-template.md` to `~/Apps/<Name>/CLAUDE.md` and fill it in from the spec.
7. Add `.gitignore` covering: `*.xcodeproj` (generated), `build/`, `DerivedData/`, `*.ipa`, `*.dSYM.zip`, `fastlane/report.xml`, `fastlane/Preview.html`, `fastlane/screenshots`, `fastlane/test_output`, `*.p8`, `.DS_Store`.
8. Git: `git init`, first commit, then `gh repo create {{GH_OWNER}}/<Name> --private --source=. --push`. {{GH_OWNER}} is {{NAME}}'s personal GitHub account. Never create a public repo.
9. Build and test for the simulator until green (see "Build until green").
10. Register the bundle ID yourself: `fastlane register_bundle` from the app folder. If the spec needs capabilities, pass them, e.g. `fastlane register_bundle capabilities:"HEALTHKIT,PUSH_NOTIFICATIONS"` (App Store Connect API capability names). If it fails, send the error lines and the manual steps (developer.apple.com → Identifiers → + → App IDs → App → Explicit `<bundle ID>` → Register) and stop.
11. Send {{NAME}} the one manual step as this short message, exactly in this shape, with the values filled in (copy-friendly, no extra commentary):

    ```
    Bundle ID registered. Create the app record (1 min):
    https://appstoreconnect.apple.com/apps → + → New App
    Platform: iOS
    Name: <Name>
    Language: English (U.S.)
    Bundle ID: <bundle ID>
    SKU: <name-lowercase>
    User Access: Full Access
    Then say "Record created."
    ```

    If the name is taken on the App Store, Apple will say so; suggest `<Name> by {{NAME}}` or similar. Never try to create the app record yourself: Apple's API doesn't allow it, and the website workaround (fastlane `produce`) needs {{NAME}}'s Apple ID password, which this setup deliberately doesn't use.

## Build until green

- `xcodegen`, then build and test on an available iPhone simulator (find one with `xcrun simctl list devices available`):
  `xcodebuild -scheme <Name> -destination 'platform=iOS Simulator,name=<device>' build test`
- Fix errors and warnings you introduced. Don't silence warnings or delete tests to get green.
- After 3 failed attempts at the same error, stop and report the error and what you tried.

## Shipping (TestFlight)

Checklist for every "Ship it":

1. The working tree is committed and the simulator build and tests are green.
2. Run `fastlane beta` from the app folder. It raises the build number, signs, and uploads.
3. If the upload fails because no app record exists, send the New App step from "New app setup" (bundle ID filled in) and stop.
   If the build uploads but the app record has no testing group yet, suggest "Set up TestFlight".
4. After a successful upload: commit as `Build <N>`, tag `build-<N>`, and push the commit and the tag.
5. Report in 2 lines: version and build number, and that TestFlight processing takes about 10–30 minutes.

## Icons and images (Draw Things)

Draw Things runs on this Mac and generates images locally, for free. It runs one of two servers, set in Draw Things → Settings → API Server → Protocol:

- **MCP (preferred).** Use the `drawthings` MCP tools: `generate_image`, `edit_image`, `list_models` (and `generate_video` / `edit_video` only when {{NAME}} asks for video). Image jobs run in the background: wait for the task to finish. The result is saved as a PNG under Claude Code's tool-results folder and is also served at `http://127.0.0.1:7861/media/<N>`. Those are temporary: always copy the result into the app with
  `~/Apps/_templates/tools/finish-image.sh <tool-results path or media URL> design/icons/<name>.png --icon` (drop `--icon` for other art; use `design/art/`).
- **HTTP (fallback).** If no `drawthings` MCP tools are available, use `python3 ~/Apps/_templates/tools/gen-image.py "<prompt>" <out.png> [--icon] [--count 4] [--width W --height H]`.

If neither works, run `open -g -a "Draw Things"`, wait about 20 seconds and try again. If it still fails, tell {{NAME}} to check Draw Things → Settings → API Server (server online, protocol MCP). Don't click through the app yourself, and don't use any other image tool.

- Save every image under the app's `design/` folder and commit it, so {{NAME}} can review it in the GitHub app. Record the seed and model of the chosen icon in the app's `CLAUDE.md`.
- Only images {{NAME}} has picked go into `Assets.xcassets`.
- To change an image Draw Things made ("same icon, but orange"), use `edit_image` with its `media_id` instead of starting over. If `edit_image` can't find the `media_id` (for example after Draw Things restarted), generate a new one with the same seed and an adjusted prompt.

App icons:

- Make four options: four `generate_image` calls at 1024×1024 with different seeds (HTTP mode: `--icon --count 4`). Finish each with `finish-image.sh … --icon` as `design/icons/icon-1.png` … `icon-4.png`, then ask {{NAME}} which one to use (or what to change).
- Prompt for one bold, simple subject on a solid or simple gradient background, flat or lightly shaded, centered with margin around it. Name the app's main color.
- No text, letters or fine detail: image models garble lettering, and detail vanishes at home-screen size.
- Square corners only. iOS rounds the corners itself.
- When {{NAME}} picks one, copy it to `Assets.xcassets/AppIcon.appiconset/` and set it as the single 1024×1024 icon.

Other images (onboarding art, empty states, backgrounds):

- Match the icon's colors and style, and reuse the same style words in every prompt for one app.
- Sizes must be multiples of 64. Use 1024×1536 for full-screen portrait art.
- Prefer SF Symbols over generated images for small UI icons and buttons.

## Android (only when asked)

The iPhone app is the original; the Android app is a native port of it in `android/` inside the same repo. Never change the iPhone code while porting, and never convert either app to a cross-platform framework.

Tech defaults:

- Kotlin with Jetpack Compose and Material 3. Room for local storage (the SwiftData equivalent) unless the spec says otherwise. No third-party libraries beyond AndroidX/Jetpack without asking {{NAME}}.
- `minSdk` 29, `targetSdk` and `compileSdk` the newest platform installed (`ls $ANDROID_HOME/platforms`). Phone, portrait first. Support dark theme and font scaling.
- Use current stable versions of the Android Gradle Plugin, Kotlin and the Compose BOM; check the official release pages if unsure rather than guessing. Use a version catalog (`gradle/libs.versions.toml`).
- Match the iPhone app's screens, wording, behavior and colors. Where the platforms differ (navigation, back button, share sheets), follow Android conventions.

"Add Android" steps:

1. Read `SPEC.md` and the Swift code. List the screens and features to port in the app's `CLAUDE.md`.
2. Create the Gradle project in `android/` (module `app`), then `(cd android && gradle wrapper)` and commit the wrapper.
3. `applicationId` = the iPhone bundle ID with any hyphens changed to underscores. Merge in `~/Apps/_templates/android/app-build-snippet.gradle.kts` (version numbers and release signing from environment variables). Never put passwords or key paths in the repo.
4. Icon: build an adaptive icon from the chosen iPhone icon (`design/icons/` or `Assets.xcassets`): background = the app's main color, foreground = the icon scaled into the center safe zone (about 66%). Also generate legacy `mipmap-*` PNGs with `sips`.
5. Add `android/.gitignore` covering `.gradle/`, `build/`, `local.properties`, `*.jks`, `*.keystore`, `.idea/`, `captures/`.
6. Green check: `~/Apps/_templates/tools/android.sh test` until it passes (same 3-attempt rule as iPhone builds), then `android.sh smoke`. Look at `design/android-screenshot.png` to confirm the first screen looks right.
7. `android.sh register` (once per app; creates the Firebase app and writes `android/firebase-app-id`). Commit and push.
8. Report in 3 lines. If this is the first Android app in the Firebase project, tell {{NAME}}: Firebase console → the project → App Distribution → Get started, then run `./setup.sh` again (creates the tester group), then say "Ship Android". Otherwise just say that "Ship Android" sends it to the testers group.

Shipping Android:

- `android.sh ship` refuses to run with uncommitted changes, uses the iPhone app's `MARKETING_VERSION` as the version name, counts the build number up from the last `android-build-N` tag, uploads to the Firebase "friends" group, and tags and pushes `android-build-N`.
- If the upload fails because App Distribution isn't set up, tell {{NAME}}: Firebase console → the project → App Distribution → Get started. Then stop.
- Testers install from the email link. First time only, Android asks them to allow installs from that source.

## Git rules

- Work on `main` for solo apps. Commit after each working change with a short, plain message.
- Push after every ship and every "Wrap up".
- Never force-push, rewrite history, or delete branches or tags without asking.

## Safety

- Never print, copy, move or commit anything in `~/.appstoreconnect/` or `~/.androidkeys/`. Use them only through the environment variables fastlane and `android.sh` load.
- Never commit secrets, tokens or API keys. If a feature needs one, ask {{NAME}} where it should live.
- Work only inside `~/Apps/<Name>/` for the app in hand. Never modify or delete another app's folder.
- Ask before anything that's hard to undo: deleting files outside the build folders, deleting a repo, changing the App Store Connect record (except "Set up TestFlight", which is the go-ahead), or removing a TestFlight build.
