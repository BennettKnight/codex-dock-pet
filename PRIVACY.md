# Privacy

Codex Dock Pet is local-only.

## What it reads

- `~/.codex/pets/*/pet.json`
- The referenced local PNG or WebP spritesheet inside each pet folder
- JSONL files beneath `~/.codex/sessions`
- `~/.codex/.codex-global-state.json` and `~/.codex/config.toml` for only the selected pet/avatar id
- Compatible built-in atlas files exposed as PNG/WebP resources by the installed Codex app
- With Enhanced Dock enabled and macOS Accessibility approved, the Codex Dock Pet item's accessibility position and size, its matching Dock help tag, and the current mouse position

From session files, the parser extracts only:

- lifecycle event type and status
- timestamp
- thread identifier derived from the local filename
- function call identifier and name when needed to pair a pending input request with its resolution

The parser ignores prompts, assistant messages, reasoning, commands, tool arguments, tool output, file contents, and other transcript fields. Extracted lifecycle state remains in memory and is not written to another log or database.

## What it changes

- The app’s own preferences in `UserDefaults` (pet, size, live sync, Enhanced Dock, Dock notifications, and onboarding completion)
- Its own generated app bundle beneath this repository’s `dist` directory during development

It does not modify Codex configuration, patch, extract, or unpack the Codex application, install hooks, replace `notify`, alter session files, or copy pet artwork into the repository. Built-in sprite bytes are read from the installed bundle into memory only while the app is running.

Accessibility access is optional and is not requested until the user explicitly chooses **Enable enhanced Dock**. The app uses it only to locate its own Dock tile so the enlarged pet stays bottom-aligned, Dock alerts remain attached to that tile, and the app’s own matching help tag can be dismissed during hover. It does not read prompts, type, click, control Codex, or inspect other applications.

Hover and Dock alerts require both the in-app **Enhanced Dock** setting and live macOS Accessibility approval. Dock alerts also have their own independent **Dock notifications** toggle. They stop immediately when their in-app toggle is turned off or permission is unavailable. The app never falls back to displaying a Dock alert in the center of the screen when it cannot locate its tile. Turning an in-app toggle off does not revoke the separate macOS permission; the user remains in control of that permission in System Settings.

Turning off **Mirror Codex activity** stops the session watcher, clears its in-memory activity state, and suppresses Dock notifications until activity mirroring is enabled again.

## Network and telemetry

The app contains no networking, analytics, telemetry, account integration, or update service.
