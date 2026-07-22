# Privacy

Codex Dock Pet runs locally. It contains no networking, analytics, remote telemetry, account integration, cloud storage, or update service.

## Data it processes

| Source | When | Purpose |
| --- | --- | --- |
| `~/.codex/pets/*/pet.json` and its local PNG/WebP | Always | Discover and render custom pets |
| `~/.codex/.codex-global-state.json` and `~/.codex/config.toml` | Always | Extract only the selected custom-pet ID |
| `~/.codex/sessions/**/*.jsonl` | Only when **Codex activity** is on | Reduce local lifecycle events to a pet state |
| macOS Dock accessibility hierarchy and pointer position | Only when **Enhanced Dock** is on and Accessibility is approved | Locate this app's Dock element, anchor hover/alerts, and dismiss its matching help tag |
| This app's `UserDefaults` | Always | Save its pet, size, feature toggles, and onboarding state |

The app does not scan, extract, or unpack the installed Codex application bundle. It does not copy custom pet artwork into this repository.

## Session processing

When Codex activity is enabled, the watcher incrementally processes raw JSONL bytes from local session files. It extracts only:

- lifecycle event type and status
- timestamp
- thread identifier derived from the local filename
- function-call name and identifier when needed to pair a pending input request with its resolution

Unknown fields are ignored. Prompt text, assistant responses, reasoning, commands, arguments, tool output, and file contents are not extracted into the event model, stored, or logged. Parsed lifecycle state remains in memory and is not written to another log or database.

The watcher rejects symlinks and paths outside the sessions directory, limits initial and incremental reads, bounds partial-line buffering, and handles truncation without retaining an unbounded record.

Turning **Codex activity** off stops the watcher, clears in-memory activity state, returns the pet to idle, and suppresses task alerts.

## Pet packages and settings

The package loader accepts only bounded regular files beneath a custom package directory. It rejects symlink escapes, absolute sprite paths, path traversal, malformed manifests, unsupported file types or dimensions, and oversized manifests or images.

Selected-pet checks read only bounded regular local settings files. The app extracts the pet ID and discards the rest.

## Accessibility

Accessibility is optional and is requested only after the user chooses to enable Enhanced Dock. The app queries the Dock accessibility hierarchy to locate its own Dock element. It also reads the current pointer position and, during enhanced hover, dismisses the matching help tag for its own item.

Accessibility is not used to type, click, control Codex, read Codex content, inspect other applications' content, or change global Dock settings.

Enhanced hover and Dock alerts stop when the in-app feature is turned off or permission becomes unavailable. Turning the feature off does not revoke the separate macOS permission; users can revoke it in **System Settings → Privacy & Security → Accessibility**.

## Dock alerts

An alert can appear only when Codex activity, Enhanced Dock, and Dock notifications are all on and the app can locate its Dock tile. Alerts are suppressed while Codex is the foreground app. If the tile cannot be located, no centered fallback is shown.

Alerts contain only a short state label and icon. They never contain prompt text, responses, reasoning, commands, file paths, or tool output.

## What it changes

- Its own preferences in `UserDefaults`
- Its generated app bundle under `dist` during development
- The stable local app copy under `~/Applications` when `--install` is used

It does not modify Codex configuration, session files, the Codex application, global Dock settings, or pet source files. It does not install hooks or replace Codex notification settings.

## Questions or reports

For a suspected privacy or security issue, follow [SECURITY.md](SECURITY.md) and do not attach session files, prompts, commands, personal pet artwork, or unredacted logs to a public issue.
