# Tidy Mobile 1.1 for iPhone and iPad

**[Download Tidy.ipa](https://github.com/manishjan1811/tidy-mac/releases/download/tidy-mobile-v1.1.0/Tidy.ipa)** · [Mobile source](https://github.com/manishjan1811/tidy-mac/tree/mobile/Mobile) · [Build history](https://github.com/manishjan1811/tidy-mac/actions/workflows/mobile.yml?query=branch%3Amobile)

One file supports iPhone with iOS 17 or later and iPad with iPadOS 17 or later. This is a personal testing build. It requires signing on your computer before installation. The Mac download, Tidy.dmg, is a separate app.

**Anyone can download the IPA without signing in to GitHub.** Opening it in Safari or Files does not install the app. Download it on the computer that runs Sideloadly. To update a previous install, use the same Apple Account and keep the same bundle identifier. Leave the old copy installed while signing the update.

## Install with Sideloadly on a Mac

1. On your Mac, download **Tidy.ipa** above. Keep the file as it is. If your browser adds a ZIP extension, download again and keep the original filename.
2. Get [Sideloadly](https://sideloadly.io/) from its official site. This is a third-party signing tool. Use it only if you trust it. You do not need to install Xcode to use the ready-made IPA.
3. Unlock your iPhone, plug it into your Mac with a data cable and tap **Trust** if asked to trust your Mac.
4. Open Sideloadly and select the connected iPhone. Drag **Tidy.ipa** into its window. Leave the default Apple ID signing method enabled. Sign in to the tool with a free Apple Account and click **Start**. Finish authentication on your own device. Never post credentials, pairing records or codes in GitHub issues.
5. On your iPhone, if asked, open **Settings → General → VPN & Device Management** and trust only the developer entry matching your own signing account. If iOS asks for Developer Mode, go to **Settings → Privacy & Security → Developer Mode**, review the security warning and restart. Confirm after unlocking. [Apple's Developer Mode guide](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
6. Open Tidy from the Home Screen. Repeat steps 3–6 with your iPad selected. You can use the same IPA.

### Why does the app stop opening?

Free personal signing profiles expire after **7 days**. Keep the Mac available with Sideloadly's auto-refresh enabled. For wireless refresh enable **Show this device when on Wi-Fi** in Finder and keep both devices on the same network as your Mac. Check both entries in Sideloadly before the week ends. If refresh fails, reconnect by cable and sign the IPA again with the same account and bundle ID. Deleting Tidy can erase its history. [Apple account limits](https://developer.apple.com/help/account/basics/about-your-developer-account) · [Sideloadly help](https://sideloadly.io/)

## Using Tidy on iPad

- **Portrait** keeps a narrow navigation rail beside the main view. The space meter and artwork sit above Files and Photos. Scroll down for the last scan and Growth.
- **Landscape** puts storage at the left and the scan shortcuts at the right when there is room. In a large results window, scroll categories separately from files. Tap a file or photo to open the full-screen preview. Use **Done** to return.
- **Split View** uses the available window width. In a narrow window, navigation moves to the bottom. Use the horizontal filter row to find Folders, Duplicates and Selected.
- **Selection** starts with **Select** and the circles next to each item. Tap the selected count to check the full set before using Share or Remove. The lock controls protection.

## First scan

- **Overview** shows device storage. The figures come from the operating system and can differ from Settings. Drag horizontally across the illustration to change its angle.
- **Files → Choose folder** opens the system picker. Try a small folder containing copies first. Choose **Folders** to drill down or tap a file to preview it. Storage totals are logical sizes. Hidden files, links and packages are skipped. Cloud and external providers decide what can be opened and may download data. Use **Compare duplicates** to read files with matching sizes. Select several files to share them. Remove files in Apple's Files app.
- **Photos → Review Photos** lets you choose limited or full photo access. Start with a small selection. **Measure & compare** streams locally available originals, which can take time and battery. It does not request iCloud downloads. Sizes exclude secondary resources such as Live Photo motion and edits. Matching groups compare the byte count and SHA-256 of single-resource originals. Album membership and other library information may differ.
- **Protect** an item using the lock. Tap the lock again to unprotect it. **Select → Selected** lets you review your choices. Photo removal requires confirmation and can affect other devices using iCloud Photos. Check Photos → Recently Deleted for recovery where available. Keep at least one copy. Tidy never deletes anything during scanning.
- **Growth** compares measured scans of the same scope. File lists stay in memory. Reopen the folder after relaunch. History stores up to 60 totals per source type, dates, counts, scope names and hashed identifiers on device. **Clear history** removes these summaries. Protection choices use separate hashed identifiers.

iOS limits access to other apps and system folders. Tidy cannot clear other apps' private caches. No Apple Account is required inside Tidy.

## Build and verification

The public mobile workflow builds the arm64 device package with Apple's iOS SDK and runs a separate simulator build. To rebuild locally with full Xcode and iOS support, run `Mobile/build.sh` from the repository root. The result is `Mobile/Tidy.ipa`. The signing identity embedded by the build is ad hoc. Sideloadly supplies personal signing during installation.

Optional file check on Mac, before signing, with both release files in Downloads

```sh
cd ~/Downloads && shasum -a 256 -c Tidy.ipa.sha256
```

Expect `Tidy.ipa: OK`. Stop if the file does not match.
