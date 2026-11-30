# SwiftUI `MenuBarExtra` variant

An alternative front-end for NightDim built with SwiftUI's `MenuBarExtra` (macOS 13+) instead of the AppKit `NSStatusItem`. It reuses the **entire shared engine** unchanged — only the app entry point and menu UI differ.

## What changes vs. the AppKit app

| | AppKit (default) | SwiftUI variant |
|---|---|---|
| App entry | `NightDimApp.swift` (`NSApplication`) | `NightDimSwiftUIApp.swift` (`App` + `MenuBarExtra`) |
| Menu / icon | `MenuBarController.swift` (`NSStatusItem`) | `MenuBarExtra { … }` |
| Left-click = instant activate | ✅ yes | ❌ click opens the menu; first item is *Activate Night Mode* |
| App delegate | `AppDelegate.swift` | `SwiftUIAppDelegate` (inside the variant file) |

Shared, untouched: `NightModeCoordinator`, `BrightnessController`, `KeyboardBacklightController`, `InputMonitor`, `Fader`, `Permissions`, `LaunchAtLogin`, `PersistedState`, and the Obj-C `KeyboardBrightnessShim`.

**Why the click behavior differs:** `MenuBarExtra` doesn't expose the status-item button's `target`/`action`, so you can't distinguish a left-click (instant activate) from a right-click (menu) the way the AppKit version does. If instant-click-to-dim matters to you, use the AppKit app; if you prefer a declarative, modern code style, use this.

## How to build it

Create a **second app target** in `NightDim.xcodeproj` (or a separate project) that includes:

- This file: `Variants/SwiftUIMenuBarExtra/NightDimSwiftUIApp.swift`
- All shared sources **except** the AppKit entry points — i.e. include everything from `NightDim/` **minus** `NightDimApp.swift`, `AppDelegate.swift`, and `MenuBarController.swift`.
- The same `Info.plist` (keep `LSUIElement = YES`), `NightDim.entitlements`, and `NightDim-Bridging-Header.h`.

In Xcode:
1. **File → New → Target → App** (macOS), name it e.g. `NightDim-SwiftUI`.
2. Remove the auto-generated `*App.swift`/`ContentView.swift`.
3. Add the files listed above to the new target (check the target box; the AppKit trio stays unchecked).
4. Set the bridging header build setting (`SWIFT_OBJC_BRIDGING_HEADER`) and disable App Sandbox, exactly as the main target does.
5. Build & run.

> The two app entry points can't live in the *same* target — each defines `@main`, which would be a duplicate-entry-point error.

## Verifying it compiles

From the repo root (requires the Command Line Tools / Xcode toolchain):

```sh
SDK=$(xcrun --show-sdk-path)
clang -c -fobjc-arc -isysroot "$SDK" -target arm64-apple-macos14.0 -I NightDim \
  NightDim/KeyboardBrightnessShim.m -o /tmp/shim.o
swiftc -sdk "$SDK" -target arm64-apple-macos14.0 -parse-as-library \
  -import-objc-header NightDim/NightDim-Bridging-Header.h -I NightDim \
  Variants/SwiftUIMenuBarExtra/NightDimSwiftUIApp.swift \
  NightDim/NightModeCoordinator.swift NightDim/BrightnessController.swift \
  NightDim/KeyboardBacklightController.swift NightDim/InputMonitor.swift \
  NightDim/Fader.swift NightDim/Permissions.swift NightDim/LaunchAtLogin.swift \
  NightDim/PersistedState.swift NightDim/MoveToApplications.swift /tmp/shim.o -o /tmp/NightDimSwiftUI
```
