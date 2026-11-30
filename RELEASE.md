# Releasing NightDim publicly

NightDim ships as a **Developer ID-signed, notarized disk image**, not through the Mac App Store. Customers install the app by dragging it into Applications; only the finished DMG needs to be public. A normal first-open confirmation or Accessibility prompt is not a signing failure.

Because NightDim uses private frameworks and disables the App Sandbox, it **cannot** go on the Mac App Store. The standard route is **Developer ID + notarization + a DMG**, which is what this guide covers.

**Submission gate:** Do not upload the `NightDim` archive or DMG to App Store Connect. Apple requires public APIs (2.5.1) and appropriate sandboxing (2.4.5). Developer ID notarization is not App Review. We have not identified a documented, sandbox-compatible API for setting and reading the built-in MacBook keyboard backlight. A Store edition would need a separately tested design, such as window-based screen blackout without hardware control, accurate metadata, and a hosted privacy policy. See [Apple's review guidelines](https://developer.apple.com/app-store/review/guidelines/).

Before shipping even the direct edition, run `bash Tests/run.sh` and the [on-device checks](README.md#on-device-checks). An ad-hoc build or successful compile does not validate a Developer ID signature.

---

## 0. Prerequisites (one-time)

- An active **Apple Developer Program** membership.
- In Xcode Settings, select your Apple Account and program team, then **Manage Certificates → + → Developer ID Application**. For a local release you need the certificate **and its matching private key** in your keychain. An Apple Development identity (for testing) or Developer ID Installer identity (for packages) is not a substitute. See [Apple's Developer ID guide](https://developer.apple.com/developer-id/).
- Check locally with `security find-identity -v -p codesigning`. If there is no valid Developer ID Application entry, stop here. Do not share passwords or private keys.
- For the Terminal commands below, run `xcrun notarytool store-credentials "NOTARY"` once and follow Apple's prompts locally. Keep credentials in Keychain, not in scripts or source control.
- `brew install create-dmg`

## 1. Turn on Hardened Runtime (required for notarization)

Release already enables Hardened Runtime. When checking the target's **Signing & Capabilities**:
- Confirm Hardened Runtime is enabled for Release.
- Leave the default options. NightDim's `dlopen` of Apple's private system frameworks is allowed under Hardened Runtime (they're Apple-signed), so you do **not** need "Disable Library Validation".
- Keep **App Sandbox OFF** (it must stay off — that's why this isn't App-Store-eligible).

> Keep a Debug config without Hardened Runtime for day-to-day development if you like; only the Release build you ship needs it.

## 2. Build a signed Release app

In Xcode:
1. Set the scheme to **Release** (Edit Scheme → Run → Build Configuration, or just use Archive).
2. **Product → Archive**.
3. In the Organizer: **Distribute App → Direct Distribution** (Developer ID). This signs it with your Developer ID and submits it to Apple for **notarization** automatically.
4. When notarization succeeds, **Export** the app. The export is signed, notarized, and stapled.

<details>
<summary>Or do signing + notarization from the command line</summary>

```sh
# Sign (Developer ID Application: Your Name (TEAMID))
codesign --force --timestamp --options runtime \
  --entitlements NightDim/NightDim.entitlements \
  --sign "Developer ID Application: Your Name (TEAMID)" \
  /path/to/NightDim.app

# Notarize (store credentials once with `xcrun notarytool store-credentials`)
ditto -c -k --keepParent /path/to/NightDim.app NightDim.zip
xcrun notarytool submit NightDim.zip --keychain-profile "NOTARY" --wait

# Staple the ticket onto the app
xcrun stapler staple /path/to/NightDim.app
```
</details>

## 3. Build the DMG (the drag-to-Applications window)

```sh
./package_dmg.sh /path/to/NightDim.app
```

This produces `NightDim.dmg` with the app on the left and an **Applications** shortcut on the right — the familiar drag-to-install window.

## 4. Notarize the DMG too

The `.app` inside is already notarized, but the disk image itself should be as well, so Gatekeeper is happy when users download the `.dmg`:

```sh
# Sign the final disk image, not just the app inside it. Use your actual identity.
codesign --timestamp --sign "Developer ID Application: Your Name (TEAMID)" NightDim.dmg
xcrun notarytool submit NightDim.dmg --keychain-profile "NOTARY" --wait
# Continue only after Apple's submission status is Accepted.
xcrun stapler staple NightDim.dmg
```

## 5. Verify before publishing

```sh
spctl -a -vvv -t execute /path/to/NightDim.app   # should say: accepted, source=Notarized Developer ID
codesign --verify --strict NightDim.dmg
xcrun stapler validate NightDim.dmg
spctl -a -vvv -t open --context context:primary-signature NightDim.dmg
```

Before publishing, test a downloaded copy on a second Mac if available, including the trackpad/keyboard restore checks. Publish **only the final verified DMG** to your website or release host. An earlier locally built Debug DMG is not a release.

---

## Automated releases (GitHub Actions)

Steps 2–5 above are automated by [`.github/workflows/release.yml`](.github/workflows/release.yml). Push a tag and it builds, signs, notarizes, packages the DMG, and attaches it to a GitHub Release:

```sh
git tag v1.0.0
git push origin v1.0.0
```

It needs these repository **secrets** (Settings → Secrets and variables → Actions):

| Secret | What it is |
|---|---|
| `BUILD_CERTIFICATE_BASE64` | Developer ID Application cert + key, exported as `.p12`, then `base64 -i cert.p12` |
| `P12_PASSWORD` | Password set when exporting the `.p12` |
| `KEYCHAIN_PASSWORD` | Any random string (temporary CI keychain) |
| `APPLE_ID` | Apple Developer account email |
| `APPLE_APP_PASSWORD` | App-specific password from appleid.apple.com |
| `APPLE_TEAM_ID` | Your 10-character Team ID |

## What the user experiences

1. Downloads `NightDim.dmg`, double-clicks it → the **drag-to-Applications window** opens.
2. Drags NightDim onto **Applications**.
3. Launches it from Applications/Spotlight — no "unidentified developer" warning (it's notarized).
4. If they instead run it straight from the DMG, the built-in **"Move to Applications folder?"** prompt (see `MoveToApplications.swift`) offers to relocate it.
5. First time they activate Night Mode, macOS asks for **Accessibility** — a one-time grant.

## Notes / gotchas

- **Accessibility re-grant:** every *new signature* is a new identity to TCC. Your shipped, notarized build is stable, so end users grant Accessibility once. (During development, rebuilds change the signature and may require re-granting — that's a dev-only annoyance.)
- **Private frameworks:** `DisplayServices` / `CoreBrightness` are not API-stable. A major macOS update could rename/remove symbols; the app degrades to a no-op rather than crashing, but you may need to ship an update.
- **Version bumps:** increment **Build** (and **Version**) in the target's General tab for each release so notarization and updates are tracked cleanly.
