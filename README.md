# Codex Dock Pet

Codex Dock Pet is a small native macOS app that turns its Dock icon into an animated Codex-compatible pet. It loads local pet packages, mirrors best-effort Codex activity, and never patches Codex or sends data over the network.

Codex Dock Pet is an unofficial community project and is not affiliated with or endorsed by OpenAI.

## Requirements

- macOS 13 or newer
- Xcode 26 or newer with Swift 6.2 and the macOS 26 SDK
- A custom pet under `~/.codex/pets`, or a compatible built-in atlas in the installed Codex app

The app supports both standard `1536×1872` atlases and v2 `1536×2288` atlases. Each frame is `192×208`, with eight columns. V2 packages must declare `"spriteVersionNumber": 2`.

## Build and run

```bash
./script/build_and_run.sh
```

The script builds a real macOS app bundle at `dist/CodexDockPet.app`, applies an ad-hoc signature, stops an older running copy, and launches the new build. The Codex workspace Run action invokes the same script.

Useful verification commands:

```bash
swift test
./script/build_and_run.sh --build
./script/build_and_run.sh --verify
./script/build_and_run.sh --install
```

The current missing-pet app mark is stored at `Assets/CodexDockPetMissingPetIcon.png`. The build script derives the standard macOS icon sizes, packages them as `AppIcon.icns`, and embeds the artwork before signing the app bundle. The artwork was created for this project with ChatGPT Image.

`--install` places the current prototype at `~/Applications/Codex Dock Pet.app`. Use that stable copy for Accessibility permission and normal launches. The `dist` copy is a disposable development artifact; replacing an ad-hoc-signed build can require Accessibility authorization again.

This repository currently provides source code only. The local build is an arm64, ad-hoc-signed prototype and is not a notarized binary release.

## Use

1. Launch the app and complete the three-step welcome flow. Choose the pet and size, preview enhanced hover, then enable the optional Dock features or finish without them.
2. Open settings from the paw icon in the macOS menu bar, press Command-, or right-click the Dock pet and choose **Open settings…**.
3. Choose a pet, adjust its size, or preview any standard animation. Changing the selected pet in Codex automatically updates the Dock pet.
4. Leave **Mirror Codex activity** enabled to react to local task lifecycle events.

The settings window keeps standard macOS title-bar chrome and native traffic-light controls. A compact sidebar separates Pet, Activity, Dock & alerts, and Privacy & about. Cards use interactive Liquid Glass on macOS 26 and adaptive system material on earlier supported versions; the interface follows Light/Dark mode, Reduce Motion, and SF typography.

### Enhanced Dock hover

Install the stable copy with `./script/build_and_run.sh --install`, then open **Dock & alerts** and choose **Enable enhanced Dock**. Enable `~/Applications/Codex Dock Pet.app` in System Settings → Privacy & Security → Accessibility. When the app finds its Dock tile, the Enhanced Dock and notification switches appear. **Show app** reveals the exact bundle if macOS asks you to select it manually. The permission is used only to read the Codex Dock Pet tile's current position and size. Hovering the Dock pet then presents a transparent top-level panel anchored to its tile. On a bottom Dock, the pet smoothly grows upward to 145% of the current icon height without extending below the Dock. Left and right Dock layouts grow inward and stay within the current display. The original tile is cleared during this handoff, leaving only one visible pet.

While enhanced hover is active, the app also dismisses its own matching Dock app-name help tag so the system tooltip does not appear behind the enlarged pet. It does not change the user's global Dock settings or affect labels for other apps.

### Status notifications

Privacy-filtered Codex lifecycle changes appear as smooth status bubbles above the enlarged Dock pet. Working uses blue sparkles, waiting uses an orange input badge, failure uses a red warning, and completion uses a green checkmark. Each notification carries a restrained semantic tint and slides above the pet as it scales. Click either a status bubble or the Dock pet to activate Codex; settings remain available from the menu-bar paw, Command-, and the Dock pet's right-click menu. Notifications never include prompts, responses, commands, filenames, or reasoning. The overlay uses low-distortion Clear Liquid Glass on macOS 26 and a more opaque adaptive material on earlier supported macOS versions, avoiding a heavy blurred halo over the Dock. Both the notification surface and settings follow Light/Dark mode and use the system SF typeface.

Dock notifications require all four conditions: **Mirror Codex activity** is on, **Enhanced Dock** is on, **Dock notifications** is on, and macOS Accessibility is currently approved with the app’s Dock tile located. If any condition becomes false, a visible alert is removed and no centered fallback appears. You can turn alerts off independently while keeping enhanced hover. Turning an in-app feature off never changes the separate macOS permission.

The Working, Waiting, Failed, and Waving animation previews in settings also display their corresponding notification style for visual testing.

Lifecycle notifications are suppressed while Codex is the foreground application because the user can already see the active task. Any visible pet notification dismisses immediately when the user switches back to Codex.

If no valid package exists, the Dock displays a paw-print fallback. **Refresh pets** rescans `~/.codex/pets`; **Open pet folder** opens that location in Finder.

The app follows Codex Desktop's `selected-avatar-id` when present, then falls back to the public `[tui].pet` setting in `config.toml`. Custom ids such as `custom:based-chef` map to their local package id. Built-in pets are discovered read-only from the installed Codex application's ordinary resources or Electron ASAR index. The selected frame data is read directly into memory; the app never patches, extracts, or unpacks the signed Codex bundle.

Every rendered frame receives a white keyline generated from its alpha silhouette at runtime. Because the outline is based on transparency rather than sprite color, it works for pixel, sticker, plush, vector, painterly, and other pet-safe styles.

## Activity mapping

| Local event | Pet state |
| --- | --- |
| Task started | Working |
| Pending user input | Waiting |
| Tool failure | Brief failed reaction |
| Turn aborted | Failed, then idle |
| Task completed | Wave, then idle |
| No active task | Idle |

Multiple threads are reduced with this priority: waiting, failure reaction, running, completion reaction, idle. Unmatched tasks expire after six hours so a crashed or abandoned session cannot leave the pet permanently working.

Waiting/approval detection is best-effort because Codex Desktop does not expose a public status API for every state.

## Pet package format

```text
~/.codex/pets/my-pet/
├── pet.json
└── spritesheet.webp
```

```json
{
  "id": "my-pet",
  "displayName": "My Pet",
  "description": "A tiny companion.",
  "spriteVersionNumber": 2,
  "spritesheetPath": "spritesheet.webp"
}
```

Spritesheet paths are resolved inside their package folder. Absolute paths, traversal outside the folder, malformed manifests, incorrect dimensions, and v2 atlases without version 2 are rejected.

## Project structure

- `CodexDockPetCore`: package and built-in discovery, Codex selection parsing, timelines, privacy-filtered event parsing, activity reduction, persistence, and session watching
- `CodexDockPet`: SwiftUI settings/menu-bar UI plus narrow AppKit bridges for Dock rendering, context menus, and the top-level hover panel
- `Tests`: manifest, geometry, timeline, reducer, privacy, partial-write, and truncation coverage

See [PRIVACY.md](PRIVACY.md) for the complete local-data boundary and [ACKNOWLEDGEMENTS.md](ACKNOWLEDGEMENTS.md) for references consulted during development.
