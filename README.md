# NightDim

NightDim is a macOS 14+ menu-bar utility for **direct distribution**. Left-click the lightbulb to fade supported displays to black and turn off the built-in keyboard backlight. The Mac is not told to sleep; its normal sleep and lock settings still apply. A key press, mouse click, pointer movement, drag, or scroll dismisses Night Mode. A stationary finger on the trackpad is not a reliable global input event.

Right-click or Control-click the lightbulb for Night Mode, Launch at Login, and Quit. macOS may require approval in Login Items. Low Power Mode is intentionally not changed.

## Tester download

**[Download NightDim for Mac (.dmg)](https://github.com/NightDimStudio/NightDim/raw/refs/heads/main/NightDim-Tester-Not-Notarized-by-Apple.dmg)**

**Tester build: not notarized by Apple.** Requires macOS 14 or later. No Xcode needed.
Open the image, drag NightDim to Applications, eject the image, and launch NightDim from Applications.
macOS may block the first launch because Apple has not checked this build. If you are
unsure, do not open it. See [Apple's explanation of the warning](https://support.apple.com/en-us/102445).
Do not disable Gatekeeper.

### If macOS blocks NightDim on first launch

Use these steps only if the alert says Apple **cannot check NightDim for malicious software**, you downloaded the DMG from this repository, and you trust it. If the alert says NightDim **will damage your computer** or **is damaged**, do not open it.

1. Dismiss the alert with **OK** or **Done**. If you opened NightDim from the disk image, drag it into **Applications** and try opening that copy once.
2. Open the Apple menu > **System Settings > Privacy & Security**. Scroll down to **Security** and find the message naming **NightDim**.
3. Click **Open Anyway**, then confirm when prompted. If the button has disappeared, try opening NightDim from Applications again and return to Settings.

This exception applies only to NightDim. No Terminal command is needed. On a work or school Mac, ask IT if the option is unavailable.

### If Accessibility is already on after an update

If you replaced an older copy and the Accessibility switch is already on but NightDim still asks,
quit NightDim, remove its entry under System Settings > Privacy & Security > Accessibility,
add the copy from Applications, turn its switch on, and reopen it.

## Build and install

Open `NightDim.xcodeproj` in Xcode, select the NightDim scheme and your signing team, and run on My Mac. For a direct release, see [RELEASE.md](RELEASE.md). A SwiftUI [alternative front end](Variants/SwiftUIMenuBarExtra/) shares the same hardware implementation.

The first activation needs **System Settings > Privacy & Security > Accessibility**. An active session event tap consumes the triggering event, not necessarily the rest of a gesture or held-key repeats. Brief trailing mouse movement after activation is ignored. If the tap cannot be armed or the brightness values cannot be saved, the app does not dim anything.

## Compatibility and recovery

- Screen control uses Apple's private DisplayServices framework. Many external displays do not support it. This is not an overlay or a screen lock.
- Keyboard control uses the private CoreBrightness framework. The app checks the expected method signatures and selects a reported built-in backlit keyboard. If it cannot read a usable level, it skips keyboard control. If the keyboard was already dark, NightDim leaves it alone. macOS's ambient light, inactivity and lid policies can independently affect the visible LEDs.
- The screen fades; the keyboard receives a single dim command instead of a stream of animation writes. On wake, NightDim checks keyboard readback and makes bounded retries. If a restore fails, the remaining targets are kept locally. The menu then offers **Retry Brightness Restore** or **Forget Unfinished Restore** if you already fixed it manually.
- Normal quit and sleep request an immediate restore. A force kill cannot run cleanup; reopening NightDim retries the saved values. Do not rely on this app for privacy or access control.
- **Do not submit this build to the Mac App Store.** It uses undocumented hardware controls and is not sandboxed. [Apple's guidelines](https://developer.apple.com/app-store/review/guidelines/) require public APIs and an appropriate sandbox. Notarization of a direct download does not change that.

## Privacy

The app has no account, analytics SDK, advertising, or network client. It uses event **types** to dismiss; it does not read typed characters, save keystrokes, or transmit input. Its recovery record contains only display identifiers and brightness values under the current user's Application Support directory. It removes that record after successful recovery. An empty lock file coordinates multiple updated copies. Accessibility can be revoked in System Settings.

The app's runtime privacy is separate from **publisher identity**: signed distributions identify the developer, and publishing a Git repository also exposes commit author metadata. Do not include signing keys, provisioning material or account passwords in source or release assets.

To keep your team setting out of source control, use `DEVELOPMENT_TEAM = YOUR_TEAM_ID` in the optional, ignored `Config/Signing.local.xcconfig` instead of saving it in the Xcode project.

## On-device checks

Run `bash Tests/run.sh` for simulated hardware failures and recovery-storage checks. Add `--probe` for a read-only availability check of this Mac's hardware APIs. Neither command dims your Mac.

1. Quit any previous NightDim build. Run the updated build. In a dim room, set the keyboard and screen to visibly different nonzero levels. Activate and dismiss with a **trackpad movement**, then repeat with a click and key press. Both should return to the starting levels.
2. Repeat after your keyboard inactivity timeout and with automatic keyboard brightness enabled. Also start once with keyboard brightness at zero: the app must not turn it on. If readback succeeds but the LEDs stay dark, note the model, macOS version, and whether Control Center's keyboard slider returned to its starting position.
3. Dismiss during fade-out, quit during fade-in, sleep/wake while dark, and disconnect/reconnect a dimmable external display. Confirm no display or keyboard is left dark after recovery. If needed, set brightness manually in Control Center.
4. Try without Accessibility access; no brightness should change. Check that normal typing works outside Night Mode.

## License

[MIT](LICENSE).
