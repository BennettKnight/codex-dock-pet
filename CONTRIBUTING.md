# Contributing

Thanks for helping improve Codex Dock Pet.

## Before starting

- Search existing issues before opening a new one.
- Open an issue before a large behavior, privacy, data-format, or UI change.
- Keep changes focused. Separate unrelated refactors.
- Read [PRIVACY.md](PRIVACY.md) and [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

For a vulnerability or privacy issue, do not open a public issue. Follow [SECURITY.md](SECURITY.md).

## Set up

Build requirements:

- macOS 15.6 or newer
- Xcode 26 or newer with Swift 6.2 and the macOS 26 SDK

Build and test:

```bash
swift test
./script/build_and_run.sh --build
```

For a local interactive check:

```bash
./script/build_and_run.sh --verify
```

## Pull requests

Before opening a pull request:

1. Run the tests and bundle build.
2. Add or update tests for behavior changes.
3. Update README or privacy documentation when a data source, permission, or user-facing behavior changes.
4. Add a complete notice for adapted third-party code.
5. Explain what you manually verified on macOS.

Use Swift's standard formatting:

```bash
swift format --in-place --recursive Package.swift Sources Tests
```

Do not commit:

- `dist`, `.build`, app bundles, or generated signing output
- Codex session files, prompts, responses, commands, logs with personal paths, or screenshots with task content
- OpenAI/Codex pet artwork
- personal custom-pet artwork without clear permission and licensing
- credentials, tokens, signing identities, or provisioning files

## Scope and compatibility

- Keep the app dependency-free unless a dependency has a clear benefit and its license/security impact is documented.
- Preserve macOS 13 behavior when using newer APIs; keep macOS 26 Liquid Glass behind availability checks.
- Respect Reduce Motion, Light/Dark mode, SF typography, and keyboard accessibility.
- Treat Codex local files as unstable inputs. Parse narrowly, bound reads, reject symlink escapes, and never log unknown fields.
- Do not add installed Codex bundle scanning, extraction, patching, or reverse engineering.

By contributing, you confirm that you have the right to submit the code and assets in your contribution under the repository's project license. Third-party assets and trademarks retain their own terms.
