# iPhone App Pipeline

Build iPhone apps (and, when you want them, matching Android versions) by talking to Claude from your phone, wherever you are. Claude Code runs on a Mac at home, builds and signs each app with Xcode, uploads it to TestFlight, and keeps the code in a private GitHub repo. You install each new build from TestFlight and tell Claude what to change.

```mermaid
flowchart LR
    phone["Claude app on iPhone<br/><i>start and steer the session</i>"]
    mac["Mac at home<br/><b>Claude Code, Xcode, fastlane</b>"]
    gh["GitHub<br/><i>one private repo per app</i>"]
    asc["App Store Connect<br/><i>processes the build</i>"]
    tf["TestFlight on iPhone<br/><i>install and try</i>"]

    phone <-->|Remote Control| mac
    mac -->|git push| gh
    mac -->|"ship it" → fastlane| asc
    asc -->|build ready| tf
    tf -->|feedback| phone
```

One script, `setup.sh`, sets up a fresh Mac. After that, each new app takes a conversation, one minute in App Store Connect, and the words "Ship it."

---

## What you need

### Accounts

- [ ] **Apple Developer Program** membership, $99/year: [developer.apple.com/programs](https://developer.apple.com/programs/). Approval can take up to 48 hours.
- [ ] **App Store Connect API key** with the **Admin** role (setup below). App Manager is **not** enough: Xcode's cloud signing needs Admin, and a key's role can't be changed later.
- [ ] **GitHub** account.
- [ ] **Claude** plan that includes Claude Code.

### Hardware

- [ ] **A Mac that stays on at home.** Apple Silicon is recommended; a Mac mini is ideal.
- [ ] **An iPhone** for testing.

### Apps

| Where | App | Needed? |
|---|---|---|
| Mac | Xcode (Mac App Store) | Required. `setup.sh` opens the App Store page if it's missing |
| Mac | Draw Things | Optional. Generates app icons and artwork locally, for free |
| Mac and iPhone | Tailscale | Optional. Lets you reach the Mac from the road if the session hangs |
| iPhone | Claude | Required. This is where you talk to Claude |
| iPhone | TestFlight | Required. Installs the builds |

`setup.sh` installs everything else: Homebrew, gh, fastlane, xcodegen, tmux, Claude Code, and the grill-me skill.

---

## Before you run setup: create the API key

1. Go to [App Store Connect](https://appstoreconnect.apple.com) → **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys**.
2. Click **+**, name the key (for example "Mac builds"), choose the **Admin** role, and click **Generate**.
3. **Download the `.p8` file now.** Apple only lets you download it once. Leave it in Downloads, where `setup.sh` will find it.
4. Note the **Key ID** (in the key's row) and the **Issuer ID** (above the table).
5. Note your **Team ID**: [developer.apple.com](https://developer.apple.com/account) → **Membership details**.

---

## Quick start on a fresh Mac

**1. Install Homebrew.** This also installs Apple's command-line tools, including `git`. Paste this into Terminal and follow its instructions, including the "Next steps" lines it prints at the end:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

**2. Install the GitHub CLI and sign in.** The repo is private, so you need this to download it:

```bash
brew install gh
gh auth login
```

**3. Download this repo and run setup:**

```bash
gh repo clone BugBoysWorld/iphone-app-pipeline ~/iphone-app-pipeline
cd ~/iphone-app-pipeline
./setup.sh
```

Add `--dry-run` to see what it would do without changing anything.

**4. Do the few things the script can't.** It prints a numbered list at the end. Usually:

- In Draw Things: load a model and turn on **Settings → API Server**.
- Turn on Screen Sharing.
- Connect your phone:
  1. Run `tmux attach -t apps`.
  2. Answer any first-run questions.
  3. Press the **spacebar** to show the QR code and scan it with your iPhone.
  4. Press **Ctrl-B, then D**, to leave the session running. Don't use Ctrl-C: it stops Claude. (The start script restarts it after 5 seconds, but your phone may need to reconnect.)

**5. Prove it works with a throwaway app** (see below).

### What `setup.sh` does

| Step | What happens |
|---|---|
| 1. Check | Confirms macOS and that the repo files are present |
| 2. Tools | Command Line Tools, Homebrew, gh, fastlane, xcodegen, tmux. Adds Homebrew and `~/.local/bin` to `~/.zprofile` |
| 3. Xcode | Opens the App Store if Xcode is missing; accepts the license; downloads the iOS simulator |
| 4. Claude Code | Installs it if missing, and waits while you sign in |
| 5. GitHub | Signs in if needed; sets your git name and email |
| 6. Your details | Asks for your name, Team ID, bundle prefix, GitHub account, TestFlight email, Key ID and Issuer ID. Finds the `.p8` file and checks that its name matches the Key ID. Remembers your answers (nothing secret) for next time |
| 7. Files | Writes `~/.appstoreconnect/` (private), `~/Apps/CLAUDE.md` with your values filled in, templates, tools and the grill-me skill. **Tests the API key live** |
| 8. Always on | Installs a login agent that keeps `claude remote-control` running in tmux and restarts it within 5 minutes if it stops. Offers to turn off sleep |
| 9. Draw Things | Checks for it; registers its MCP server with Claude Code (or notes HTTP mode) |
| 10. Android (optional) | Java, Android SDK, emulator, Firebase sign-in and project, tester group, signing key |
| 11. Verify | Runs `check-setup.sh` and lists what's left to do by hand |

It's safe to run again. Files that haven't changed are skipped. If you've edited a file, it shows the difference and asks before replacing it, and it keeps a `.bak` copy of yours if you say yes.

---

## Prove it works: a throwaway first app

From the Claude app on your iPhone: **Code** → the **iPhone Apps** session → send:

> New app: HelloPipeline — one screen with today's date and a button that counts taps.

Answer the grill-me questions (reply "yes" to accept the recommended answers), then say **"Spec approved."** Create the app record when Claude asks (see below), then say **"Set up TestFlight"** and **"Ship it."** When the build shows up in TestFlight on your phone, every part of the pipeline works.

---

## Each new app: one step in App Store Connect

Apple doesn't let any tool create an app record, so that one step is yours. Claude does the rest:

| Step | Who | How |
|---|---|---|
| 1. Register the bundle ID | **Claude**, automatically after the first green build | `fastlane register_bundle`, adding any capabilities the spec needs (HealthKit, push notifications) |
| 2. Create the app record | **You**, about a minute; works in Safari on your phone | See below |
| 3. TestFlight group "Me" with you in it | **Claude**, when you say **"Set up TestFlight"** | `fastlane testflight_setup`. Claude asks first, because this changes the app's record |

**Creating the app record:** Claude sends you a message like this, with every value filled in:

```
Bundle ID registered. Create the app record (1 min):
https://appstoreconnect.apple.com/apps → + → New App
Platform: iOS
Name: HelloPipeline
Language: English (U.S.)
Bundle ID: com.yourname.hellopipeline
SKU: hellopipeline
User Access: Full Access
Then say "Record created."
```

Tap the link, choose **+ → New App**, fill in the fields from the message (the bundle ID is already in the list), click **Create**, then tell Claude **"Record created."**

**Why this one step stays manual:** Apple's API doesn't allow creating app records. The only workaround (fastlane `produce`) signs in with your Apple ID password, needs a fresh two-factor login every few weeks, and relies on Apple's private website calls. This setup deliberately doesn't use it, so no Apple ID password is stored on the Mac.

Then:

1. Say **"Set up TestFlight."** Claude creates an internal group called "Me" with automatic distribution, adds your Apple ID (the email you gave `setup.sh`), and adds any builds already uploaded.
2. Say **"Ship it."** The build reaches TestFlight on your phone in about 10–30 minutes. TestFlight emails you when it's ready.

"Ready to Submit" only matters for external testers and the App Store, so you can ignore it.

<details>
<summary>Doing steps 1 and 3 by hand instead</summary>

1. **Bundle ID:** [developer.apple.com → Identifiers](https://developer.apple.com/account/resources/identifiers/list) → **+** → **App IDs** → **App** → Continue. Enter a description, choose **Explicit**, paste the bundle ID, add any capabilities → Continue → **Register**. This must come before the app record: a bundle ID only appears in the New App list once it's registered.
2. **TestFlight group:** open the app → **TestFlight** → next to **Internal Testing** tap **+** → name it "Me". Add yourself and leave **Enable automatic distribution** on. If a build was uploaded before the group existed, open the group's **Builds** tab, tap **+** and add it.

</details>

---

## Day-to-day: what to say

| You say | Claude does |
|---|---|
| `New app: <Name> — <idea>` | Interviews you with **grill-me**, one question at a time with a recommended answer each, then writes `SPEC.md` and waits |
| `Spec approved` | Creates the project, the private GitHub repo and a first icon, builds and tests until green, registers the bundle ID, then sends you the New App step |
| `Record created` | Notes that the app record exists and offers to set up TestFlight |
| `Set up TestFlight` | Creates the internal group "Me" with automatic distribution and adds you (this is your go-ahead to change the app's record) |
| `Ship it` | Builds, signs, uploads to TestFlight, commits, tags `build-N` and pushes |
| `Grill me on <feature>` | Interviews you about a new feature and updates the spec |
| `New version 1.1` | Raises the version number (the build number counts up on its own) |
| `Wrap up` | Updates the app's `CLAUDE.md` with status and next steps, commits and pushes |
| `Pull and ship` | Pulls changes made elsewhere (such as from a cloud session), builds and ships |
| `Add Android` / `Ship Android` / `Ship both` | See "Android versions" below |

Claude never uploads to TestFlight unless you say "Ship it" or "Pull and ship."

TestFlight processing takes about 10–30 minutes after an upload. TestFlight emails you when the build is ready.

---

## Icons and images (Draw Things)

Claude makes app icons and artwork with [Draw Things](https://drawthings.ai) on the Mac, for free. For each new app it makes four icon options in the app's `design/icons/` folder and pushes them, so you can look at them in the GitHub app and pick one. It can also adjust one ("same icon, but orange") without starting over. Icons come out 1024×1024 with no transparency, square corners (iOS rounds them) and no text (image models garble lettering).

**Set up Draw Things (once):** download and load a model, then **Settings → API Server**: turn it on and set **Protocol** to **MCP** (port 7861). Then run `./setup.sh` again. It registers Draw Things' built-in MCP server with Claude Code, so Claude can use its `generate_image`, `edit_image` and `list_models` tools directly. Setup restarts the Claude session for you so the tools are there right away.

- **HTTP mode still works:** if Draw Things is set to HTTP (port 7860) instead, Claude falls back to `gen-image.py`. Only one protocol runs at a time.
- **Shared Secret:** optional. The server only listens on this Mac (127.0.0.1). Turning on the secret stops other apps on the Mac from using it, but then Claude Code needs the secret too. That isn't wired up yet, so leave it off for now.
- **Closed app:** the session's start script opens Draw Things in the background before Claude starts, so the MCP tools are there when the session begins.
- **Model licenses:** if an app might ever go on the App Store, use a model whose license allows commercial use.

---

## Android versions (optional)

Any app can get a native Android version, when you start it or months later. Claude ports the iPhone app to Kotlin and Jetpack Compose in an `android/` folder of the same repo, then sends builds to your Android testers through **Firebase App Distribution**. The iPhone app and its pipeline don't change.

### What you need

- [ ] A **Google account** for Firebase (free).
- [ ] **Android testers'** Google account emails. They don't need any developer account.
- [ ] About **10 GB** of disk for the Android SDK and emulator.

Run `./setup.sh` and answer **yes** to "Set up Android builds too?" It installs Java 21, Gradle, the Android command-line tools, an emulator and the Firebase CLI. It signs you in to Firebase, creates (or uses) one Firebase project for all your apps, creates a tester group called "friends" with the emails you give it, and makes a signing key in `~/.androidkeys`.

Then, once, after your **first** "Add Android" (App Distribution shows "Add an app to get started" until an Android app is registered):

1. [Firebase console](https://console.firebase.google.com) → your project → **App Distribution** → **Get started**.
2. Run `./setup.sh` again so it can create the "friends" tester group and add your testers.
3. Say **"Ship Android."**

**Back up `~/.androidkeys`** (the `release.jks` file and `env`), for example in a password manager. Every Android build is signed with that key. If it's lost, testers have to uninstall the app before they can install the next build.

### What to say

| You say | Claude does |
|---|---|
| `Add Android` | Ports the app in hand to Android, builds and tests until green, launches it on the emulator and checks a screenshot, then registers it with Firebase |
| `Ship Android` | Builds a signed release with the same version number as the iPhone app, sends it to the "friends" testers, tags `android-build-N` |
| `Ship both` | Ships to TestFlight, then to Android testers |

When you start a new app, grill-me's last question is "Android version too?" Answering no is fine: you can say "Add Android" any time later.

There's no manual step per app: the Firebase command-line tool creates each Android app record itself.

### What your testers do

1. They get an email from Firebase App Distribution for each new build.
2. They open it on their Android phone and tap to download and install. The first time, Android asks them to allow installs from that source.
3. Each later build arrives as a new email with an install link.

### Things to know

- **Google Play isn't involved.** Firebase testing needs no Play account. If an app ever goes on the Play Store, that's a separate step: a $25 Play account, and new personal accounts must run a closed test with at least 12 testers for 14 days before going public.
- **Android developer verification.** Google is starting to require that apps installed outside the Play Store come from verified developers, beginning in a few countries in 2026, with a global rollout planned from 2027. When it reaches the US, you'll verify once in Google's Android Developer Console and register each app. Installing over a cable with `adb` keeps working either way.

---

## Working away from home

You don't need to do anything special: the Claude app on your phone talks to the Mac over the internet. If the Mac session stops answering:

1. Wait 5 minutes. The login agent restarts a session that has stopped.
2. Use Tailscale and Screen Sharing to reach the Mac, then run `tmux attach -t apps` to see what's wrong.
3. Or keep working in a cloud session (claude.ai/code) pointed at the app's repo. It can write code and push, but it can't run Xcode. When the Mac is back, say **"Pull and ship."**

---

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Claude built a **web app** instead of an iPhone app | The session wasn't the Mac session (it was a new cloud session), or it started before `CLAUDE.md` existed | In the Claude app, pick the **iPhone Apps** session. Restart it: `tmux kill-session -t apps; launchctl kickstart -k gui/$(id -u)/local.iphone-app-pipeline.claude-rc` |
| "Cloud signing permission error" / "No profiles found" on Ship it | API key isn't Admin | Make a new key with the **Admin** role and run `./setup.sh` again with its Key ID. Revoke the old key |
| Bundle ID isn't in the New App list | Bundle ID not registered yet | Ask Claude to run `fastlane register_bundle`, or register it by hand (see "Doing steps 1 and 3 by hand") |
| Upload refused: "bundle ID not found" | No app record yet | Create the app record, then Ship it again |
| Build uploaded but not on the phone | Not in a testing group, or the group was created after the build | Say **"Set up TestFlight"**. It adds you, and adds builds that are already uploaded |
| "Set up TestFlight" can't add you | Your email isn't a user on the App Store Connect account, or `TESTER_EMAIL` is missing | Use the Apple ID email you sign in to App Store Connect with; re-run `./setup.sh` to change it |
| Build stuck on "Missing Compliance" | Encryption question unanswered | `CLAUDE.md` sets `ITSAppUsesNonExemptEncryption = NO`; ask Claude to check `project.yml` |
| Duplicate build number | Versioning not set up | `VERSIONING_SYSTEM: apple-generic` must be in `project.yml` |
| Session missing from the Claude **desktop** app | The desktop app only lists sessions it started itself | Use the phone app, [claude.ai/code](https://claude.ai/code) in a browser, or `tmux attach -t apps` |
| `launchctl bootstrap` says "Input/output error" | The agent is already loaded | Check with `launchctl print gui/$(id -u)/local.iphone-app-pipeline.claude-rc`. If it's loaded, you're fine |
| `tmux attach` says "no sessions" | Claude was stopped (Ctrl-C while attached, or it crashed) | `launchctl kickstart -k gui/$(id -u)/local.iphone-app-pipeline.claude-rc`, or wait up to 5 minutes for the login agent. Leave an attached session with Ctrl-B, then D |
| tmux session `apps` won't start | `claude` or `tmux` not on PATH for the login agent | Check `~/Library/Logs/claude-rc.log` and `/tmp/claude-rc.err`; run `./setup.sh` again |
| Phone asks you to approve every command | Command missing from the allow list | Add it to `~/Apps/.claude/settings.json` |
| `android.sh ship` says App Distribution isn't set up | One-time Firebase step not done | Firebase console → your project → App Distribution → **Get started**, then "Ship Android" again |
| Android testers didn't get an email | They're not in the "friends" group | Run `./setup.sh` again and add their emails, or add them in Firebase console → App Distribution → Testers & Groups |
| Testers must uninstall to update | The build was signed with a different key | Restore `~/.androidkeys` from your backup. Keep that folder backed up |
| `JAVA_HOME` or `ANDROID_HOME` not set | Terminal opened before setup added them | Open a new Terminal window, or restart the session: `tmux kill-session -t apps; launchctl kickstart -k gui/$(id -u)/local.iphone-app-pipeline.claude-rc` |
| Draw Things "can't reach", or no `drawthings` tools | App closed, API Server off, or the session started before Draw Things | Open Draw Things → Settings → **API Server** on, Protocol **MCP**. Then restart the session: `tmux kill-session -t apps; launchctl kickstart -k gui/$(id -u)/local.iphone-app-pipeline.claude-rc` |
| `claude plugin install …` says "not found" | Not needed | `setup.sh` copies grill-me straight from [mattpocock/skills](https://github.com/mattpocock/skills) |

**Restart the Claude session right away** (instead of waiting up to 5 minutes for the login agent):

```bash
tmux kill-session -t apps; launchctl kickstart -k gui/$(id -u)/local.iphone-app-pipeline.claude-rc
```

After a restart, pick the new session in the Claude app. If it doesn't appear, run `tmux attach -t apps`, press the spacebar and scan the QR code again.

Check everything at any time:

```bash
bash ~/Apps/_templates/tools/check-setup.sh
```

---

## What's where

**In this repo**

```
setup.sh                 interactive installer (run once, safe to re-run)
uninstall.sh             removes what setup added, asking first
templates/
  CLAUDE.md              standing rules for Claude ({{PLACEHOLDERS}} filled in by setup)
  app-CLAUDE.md          per-app status file template
  settings.json          commands Claude can run without asking
  launchagent.plist      keeps the session running
  fastlane/              Appfile, Fastfile (beta, register_bundle, testflight_setup lanes), .env
  android/               signing and version snippet for each Android app
tools/
  android.sh             Android: register, test, smoke (emulator), ship (Firebase)
  check-setup.sh         read-only checker
  finish-image.sh        copies a Draw Things image into design/, makes icons App Store-ready
  gen-image.py           Draw Things image generator (HTTP-mode fallback)
  start-claude-rc.sh     starts the tmux + Remote Control session
  verify-asc-key.rb      tests the API key with one read-only request
```

**On the Mac after setup**

```
~/Apps/CLAUDE.md                     standing rules (every app)
~/Apps/.claude/settings.json         pre-approved commands
~/Apps/_templates/                   per-app template, fastlane files, tools
~/Apps/<AppName>/                    one folder per app, each its own private repo
~/.appstoreconnect/                  API key + env (private; never in a repo)
~/.androidkeys/                      Android signing key + env (private; back it up)
~/.claude/skills/grill-me/           the interview skill
~/Library/LaunchAgents/local.iphone-app-pipeline.claude-rc.plist
~/.config/iphone-app-pipeline/config remembered setup answers (no secrets)
```

---

## Security notes

- The API key lives only in `~/.appstoreconnect` (folder `700`, files `600`). Repos ignore `*.p8`. Claude's rules forbid reading, copying or committing it.
- An Admin key can do a lot in App Store Connect. Keep it on this Mac only, and revoke it if the Mac is lost.
- Every app repo is created **private**.
- Remote Control sessions are tied to your Claude account. Anyone signed in to your Claude account can drive the Mac session, so protect that account with a strong password and two-factor authentication.

## Uninstall

```bash
./uninstall.sh
```

It asks before each part, and it never touches your apps, their repos or the Homebrew tools.

## Credits

- [grill-me](https://github.com/mattpocock/skills) by Matt Pocock (MIT)
- [fastlane](https://fastlane.tools), [XcodeGen](https://github.com/yonaskolb/XcodeGen), [Draw Things](https://drawthings.ai)
- [Claude Code Remote Control](https://code.claude.com/docs/en/remote-control)
