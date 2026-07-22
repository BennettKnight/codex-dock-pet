# Codex Dock Pet

An animated Codex-compatible pet that lives in the macOS Dock.

> [!IMPORTANT]
> Codex Dock Pet is an unofficial community project. It is not affiliated with, sponsored by, or endorsed by OpenAI. OpenAI and Codex are trademarks of OpenAI.

The app is local-only: it has no networking, analytics, remote telemetry, account integration, or update service. It ships without OpenAI artwork or anyone's personal pet files.

![Codex Dock Pet: a local animated pet for the macOS Dock](docs/images/social-preview.png)

_Preview art is project-owned and contains no Codex task content, account data, or Codex pet artwork._

## What it does

- Replaces its Dock icon with an animated pet from `~/.codex/pets`.
- Follows Codex's selected custom-pet ID when the matching local package is available.
- Optionally maps local task lifecycle events to working, waiting, failed, completed, and idle animations.
- Optionally enlarges the pet on hover and places status alerts above its Dock tile.
- Adds a white outline from each frame's alpha silhouette, so it adapts to different pet styles.
- Respects Light/Dark mode and Reduce Motion.

## Before you install

This repository currently provides source code only. The build script creates an ad-hoc-signed local app; it is not Developer ID signed, notarized, or distributed through the Mac App Store. The current prototype has been tested on Apple silicon. There is no automatic updater.

Accessibility approval is optional. It is needed only for enhanced hover and Dock-attached alerts. Rebuilding or moving an ad-hoc-signed app can make macOS ask for approval again, so use the stable copy installed by the script.

## Requirements

- To run the app: macOS 13 or newer
- To build from source: macOS 15.6 or newer with Xcode 26+, Swift 6.2, and the macOS 26 SDK
- Optional: a compatible custom pet package in `~/.codex/pets`; otherwise the app uses its fallback paw

The interface uses Liquid Glass on macOS 26 and adaptive system material on earlier supported versions.

## Install from source

```bash
git clone https://github.com/BennettKnight/codex-dock-pet.git
cd codex-dock-pet
./script/build_and_run.sh --install
```

The script builds `dist/CodexDockPet.app`, applies an ad-hoc signature, verifies the bundle, and installs a stable copy at `~/Applications/Codex Dock Pet.app`.

To build without installing:

```bash
./script/build_and_run.sh --build
```

## First launch

1. Optionally add a custom pet to `~/.codex/pets`.
2. Open Codex Dock Pet and choose the pet and Dock-tile size. With no valid custom pet, the fallback paw remains active.
3. Turn on **Enhanced Dock** if you want hover enlargement or Dock alerts, then approve the installed app in **System Settings → Privacy & Security → Accessibility**.
4. Turn on **Mirror Codex activity** if you want task-state animation. Leave it off to keep session-file processing disabled.

Settings are available from the menu-bar paw, Command-, or the Dock pet's context menu.

## Permissions

### Codex activity

Codex activity is opt-in. When enabled, the app incrementally processes raw local JSONL bytes beneath `~/.codex/sessions`. It extracts only lifecycle event type/status, timestamp, thread ID, and the minimum function-call name/ID needed to pair pending input with its resolution. Unknown fields—including prompt, response, reasoning, command, argument, tool-output, and file-content fields—are ignored and are not extracted, stored, or logged.

The app keeps reduced activity state in memory. Turning Codex activity off stops the watcher, clears that state, and returns the pet to idle.

### Accessibility

Enhanced Dock is opt-in. macOS does not otherwise expose an app's exact Dock position, so the app queries the Dock accessibility hierarchy to locate its own Dock element. While enhanced hover is active, it also uses the current pointer position and dismisses the matching help tag for its own item.

The app does not use Accessibility to type, click, control Codex, read Codex content, or change global Dock settings. You can turn Enhanced Dock off in the app and revoke permission separately in System Settings.

See [PRIVACY.md](PRIVACY.md) for the complete local-data boundary.

## Dock alerts

Dock alerts appear only when all of these are true:

- Codex activity is on.
- Enhanced Dock is on.
- Dock notifications are on.
- Accessibility is approved and the app can locate its Dock tile.
- Codex is not the foreground app.

If the Dock tile cannot be located, the app shows no alert; it does not fall back to the center of the screen. Selecting the pet or an alert activates Codex.

| Local lifecycle event | Pet state |
| --- | --- |
| Task started | Working |
| Pending user input | Waiting |
| Tool failure | Brief failed reaction |
| Turn aborted | Failed, then idle |
| Task completed | Wave, then idle |
| No active task | Idle |

Waiting detection is best-effort because there is no documented external Codex status API for every state.

## Custom pets

Codex Dock Pet supports the same local custom-pet directory described in the [Codex pet documentation](https://learn.chatgpt.com/docs/pets?surface=app):

```text
~/.codex/pets/my-pet/
├── pet.json
└── spritesheet.webp
```

Example manifest:

```json
{
  "id": "my-pet",
  "displayName": "My Pet",
  "description": "A tiny companion.",
  "spriteVersionNumber": 2,
  "spritesheetPath": "spritesheet.webp"
}
```

Supported atlases use `192×208` cells in eight columns:

- `1536×1872` for the 8×9 format
- `1536×2288` for v2 8×11 packages with `"spriteVersionNumber": 2`

The loader rejects absolute sprite paths, traversal outside a package, symlink escapes, oversized files, malformed manifests, and incompatible dimensions. Installed Codex application bundles are not scanned, unpacked, or modified. If Codex selects a built-in pet without a matching custom package, Codex Dock Pet keeps its current valid custom pet or uses the fallback paw.

Do not commit pet artwork unless you own it and intend to license it with your contribution.

## Development

```bash
swift test
./script/build_and_run.sh --build
./script/build_and_run.sh --verify
```

`--verify` runs tests, validates the generated app bundle and signature, and launches the app. CI runs the non-interactive test and bundle checks on a macOS 26 runner.

The project is dependency-free SwiftPM code:

- `CodexDockPetCore` contains package validation, animation timelines, privacy-filtered event parsing, activity reduction, persistence, and session watching.
- `CodexDockPet` contains the SwiftUI interface and narrow AppKit bridges for Dock rendering and the hover panel.
- `Tests` covers package safety, animation geometry, event privacy, incremental reads, truncation, and lifecycle reduction.

Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request. Report security issues through [SECURITY.md](SECURITY.md), not a public issue.

## License

Project-owned code and assets are available under the [MIT License](LICENSE). Third-party material retains its original terms; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Current limitations

- Source-only preview; no signed or notarized downloadable release.
- Apple silicon is tested; Intel is not currently verified.
- Codex's local file formats are not a documented third-party API and may change.
- Waiting/approval detection is best-effort.
- Moving or rebuilding the ad-hoc-signed app may reset Accessibility approval.

## Attribution and trademarks

Animation-state structure and timing in `Animation.swift` are adapted from the MIT-licensed [Multi Codex Pets](https://github.com/anthnykr/multi-codex-pets) project. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for its complete notice and [ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md) for other references.

The MIT License does not grant rights to OpenAI trademarks, Codex artwork, or personal custom-pet artwork.
