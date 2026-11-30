---
title: "How to Share LiteVUE"
abstract: "Three ways to get LiteVUE to other people, from a free zip for testers to a notarized public download, with the exact steps for you and for the person receiving it."
date: 2026-11-29
status: "active"
---

# How to Share LiteVUE

macOS only trusts apps signed by an Apple-registered developer and checked ("notarized") by Apple.
LiteVUE is currently signed **ad-hoc** (no Apple identity). That is fine on your Mac. On anyone else's Mac,
the first open is blocked until they approve it once. Pick the level that fits your audience.

| Level | Who | Cost | Receiver sees |
| :--- | :--- | :--- | :--- |
| 1. Zip, ad-hoc signed | Friends, testers you can talk to | Free | A warning once; must approve in System Settings |
| 2. Developer ID + notarized | The public, a website, GitHub Releases | Apple Developer Program, 99 USD/year | Opens normally |
| 3. Mac App Store | Wide audience, automatic updates | Same membership + App Review | Store install |

## 1. Share with friends and testers today (free)

**You:**
1. `./LiteVUE/compile_tests.sh` → must end `0 Failed`.
2. `./LiteVUE/build_app.sh` → creates `dist/LiteVUE-1.0.0-macOS.zip` (universal, macOS 14+).
3. Send the zip (AirDrop, email, cloud drive, USB stick). Optionally send `dist/LiteVUE-1.0.0-macOS.zip.sha256`
   so they can confirm the file arrived intact: `shasum -a 256 -c LiteVUE-1.0.0-macOS.zip.sha256`.

**Receiver (paste this to them):**
> 1. Double-click the zip, drag **LiteVUE** into **Applications**.
> 2. Open LiteVUE. macOS says it cannot verify the app. Click **Done** (not "Move to Trash").
> 3. Open **System Settings ▸ Privacy & Security**, scroll down, click **Open Anyway** next to LiteVUE, confirm with your password.
> 4. From then on it opens normally. Requires macOS 14 Sonoma or later (Apple Silicon or Intel).
>
> If macOS instead says the app "is damaged", run this once in Terminal and open it again:
> `xattr -dr com.apple.quarantine /Applications/LiteVUE.app`

Only ask people who trust you to do this: the warning exists because an ad-hoc app's origin cannot be checked.

## 2. Public download: Developer ID + notarization

**One-time setup**
1. Join the Apple Developer Program (developer.apple.com, 99 USD/year).
2. In Xcode ▸ Settings ▸ Accounts, create a **Developer ID Application** certificate. Check it:
   `security find-identity -v -p codesigning` → note the full name, e.g. `Developer ID Application: Your Name (TEAMID)`.
3. Create an app-specific password at account.apple.com, then store notary credentials once:
   ```bash
   xcrun notarytool store-credentials litevue-notary --apple-id <your Apple ID> --team-id <TEAMID>
   ```
4. Decide the bundle ID first (see [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) D1): changing it later breaks users' settings.

**Every release**
```bash
./LiteVUE/compile_tests.sh
LITEVUE_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./LiteVUE/build_app.sh
./publication/scripts/notarize.sh litevue-notary     # submit, wait, staple, re-zip, checksum
spctl --assess --type execute -vv dist/LiteVUE.app    # must say: accepted, source=Notarized Developer ID
```
Upload `dist/LiteVUE-<version>-macOS.zip` and its `.sha256` (GitHub Releases, your website, a cloud link).

**Hosting on GitHub.** The checkout's `origin` is the upstream Tufts repository `VUE/VUE` (read-only for you, 11,000
upstream commits). Create your own repository instead; see [LICENSING_AND_BRANDING.md](LICENSING_AND_BRANDING.md) §4
for what to include. Then attach the zip to a GitHub Release. Once notarized and public, a Homebrew cask
(`brew install --cask litevue`) can point at that release.

## 3. Mac App Store (later, if ever)

Requires App Sandbox. LiteVUE would need: the sandbox entitlement plus user-selected file read/write;
security-scoped bookmarks instead of the stored path it uses today to reopen your last map; App Store Connect
metadata, screenshots and a privacy label (LiteVUE collects no data). Worth it only for a broad audience
or paid distribution. Not recommended for version 1.

## What the receiver's Mac needs

- macOS 14 Sonoma or later, Apple Silicon or Intel.
- About 10 MB of disk. No Java, no internet, no account.
- Maps are `.lvue` files (JSON). Tufts VUE `.vue` maps open too (imported, then saved as `.lvue`).
