# Working on Ondo

Ondo is a macOS 13+ menu bar app built with Swift Package Manager, SwiftUI and AppKit.
The app bundle is `Ondo.app`. The Swift executable is still named `TrackpadZones`.

## Where to make changes

- `Sources/TZCore` owns profiles, zone geometry and gesture logic. Keep it independent of AppKit.
- `Sources/TZPlatform` handles touch input, activation, permissions and action execution.
- `Sources/CMultitouch` loads MultitouchSupport dynamically. Keep the missing-framework path usable.
- `Sources/TrackpadZones` contains the menu, overlay, editor and app state. Guard newer macOS APIs and keep the macOS 13 fallback.

Read the affected code and its tests first. Keep changes scoped to the request.
For a bug fix, reproduce the failure and add a regression test where practical.

## Behavior to preserve

- Hold **Fn + Control** by default to activate the overlay. Releasing the keys restores normal pointer input.
- **Direct** sends each digit immediately. Esc closes the overlay and keeps the typed digits.
  **Buffered** commits on release and discards pending digits on Esc.
- Keep contacts from different trackpads separate. Preserve short taps even when several touch frames arrive before a UI refresh.
- Suspend zone actions while the user edits a layout or interacts with the status menu.
  Keep script execution off the main thread.
- Preserve existing profiles and bindings when changing defaults or templates.
  Use disposable profiles in tests. Imported scripts can run as soon as the overlay opens.
  See [SECURITY.md](SECURITY.md) before testing imports or sharing examples.

## Build and verify

Run commands from the directory containing `Package.swift`.

| Task | Command |
| --- | --- |
| Run the core or platform tests | `swift test --filter TZCoreTests` or `swift test --filter TZPlatformTests` |
| Match the checks in CI after code changes | `swift test` then `swift build -c release` |
| Build the signed app | `scripts/build_app.sh` |
| Build and open the signed app | `scripts/build_app.sh --run` |
| Check signing continuity after building | `scripts/check_signing.sh` |

Use a consistent signing certificate and bundle identifier across local builds.
The build script defaults to `Apple Development` and `dev.trackpadzones.app`.
Changing identity can invalidate Accessibility and Input Monitoring grants.

For menu changes, check opening, closing with the arrow, Esc, rapid clicks and profile selection.
Verify a single highlight, centered placement near screen edges and Reduce Motion.
For recordings, keep only one Ondo icon visible and check the exported frames for private content.

Report which checks ran. Distinguish a successful build, a running app and physical trackpad testing.
Replayed input alone cannot verify hardware behavior.

## Documentation

Keep UI text and public documentation in English. Update [the guide](docs/guide.md) when user steps change.
If the workspace includes `PROJECT.md`, record decisions, verification and outstanding issues there in Russian.
Keep local logs, personal profiles, signing material and temporary captures out of commits.
