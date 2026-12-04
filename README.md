# Claude Meta Glass: iOS app

A personal iPhone app that lets you talk to Claude through Ray-Ban Meta glasses. Later, Claude can also see through the glasses camera.

The app listens through the glasses microphone and turns your speech into text on the phone. It sends the text to the gateway and speaks the answer in the glasses speakers. The gateway is a small Go server that holds the Claude API key and the conversation history. It lives in a second repository: [claude-meta-glass-gateway](https://github.com/EmadMokhtar/claude-meta-glass-gateway).

This is a personal build, installed from Xcode. It is not for the App Store.

## Status

Milestone 0 is done: the Xcode project definition, the app target, the `CMGKit` package with empty modules, and one unit test.

Milestone 2 (audio path proof) is done. The hardware check passed on 4 December 2026 with Ray-Ban Meta Wayfarer glasses (see "Hardware results"). The Home screen shows the current audio route and has a test that records 5 seconds and plays them back.

The full plan is in [`docs/PLAN.md`](docs/PLAN.md).
Every decision, including each difference from the plan, is an ADR (architecture decision record) in [`docs/adr/`](docs/adr/README.md).
The mapping from the plan's names to the names in the code is in [`docs/decisions.md`](docs/decisions.md).

## Requirements

| Item | Needed for | Details |
| --- | --- | --- |
| Mac with Xcode 26.4 or later (Swift 6.3 or later) | All iOS work | These versions match Meta's toolkit documentation and sample apps. |
| XcodeGen | Creating the Xcode project | `brew install xcodegen` |
| iPhone with iOS 17.2 or later | Running the app | The minimum version of Meta's toolkit. |
| Apple account, free | Voice (Milestones 2 to 4) | Xcode can install the app on your own phone. The app stops working after 7 days and must be installed again. |
| Apple Developer Program, paid | Camera over Wi-Fi (Milestone 5 and later) | Camera streaming over Wi-Fi needs two capabilities that a free account cannot sign. A slower Bluetooth Classic path works with a free account. See decision D11 in the plan. |
| Ray-Ban Meta glasses, paired in the Meta AI app | Everything | Update the glasses firmware and the Meta AI app first. |

## Build and install

```bash
brew install xcodegen
```

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
```

Edit `Config/Secrets.xcconfig`. Set `CMG_DEVELOPMENT_TEAM` to your Apple team ID and `CMG_BUNDLE_ID` to a bundle ID that is unique to you. Git ignores this file.

```bash
make open
```

`make open` creates `ClaudeMetaGlass.xcodeproj` from `project.yml` and opens it. Without `make`, run `xcodegen generate` and then `open ClaudeMetaGlass.xcodeproj`.

Then, in Xcode:

1. Connect the iPhone with a cable. Choose it as the run destination.
2. Under Signing and Capabilities, check that your team is selected.
3. Press Run.

The first time, the iPhone needs two settings:

- **Developer Mode of iOS.** Settings, Privacy and Security, Developer Mode. iOS asks for a restart. This is a different switch from Meta's Developer Mode in the Meta AI app.
- **Trust the developer.** With a free account: Settings, General, VPN and Device Management, then trust your Apple account.

## Build and test from the command line

```bash
make build
```

```bash
make test
```

`make build` builds the app for the iOS Simulator without signing. `make test` runs the unit tests on the first available iPhone simulator. To choose another simulator, set `DESTINATION`:

```bash
make test DESTINATION='platform=iOS Simulator,name=iPhone 17'
```

`make test-kit` runs the `CMGKit` tests from the package alone. `make help` lists all targets.

## Set up Claude Code for Meta's toolkit

Meta ships a Claude Code plugin with the toolkit. It gives Claude Code skills, a search over Meta's documentation, and a mock device server. The mock device server needs Python 3.8 or later.

This repository's `.claude/settings.json` already registers the plugin's marketplace. Claude Code registers it when you trust this folder. Then install the plugin once:

```bash
claude plugin install mwdat-ios@mwdat-ios-marketplace --scope project
```

Without the project settings, use the two commands from the plan:

```bash
claude plugin marketplace add meta/meta-wearables-dat-ios
```

```bash
claude plugin install mwdat-ios@mwdat-ios-marketplace
```

## Connect the app to the gateway

This works from Milestone 3. Start the gateway first. Its README explains how.

1. On the Mac, run `ipconfig getifaddr en0`. It prints the Mac's address on the Wi-Fi network.
2. In the app, open Settings. Enter `http://<that address>:8080` and the gateway token.
3. The Home screen shows "gateway: reachable".

The phone and the Mac must be on the same Wi-Fi network. For the camera over Wi-Fi (Milestone 5), the gateway needs a public HTTPS address. See "Why the gateway must be public" in the plan.

## Layout

```text
claude-meta-glass-ios/
├── project.yml              XcodeGen input; the .xcodeproj is generated, not committed
├── ClaudeMetaGlass/         the app target (SwiftUI)
│   ├── ClaudeMetaGlassApp.swift
│   ├── Info.plist
│   ├── ClaudeMetaGlass.entitlements
│   ├── Assets.xcassets
│   └── Views/               HomeView; later SettingsView and DebugView
├── Packages/CMGKit/         local Swift package, no user interface, unit-tested
│   ├── Package.swift
│   ├── Sources/
│   │   ├── CMGCore/         state machine, protocols, models
│   │   ├── CMGAudio/        audio session, route monitor, cue sounds
│   │   ├── CMGSpeech/       transcriber, speaker, sentence chunker
│   │   ├── CMGGateway/      gateway client, SSE parser
│   │   ├── CMGTriggers/     one type per trigger source
│   │   └── CMGGlasses/      the only module that imports Meta's toolkit
│   └── Tests/               CMGCoreTests, CMGAudioTests
├── Config/                  Debug.xcconfig, Release.xcconfig, Secrets.example.xcconfig
├── scripts/                 simulator-id.sh
├── docs/                    PLAN.md, adr/ (decisions), decisions.md (name mapping)
├── Makefile
├── CLAUDE.md
└── README.md
```

## Milestone 2 hardware check

The iOS Simulator has no Bluetooth, so this check needs the iPhone and the glasses. Before you start, pair the glasses with the iPhone in the Meta AI app and update their firmware.

1. Install the app on the iPhone (see "Build and install"). Put the glasses on and open the app.
   - Expected: the Home screen shows "The glasses are not the microphone" and "Input: none". This is correct: the audio session is not active yet.
2. Turn on "Keep the audio session active".
   - Expected: a green check and "Glasses microphone in use". Input and Output show the name of the glasses with "(Bluetooth HFP)". Music that was playing pauses or drops to call quality.
3. With the switch still on, fold the glasses.
   - Expected, within a few seconds: the orange warning comes back. Input changes to the iPhone microphone, Output to the iPhone earpiece. "Last route change: the device in use went away".
4. Unfold the glasses and put them on.
   - Expected: "Last route change: a device was connected". Write down whether the Bluetooth HFP route comes back by itself, or only after you turn the switch off and on.
5. Turn the switch off. Choose `default`. Press "Record 5 seconds and play back". The first time, iOS asks for the microphone: allow it.
   - Expected in the glasses: a rising beep, then "Recording. Speak now." on screen. Speak for 5 seconds. A short high beep. Then you hear your own voice in the glasses. Then a falling beep, and "Done." on screen.
6. Choose `voiceChat` and repeat step 5.
   - Write down which mode sounded clearer: `default` or `voiceChat`. The real recognition test comes in Milestone 3.
7. Start the test again and fold the glasses while it records.
   - Expected: "Stopped: the audio device went away, for example the glasses were folded."

Milestone 2 is done when steps 2, 3 and 5 pass. They passed on 4 December 2026.

## Hardware results

The plan marks some behaviour as **VERIFY**: it could not be confirmed from documentation. Each item is tested on the real iPhone and glasses. The result goes into this table.

Test hardware, as reported by the owner: Ray-Ban Meta Wayfarer, model RW4012, Gen 2, firmware 130.2.

| Item | Milestone | Result |
| --- | --- | --- |
| The glasses microphone appears as a Bluetooth HFP route when the session is active | 2 | Yes (2026-12-04). |
| Folding and unfolding the glasses changes the route on the Home screen | 2 | Yes (2026-12-04): the audio moves between the glasses and the iPhone. |
| The recording plays back in the glasses | 2 | Yes (2026-12-04), in `.default` mode. |
| Audio mode: which gives better recognition with the glasses microphone, `.default` or `.voiceChat` | 2 | `.default` (2026-12-04). Playback test, three runs each: `.default` played back fully 3 of 3 times. `.voiceChat` played back fully once, once with the first half cut off, and once with no sound. `.voiceChat` ran without voice processing in the audio engine, so it was not a full test. Re-test after the engine fix ([ADR 0017](docs/adr/0017-rebuild-engine-and-retry-once.md)), same day: `.default` 3 of 3, `.voiceChat` 2 of 3. Recognition quality itself is compared in Milestone 3. See [ADR 0016](docs/adr/0016-default-audio-mode.md). |
| Trigger T2 (App Intent: Action Button or Shortcut), phone unlocked | 4 | Not tested yet |
| Trigger T2 (App Intent: Action Button or Shortcut), phone locked | 4 | Not tested yet |
| Trigger T3 (tap on the glasses as a media button), phone unlocked | 4 | Not tested yet |
| Trigger T3 (tap on the glasses as a media button), phone locked | 4 | Not tested yet |
| Does the photo upload go over mobile data while the phone is on the glasses' Wi-Fi? | 5 | Not tested yet |
| Does photo capture work with a locked phone? | 5 | Not tested yet |
| Is small text readable in a photo from the stream? | 5 | Not tested yet |
| Does photo capture work while the glasses microphone is active? | 5 | Not tested yet |
| Does a second photo work after the camera was stopped? | 5 | Not tested yet |
