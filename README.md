# Tidy for Mac, iPhone and iPad

| Device | Download | How to install |
| --- | --- | --- |
| Mac with Apple silicon · macOS 14+ | **[Tidy.dmg](https://github.com/manishjan1811/tidy-mac/releases/download/tidy-7.6/Tidy.dmg)** | [Drag to Applications](#install-tidy-on-your-mac) |
| iPhone · iOS 17+ and iPad · iPadOS 17+ | **[Tidy.ipa](https://github.com/manishjan1811/tidy-mac/releases/download/tidy-mobile-v1.1.0/Tidy.ipa)** | [Sign with Sideloadly on your computer](https://github.com/manishjan1811/tidy-mac/blob/mobile/Docs/Mobile-Install.md) |

Both files are public. The mobile testing build needs signing for each device before it can run. A free Apple Account requires refresh every seven days. [Mobile screenshots and source](https://github.com/manishjan1811/tidy-mac/tree/mobile) · [All releases](https://github.com/manishjan1811/tidy-mac/releases)

## Tidy 7.6 for Mac

Find large files, see which projects keep growing and preview items before deciding what to move to Trash. Scans run locally. No subscription is required.

**[Download Tidy.dmg](https://github.com/manishjan1811/tidy-mac/releases/download/tidy-7.6/Tidy.dmg)** · [Release page](https://github.com/manishjan1811/tidy-mac/releases/tag/tidy-7.6) · [Installation help](#installation-help) · [File review](#reviewing-a-duplicate)

## Check RAM and release memory

1. Open **All tools → RAM usage** or **Storage → RAM usage…** and click **Scan RAM**. You can also click **Scan RAM** directly in the Tidy menu bar menu. No storage scan is required.
2. Check the timestamp. RAM usage, pressure, compression, wired memory, cache, swap and application footprints are snapshots. The chart compares up to 30 manual readings. The optional RAM badge shows a dash until the first measurement in this session. Click **Scan again** to update the values. RAM has no repeating timer. Network traffic still uses one-second samples.
3. Search by application name or exact PID. Tidy lists readable user apps and menu bar items. For other processes, use **Activity Monitor**. The list shows the main process footprint only. A high number alone is not a reason to close an app. See [Apple’s memory guide](https://support.apple.com/guide/activity-monitor/view-memory-usage-actmntr1004/mac).
4. **Release Tidy RAM…** unloads the current in-memory index and cached artwork after confirmation. The saved scan stays on disk. Opening results restores it. Pending work, a selection, duplicate results, a preview or missing saved data can block release. The automatic idle-release option remains separate from manual RAM scans. It applies to eligible hidden overview screens after 90 seconds.
5. To close an eligible app, save work and choose **Quit…**. If the app is unresponsive, **Force Quit…** requests an immediate exit and can discard unsaved work. Review the app name, PID and path, then confirm the individual action. Tidy checks ownership, start time, location and app identity again. It never escalates automatically. [Apple’s Force Quit guidance](https://support.apple.com/en-us/102586)
6. Finder, Tidy, system components, nested helpers and unverified or changed processes stay protected. The row or status explains the block. If the app was active at scan time, switch to Tidy and rescan. Some apps can be restarted automatically by macOS or their parent. Closing an app does not guarantee a specific amount of free RAM.

## Menu bar and network speed

1. Open **Tidy → Settings… → Menu Bar** (⌘,). Enable **Start Tidy at login** to run the meters in the background after you sign in to your Mac. If macOS requests approval, open **System Settings → General → Login Items & Extensions** and review Tidy Login. The switch is off on new installs. Turn it off in Tidy before uninstalling or rolling back to a version without it.
2. Choose **Free space on this Mac**, **Last RAM scan**, **Download** and **Upload** independently. The storage badge follows the startup data volume, even during folder and external scans. It updates about once a minute and turns amber below your warning threshold. A previous 7.3 network switch sets both directions on the first upgrade.
3. **↓** shows incoming traffic and **↑** outgoing traffic. Each badge has a fixed width and shows bytes per second with short units. Each changes from KB to MB at 1,000,000 bytes per second independently. The **Chart units** selector controls detailed charts only. A dash means there is no current sample. Zero means a measured idle interval.
4. Open **All tools → Network speed** (or **Storage → Network speed…**) to see the interface, separate scales, recent peaks and up to 60 chart samples. A file scan and Full Disk Access are unnecessary. Live sampling reads one active interface's 64-bit byte counters about once a second. Rates include local network traffic and overhead. A quiet network can show zero. Switching connections or waking the Mac resets the baseline.
5. For a separate estimate of internet capacity, click **Run test…** and review the confirmation. The built-in macOS networkQuality test sends and receives data, which can affect other apps or use a mobile allowance. It runs on demand only. Cancel from this panel.
6. Keep Tidy running to keep the menu item. When all four readings are off, the item disappears. Reopen the app from Applications to restore it. If the bar is crowded, look under the hidden items chevron. On supported macOS versions, Command-drag the Tidy reading to position it.

A normal launch from Applications opens Tidy. At login, choose **Open Tidy** from its menu to see the main window. **Quit Tidy** ends monitoring for this session. The login item does not restart a running app or relaunch after a manual quit until the next login.

## Install Tidy on your Mac

You can do this in Finder. No Terminal, Xcode or Blender is needed.

**Check your Mac first.** Click the Apple menu  → **About This Mac**. This build requires an **Apple silicon** chip (Apple M series) and **macOS 14 Sonoma or later**. Intel Macs are unsupported.

**Already have Tidy?** In Finder, select your installed app and press **⌘I** (Get Info). If the version is **7.6**, you can [skip to setup](#4-choose-what-tidy-can-read). For older versions, [update your existing copy](#updating-an-older-copy).

### 1. Download the installer

1. Choose the Mac download above. Public downloads do not require a GitHub account.
2. Click **[Download Tidy.dmg](https://github.com/manishjan1811/tidy-mac/releases/download/tidy-7.6/Tidy.dmg)**. On the release page, the same file is under **Assets**. The source code ZIP and the checksum file are for developers and verification.
3. Open **Finder → Downloads** and double-click **Tidy.dmg**. Wait for the **Tidy 7.6** window. If only a disk appears, click **Tidy 7.6** under **Locations** in Finder.

### 2. Drag Tidy into Applications

Press and hold the **Tidy icon on the left**, move it onto the **blue Applications folder on the right**, then release. Wait for the copy to finish. If macOS requests administrator approval, use the macOS prompt.

<img src="Docs/Install/installer.png" alt="Tidy disk image in Finder. An arrow leads from the purple Tidy icon on the left to the blue Applications folder on the right." width="680">

### 3. Eject the disk and open your installed app

1. In the Finder sidebar, click the eject symbol **⏏** beside **Tidy 7.6**. Your installed app stays on your Mac.
2. In Finder press **⇧⌘A** (Shift + Command + A) to open Applications. Double-click **Tidy** there. On later visits you can press **⌘Space**, type **Tidy** and press Return.
3. If you see a security warning, pause and read [macOS verification warnings](#macos-verification-warnings). This build is signed locally and has no Apple notarization.

### 4. Choose what Tidy can read

On **Set up Tidy**, choose **Continue for now** to start with current access. To return later, open Tidy and choose **Storage → Permissions & Full Disk Access…** from the menu bar at the top of the screen.

<img src="Docs/Install/setup.png" alt="Tidy setup showing Open Settings for Full Disk Access, Check for Files and Folders, Enable for low-space alerts and Continue for now." width="560">

- **Full Disk Access** is optional and broad. It can allow access to private data including Mail and Messages. Only enable it if you trust this copy and want to include protected folders. [Apple explains what access allows](https://support.apple.com/en-us/149699).
- **Files & Folders** → **Check** tests Desktop, Documents and Downloads. Approve only the locations you want to scan.
- **Low-space alerts** → **Enable** turns on optional warnings. Allow notifications in macOS if prompted.

**To enable Full Disk Access**, click **Open Settings**. In **System Settings → Privacy & Security → Full Disk Access**, turn on **Tidy**. If missing, use **+** and select the app you copied to Applications. **Show in Finder** in Tidy identifies the correct copy. Authenticate in macOS and choose **Quit & Reopen**. If necessary, quit Tidy with **⌘Q** and open the installed copy again. Recheck access in Tidy. **Checked locations readable** means the tested folders were accessible. The actual permission switch is in System Settings.

### 5. Run your first scan

1. Choose **Mac overview**. Leave **Mac • Data** selected for your startup data volume, or use **Scan location** to choose a smaller folder first.
2. Click the round **Scan** button at the bottom. Scanning does not delete files.
3. When the scan finishes, explore **Storage map**, **Files** or **Growth**. If you already see **Results**, click it to reopen saved results. Press **⌘R** to refresh or **⇧⌘R** for a full scan after granting new access.
4. Click a file and press **Space** to preview supported photos, videos, audio and documents. Press **Space** again to close the preview. Check the full path and any **Keep** or **Protected** labels before moving anything. Tidy asks for confirmation and never empties Trash.

<img src="Docs/Install/first-scan.png" alt="Mac overview with the Scan location menu at lower left and the round Scan button at the bottom." width="880">

*The installer screenshot shows the actual disk image. Setup and Mac overview use sample data in Tidy’s native interface. Your disk space and permission status will vary.*

## Installation help

### macOS verification warnings

This 7.6 build uses an ad hoc signature. Apple has not verified the publisher or notarized the app. A downloaded copy can be blocked on first open.

- If macOS only says it cannot verify the developer, first confirm you downloaded the file from this project's release and trust its source. If you decide to proceed, follow [Apple’s instructions for opening a trusted app](https://support.apple.com/en-us/102445) under **System Settings → Privacy & Security → Open Anyway**, if offered.
- If macOS reports damage or malware, the checksum differs, or you are unsure of the source, stop. Do not disable Mac security features. For a managed Mac, ask your administrator.

### Updating an older copy

Finish active work and quit Tidy with **⌘Q**. In Finder, locate the folder containing your old app. For earlier personal installs press **⇧⌘G**, enter `~/Applications` and press Return. Drag Tidy from the disk image into **that same folder**. Choose **Replace** only after checking the destination. Keep one installed copy so that permissions apply to the app you open. Eject the disk, reopen that copy and check access again. Saved scans are stored separately from the app.

### Common questions

| What you see | What to do |
|---|---|
| GitHub shows 404 or asks you to sign in | Make sure the address starts with github.com/manishjan1811/tidy-mac. Open the [release page](https://github.com/manishjan1811/tidy-mac/releases/tag/tidy-7.6) and expand **Assets**. |
| A folder full of code | Download **Tidy.dmg** from Assets. You can leave the code folder alone. |
| The installer appears every time | Eject the disk and open the copy in Applications. After a successful launch you can remove the downloaded DMG. |
| A scan still shows restricted locations | Check **Protection → Scan coverage**. A saved scan can show old gaps. Run a fresh full scan after changing access. Some system locations remain restricted. |
| Move to Trash is unavailable | Review the item's details and protection status. Full Disk Access does not remove Tidy's safety checks. |

<details>
<summary>Optional download integrity check</summary>

Download both **Tidy.dmg** and **Tidy.dmg.sha256** from the same release into Downloads. In Terminal, run the following command with the original filenames.

```sh
cd ~/Downloads && shasum -a 256 -c Tidy.dmg.sha256
```

Expect `Tidy.dmg: OK`. A match checks file integrity. It does not verify the publisher.

</details>

---

## Detailed user and developer reference

[Permissions](#permissions) · [Navigation](#start-here) · [Incremental refresh](#incremental-refresh) · [Preview](#space-preview) · [Review safeguards](#review-safeguards) · [Build and test](#build-and-test)


## Scan coverage · Classification and review

Open **Protection → Scan coverage** or search **Scan coverage** in All tools. The access indicator checks current readability of protected folders. It cannot read the macOS Full Disk Access switch directly. Use **Recheck access** for a fresh probe, or **Permissions…** for folder checks and the System Settings shortcut. The time beside the scope belongs to the saved scan, so earlier gaps can remain visible after changing permissions.

Select any category to see its entries. Use **All categories** to return. The default exceptions list includes unreadable entries and volume boundaries. Category counts describe indexed entries, including the scan root. Children of unreadable directories cannot be counted. Directory and file sizes overlap and cannot be added together to calculate recoverable space.

| Outcome | Meaning and next step |
|---|---|
| Scanned | Metadata was indexed. No judgement about deletion safety is implied. |
| System protected | The entry had an access denial and a matched system or service directory with restrictive permission bits. Leave the directory in place. |
| Restricted | The owner or macOS prevented access. The available evidence cannot identify a specific user action. |
| Check permissions | Review access in a user location. Compare Finder sharing and permissions with Tidy’s current probe before changing anything. |
| Online only | A cloud placeholder. Tidy never downloads content to calculate coverage. |
| Virtual location | A virtual mount confirmed by the local mount table. A directory called home alone is insufficient evidence. |
| Separate volume | Outside the selected volume. Use the scan location menu to inspect it separately. |
| Changed during scan | Missing, replaced or stale entry. Retry when activity settles. |
| Scan issue | Unclassified read failure. Check the raw errno in Technical details. |
| Partial coverage | A parent contains skipped descendants. Review the measured subtotal and per-category counts in the inspector. |
| Symbolic link | Tidy lists the link without following it. |

**To review** counts permission checks, changed paths and scan issues. The dashboard keeps known system restrictions, ambiguous denials, partial parents, placeholders, links and other mounts visible separately. **How to read these results** provides the recorded raw count. Historical readings retain their original codes so comparison history is not rewritten.

The scanner retries selected transient metadata and directory operations once, without automatic retries for permission denials. It never accepts a replacement inode as the original directory. **Retry unreadable** adds unresolved paths to normal journal reconciliation, even without a file-change event. It skips confirmed system and virtual locations. Other file changes are reconciled in the same operation. When incremental scans are disabled or the change journal cannot be reused, a full scan may be necessary. Use a full scan after a major permission change. Cancelling retains the last completed result.

**Folder details** includes the technical reason and a local breakdown of skipped descendants. Click a category to inspect matching entries within that folder. A folder with only online-only gaps needs no further permission to identify its placeholders. A dash with **Not counted** means the contents are unknown, while an accessible empty folder can genuinely show zero.

Run ./coverage-check.sh to validate the current user’s saved Mac index read-only. This optional test prints aggregate counts and uses no file contents. The regular test suite and the coverage scene fixture use generated data.


## Launch and manual review

The initial scene and pointer response are independent of reading the last index. History and the weekly report load on a worker queue. The menu bar uses the normal system Quit command. Quit stops previews, timers and scan callbacks. A confirmed move or index write is allowed to finish. A successful move displays a short status message and keeps its Activity receipt. Errors still require attention.

Open **Files → File explorer**. Click a file, press Space to check it, then use Move to Trash… or check several items and choose Review selection. A move is always manual. File age determines cleanup suggestions, not whether you can review a local file yourself. Tidy supports regular files you own in eligible home folders, inactive temp and cache paths, user logs and eligible local external drives. Close the application using an item before moving it. Recent data can include unsaved work. Tidy checks open handles and the on-disk identity before an explicitly confirmed move. A successful check cannot discover every future project dependency.

A user-added rule is reversible under **All tools → Protection**. A disabled action can also mean a cloud path, project marker, package, locked file, system area, hard link, incomplete scan, changed identity or retained duplicate. Inspect the reason before acting. The app does not bypass macOS permissions.

## Rendering

The desktop is a Blender composition of a tapered pink monitor, pedestal, hinged wiper, hollow jar, decorated biscuit tokens and a cable with individual bulbs. Each other module uses a coloured well, inset pearl symbol and continuous curved clear face. A single offline grade applies to every viewpoint. The editable model is in Art/Tidy Studio.blend. Art/desk.py and Art/optics.py define the two rigs. Art/Finish.swift applies the final grade during packing.

Motion textures are prepared at build time. The signed app includes the original WebP views plus losslessly packed sRGB, premultiplied GPU upload data. The previous-row transform is reversible and the packer verifies every buffer before signing. On demand the app reads only the needed angles into a bounded Metal cache. A missing or invalid texture falls back to the original WebP. The desktop uses 832 px motion views and a 1280 px poster. Other symbols have 704 px motion views and 1024 px posters. No image-generation service or runtime Blender dependency is used.



## Phase 3 · Artwork, motion and manual cleanup

Choose **Tidy → Settings → Appearance → Pointer motion**. Automatic follows the active display up to 120 Hz on power, with a 60 Hz ceiling on battery. Economy limits motion to 60 Hz and runs fewer particles. Smooth permits up to 120 Hz on battery. Low Power Mode, Reduce Motion, high temperatures, scanning, inactive and hidden windows pause decorative motion. The background rests after approximately 3 seconds of inactivity in Economy or on battery in Automatic, and 9 seconds otherwise. The pointer renderer shuts down once the pose settles. These limits do not guarantee displayed frame rates.

The original ten editable Blender scenes and the eight 9 × 7 viewpoint grids ship as offline renders. Use **Art/render.sh** followed by **Art/pack.sh** in a separate build directory. Set TIDY_RENDER_METAL=1 to use Blender Cycles on compatible Metal devices. Tidy never launches Blender. See [Phase 3 checks and measurements](Phase-3.md).

### Move a whole folder

In File explorer, select a folder and choose **Move to Trash…** or open it and choose **Move this folder to Trash…**. This also works when the folder itself was selected as the scan location. In **Growth → Processes**, choose **Review folder** to scan a tracked workspace before deciding. Use **Review selection** to inspect multiple checked items. A folder includes all descendants regardless of filters. Close the owning application first.

Manual moves can include eligible local subfolders in your home, user caches, private temp, shared temp and writable local external volumes. The app keeps system areas, home and drive roots, special user folder roots, temp and cache containers, Apple caches, app bundles, recognised projects and synced content protected. It rechecks ownership, identities, hierarchy, missing data, timestamps and observed open paths. A busy item or an unavailable process listing blocks the move. The current-user process sample can miss other users, short-lived programs and unopened project references. A quiet folder can still contain the only copy of an important file. Check the path and backup before confirming. Tidy does not automatically remove files or empty Trash.


## Phase 2 · File review and appearance

Choose **Tidy → Settings… → Appearance** (⌘,) to switch between **Light review (6.1)** and **Classic (6.0)**. The gear in All tools opens the same window. This preference changes report layouts immediately and persists across launches. The eight intro, scanning and summary screens keep their module colours. Both layouts use the same scan data and safeguards.

- **Unprotect** — Open All tools (⌘K), find Protection and use Unprotect beside the exact rule. If protection comes from a parent or child, open Manage protection and review the overlapping location. Unprotect removes the Tidy rule only. Other safety checks still apply.
- **Select** — In File explorer, click checkboxes, ⌘-click individual rows or Shift-click a range on the current page. A selected parent includes its descendants once. Select page is limited to the displayed page in the light layout. Review selection lists paths across the current scan, including other pages and filters. Cancel leaves files in place.
- **Inspect** — Focus a row, press Space to preview a resident file, ↑ or ↓ to change files, Esc to close, Return for full details. Double-click folders to enter. In Light review, expand a folder in place with its chevron. After 80 immediate children or four inline levels, use Explore to open the full paged list.
- **Move a folder** — Select the folder or open it in File explorer. Right-click → Move to Trash… or use Review selection → Move to Trash… and confirm. System and container roots stay protected. Moving a folder includes its contents. Review app references and backups first. Moving several items is sequential. Tidy stops on failure and reports how many succeeded. Use Finder → Trash → Put Back where available.
- **Safety** — Tidy rechecks eligible local subfolders in Downloads, Movies, Music, Pictures, Documents and Desktop. It blocks protected paths, recognised synced or packaged content, known projects, hard links, symbolic links, incomplete trees, unavailable entries, compared copies within folders and changed contents. A manual folder review has no blanket age cutoff. Build suggestions still have separate age rules. Detection cannot establish whether every app depends on a path.
- **Comparison** — Opt in under Exact duplicates. Search groups by filename or path and filter by media, archives or selection. Select suggested extras, oldest or newest eligible extras per group. The reference stays locked. A byte match does not prove a file is disposable.
- **Tools** — The light layout provides a category list, scope bar and pinned actions. File queries support sort direction, kinds, allocated-size thresholds and modified-age filters. Other tools keep their dedicated controls, including process evidence, growth windows, scan history, coverage and read-only snapshots. Star a tool to move it to the top of the gallery.


## Phase 1 · Scan and results

Mac overview, Cleanup, Protection, Growth, Applications, Files, Storage map and Cloud files now share one index. **Scan** creates the first measurement. **Results** or **Explore** opens the current summary without starting more work. Use **Update changes** for an incremental refresh and **… → Full scan** to scan from scratch. The scope control starts a scan for the chosen folder or volume. The info button shows scan time, reuse and coverage. A dot on a module means the index can supply results. A dot does not guarantee complete coverage.

Pause waits at worker checkpoints. Resume continues that job. Stop asks whether to discard it and keeps the prior completed index. Retry begins a new attempt. The arc is indeterminate during traversal and measures the current pass during indexing or analysis. Growth uses Mac data history, even while viewing a smaller location. Protection shows access gaps and workspace safeguards. Cloud data is limited to local metadata. Exact duplicates still require a separate file comparison.

### Rebuild the release archive

For maintainers, run `./make-dmg.sh` from a clean checkout on a Mac with Command Line Tools and an interactive Finder session. Allow Finder automation for the layout if prompted. Eject any existing Tidy installer first. The script packages the verified release ZIP, checks the bundle version and signature, mounts the compressed DMG, tests a copy, compares its contents and writes `Tidy.dmg` and `Tidy.dmg.sha256`. Upload both files as release assets. Rebuilding the disk image can change its checksum. This script does not notarize the app.

Use `./assemble-release.sh` after checking out this branch to reconstruct the signed Tidy.zip from the Release directory. The script verifies SHA-256 before writing the final archive. The larger file is stored in parts to stay within Git hosting limits. The editable Blender source and Art/Motion.zip are sufficient for a fresh local build using ./build.sh. See [Phase 4 checks](Phase-4.md) for the measurement method.

### Restore 7.5

For a Git checkout with the `tidy-7.5` tag and a personal install at `~/Applications/Tidy.app` only. The script does not replace an app in `/Applications`. Finish active work, then run `./rollback.sh` in this folder. It checks the tagged ZIP checksum and signature, requests a normal quit of the installed Tidy, switches a clean checkout to the baseline tag and reopens the prior app. Uncommitted changes stop the rollback. The Phase 1 branch remains available. Saved scans live outside the checkout. macOS may prompt again for permissions after changing builds. Run `./rollback.sh --check` for verification without switching versions. To use only the earlier visual layout, switch Appearance instead.


### Reviewing a duplicate

Open **Files → Exact duplicates** or **All tools → Duplicates**. Choose **Any size** to include files below the default 1 MB, then **Compare files**. This opt-in step reads eligible local file contents. It skips empty files. A missing match does not prove that a file is unique.

- **Keep this copy** locks a reference for the current scan. Tidy picks the earliest modification time and uses the path to break ties. Use **Protect** to keep a specific location across scans.
- **Can move to Trash** marks eligible byte matches with a familiar extra-copy name in the same folder, such as `Lake copy.mov` or `Lake (2).mov`. Review app links and companion files. Tidy cannot know which paths a project depends on.
- **Review first** calls out different names, folders or extensions, possible extra metadata or companion files. Files without a verified match also need review.
- **Protected** explains why a move is blocked. If either copy changed, refresh the scan and run the comparison again.

Press **Space** on a focused file to preview it. Choose **Review…** or **ⓘ** to inspect the path, the retained copy and the reason. **Move to Trash…** asks for confirmation, then compares both files again. Finder can restore trashed items while available. Tidy never empties Trash. Run `./scene-check.sh copySafety compact` to exercise these states using generated files.

Open the installed copy of Tidy in Applications. This is a native macOS SwiftUI and AppKit build for Apple silicon. It runs locally, uses the existing C metadata scanner and has no subscription. The separate HTML study in Design 02 remains a visual reference with example data.

## Permissions

The access sheet has no pending edits. Starting with 7.2.1, it allows the standard macOS quit request through to Tidy’s existing shutdown handler. Other sheets keep their normal policy. The handler still waits for a confirmed file move or index save. Run ./access-quit-test.sh to test an external quit Apple event with the permissions presenter open. Run ./restart-check.sh to test the separate in-app helper. Both tests use isolated application identifiers and require no change to Full Disk Access.

On a first launch without readable protected folders, **Set up Tidy** offers disk access, folder checks and low-space notifications. A version change alone no longer opens the sheet. Returning users with limited or uncertain access can open the dismissible Review access notice on Mac overview. Return to the same sheet from **Storage → Permissions & Full Disk Access** or **All tools → Monitoring → Permissions**. A local directory check opens and closes protected folder handles without listing messages or opening files. It reports whether those locations are readable. System Settings shows the actual Full Disk Access switch.

1. Click **Open Settings**. Select the installed Tidy in Privacy & Security → Full Disk Access. If it is missing, use **Show Tidy in Finder** and add that app in System Settings. macOS controls approval and authentication. [Apple explains the scope of Full Disk Access](https://support.apple.com/en-us/149699).
2. Choose **Quit & Reopen** in the macOS dialog. The Tidy access sheet permits that request. If you chose Later in System Settings, the restart button in Tidy is still available. If macOS already restarted Tidy, the new session rechecks access itself. The old process exits before the replacement is opened. A new full scan after changing access can pick up previously skipped folders. Saved scans retain their previous coverage. You can also continue with current access and use **⇧⌘R** later.
3. **Check** in Files & Folders tests Desktop, Documents and Downloads. Drives and network shares are checked when selected. **Enable** under Low-space alerts is optional. If blocked, allow notifications for Tidy in macOS and enable alerts in Monitoring.
4. **Protection → Scan coverage** shows remaining gaps. Read failures may still occur. The optional Terminal event recorder has its own approval requirements.

## Start here

On the eight illustrated screens, **⌘Return** activates the centre button. It shows Scan when a location needs measuring, Results or Explore when you can continue, and Stop during a foreground scan. Opening is disabled while the saved index loads. The lower arc is clickable below the coloured panel. Resize from the bottom of the coloured window, to either side of the button. Compact windows, full screen and windows near the Dock keep the button inside so it stays reachable. Cleanup uses green and Protection uses rose. Always check the file’s review status before taking action.

Click **Scan** in Mac overview for the writable Mac volume, or use the location menus to select a folder or another mounted drive. Click **Results** to reopen the current scan. The window preserves the scan location, completion time, read errors, navigation and drill-down tools. Use **⌘K** for All tools, **⌘O** to pick a folder, **⌘R** to scan again, **⌘[** to go back and **⌘L** for the review list.

| Main screen | Where it leads |
|---|---|
| Mac overview | Capacity, scan results, folder explorer, largest locations, categories and project growth |
| Cleanup | Cache, temp, logs, AI data, developer files, Trash and older review candidates |
| Protection | User-protected paths, active workspaces and coverage checks. This does not include malware detection or change Finder permissions. |
| Growth | Time windows, pins, app and project growth, temp folder families, ownership evidence and live process monitoring |
| Applications | Installed bundles, support folders, shared containers and possible leftovers. Shared data remains separate. |
| Files | Large files, exact duplicate checks, editing outputs and hidden-file browsing |
| Storage map | Interactive tiles and radial view with per-folder navigation, users, file types and snapshots |
| Cloud files | Allocation under local Mobile Documents and CloudStorage locations, macOS dataless flags and known sync-related history. No cloud login or remote quota query. |
| All tools | Search all 32 tools by name, use or module. Cards show available measurements from the open scan and indicate when a scan is needed. |
| Activity | Current Mac capacity, repeat growth, coverage, history, weekly reports, notifications, monitoring and up to 200 new Trash receipts |

## Tools and activity

Press **⌘K** to open All tools. The search field filters the cards. Return opens the first matching tool. With a scan open, the timestamp links to Saved scans and the gap count leads to skipped locations. Card totals reflect the current scope and may be incomplete where access was limited. Opening the gallery does not start a scan.

Activity shows free and used space for Mac Data, even when the open scan covers a different location. The growth summary uses the current comparison period. A repeat path has a positive net change and at least two increases of 1 MB or more between consecutive complete readings. Open a row to inspect its history. Nested paths overlap, so adding their sizes can double-count files.

## Incremental refresh

For a scheduled update starting from disk, Tidy loads and validates a private snapshot and builds categories only for the final index. Large unchanged subtrees are copied in bounded batches. Old anonymous memory pages become reclaimable after their last consumer. The active Explorer index stays immutable. Scan intervals, journal validation, hard-link reconciliation, cancellation and fallback rules are unchanged. A busy scan can still reach a full core for short bursts.

Use **⌘R** to update the selected scan. **Saved scans → Update changes** also works after a restart. The button on the scan report and the circular arrow on the module page use the same engine. Use **⇧⌘R** for a fresh full scan. In **All tools → Monitoring**, change the incremental setting or the scheduled measurement interval. Incremental refresh is on by default. The existing schedule and Low Power Mode preferences are preserved.

A full scan establishes a baseline with a journal identifier and event position captured before the scan. This is needed once for a new location and for indexes from 5.1. Refresh asks the macOS per-volume journal for events since that position. It rechecks affected items and parent metadata, enumerates affected directory listings where needed, and walks new, renamed or coalesced subtrees. It avoids walking unchanged subtrees on disk. Multiple events for the same path are combined. Hard-linked files with affected identities are reconciled across branches. Internal arrays and derived totals can still be processed in memory. There is no extra always-on helper.

**Saved scans → Last check** shows the engine’s elapsed time, visit count and reused rows. Checked entries include changed items, their ancestors and direct listing work. They do not count every filesystem call or deleted name. Reused rows were carried from the earlier index. Elapsed time excludes saved-index loading, UI refresh, postprocessing and writing the cache. A no-change check skips rebuilding the file index. A separate history entry can still be recorded, and the original file index keeps its previous timestamp.

The app saves the compressed baseline plus one cumulative changes file per slot, with references to unchanged rows. A failed or cancelled merge leaves the previous index in memory. If an interrupted save is inconsistent, the loader rejects it. Clearing saved indexes also clears these changes files. The index and history remain local. Keep saved scans enabled for reuse after quitting.

Some locations, particularly network volumes, lack a usable journal. Manual updates may fall back to a full scan for a missing checkpoint, reset journal, dropped events or incomplete reconciliation. If the original folder or volume identity changed, reselect it or explicitly request a full scan. Scheduled updates can defer when the journal is unavailable instead of repeatedly doing an expensive full scan. If the open file view would be disrupted, the newer scheduled results are available from Saved scans. Use a full scan after changing permissions or when verifying an important total. Read errors indicate incomplete coverage and an ongoing write can be reflected at the next check.

## Resume files without scanning

Tidy automatically restores the last completed foreground location on launch, if available. Open **Saved scans** (⌘J) for the last Mac index and the most recent folder or external drive. Each slot offers results, largest files, Explorer, Update changes and Full scan. Press ⌘R to refresh the current location. Only one snapshot per slot is kept. A background measurement can refresh the saved Mac index while leaving the foreground view alone.

The header distinguishes the time of the saved scan from live volume capacity. New, moved or changed files may differ. If the original drive is offline, the root identity changed or a saved file is incomplete, choose the location again. Full developer-cache moves require a fresh scan.

The private Last scans folder in ~/Library/Application Support/Tidy Native holds gzip-compressed names, paths, ownership, timestamps, sizes, identifiers and classification metadata. No file contents, thumbnails or media previews are cached here. The metadata can itself be sensitive. Switch off remembering in Saved scans to stop saving and loading. **Clear saved indexes** removes the saved metadata after confirmation. It preserves your files, open view, weekly reports, protected paths and review list.

## Space preview

Single-click a file name in Explorer, Largest files or another result list. Press **Space** or use the eye icon for a large Quick Look window. Use **↑ / ↓** to move between files. **Space** or **Esc** closes the window. **Return**, double-click or the information button opens details. A single click still opens folders. Spaces in search fields remain ordinary text.

Quick Look decides how to display each format. Unsupported formats can show a generic icon. The live file must still match the scan and be accessible locally. Online-only files, symlinks and invalid items are skipped. The inline inspector preview remains available. No file is moved by previewing it.

## Graphics and power

Tidy’s new [app icon](Design%2002/Brand/Tidy.png) combines a cleaning blade, a T and a check. The same mark is modelled into all 63 Mac overview angles. The folder and magnifier remain in place.

The active Mac overview has softly moving pink and violet lighting and sparse snow. The button glow also moves on other illustrated pages. To keep pointer tilt while disabling these effects, turn off **All tools → Monitoring → Animate button glow, overview lighting and snow**. Inactive and obscured windows, Low Power Mode, Reduce Motion, high contrast, reduced transparency, high thermal load and scans suspend the new effects. Ambient layers can move while the pointer rests. The Phase 4 measurements predate this feature.

Move the pointer across **Mac overview**, **Cleanup**, **Protection**, **Growth**, **Applications**, **Files**, **Storage map** or **Cloud files**. Each uses 63 views of its Blender model, including a central still. Metal blends up to four neighbouring angles as you move. If Metal is unavailable, Tidy falls back to discrete views. The camera-relative pitch and yaw change the perspective, shadows and reflections. After a short entrance the image follows the pointer, holds the last angle and eases back to centre on exit. Turn this off with **All tools → Monitoring → Animate section entrances and follow the pointer**. All tools and Activity use static miniatures. Custom vector icons share the colours and shapes of their sections.

Tracking is local to the active Tidy window. No global monitor, motion daemon or always-running display link is required. The motion layer coalesces movements, follows the screen refresh rate up to 120 Hz while moving and limits its decoded viewpoint cache to nine entries or 18 MiB. After two seconds of rest, Tidy keeps at most two cached poses. Posters and small card images load on demand in a separate evictable cache with a 10 MiB cost target. These limits cover image caches only. Decorative playback pauses while scanning, restoring results, in an inactive or hidden window, with Reduce Motion, in Low Power Mode or under high thermal load. The setting for scheduled scans remains separate.

The editable [Blender project](Art/Tidy%20Studio.blend) contains ten separate scenes with the cameras, lights, geometry and procedural materials. Switch scenes with the top scene selector. Use Render Image for the Cycles result. The native app contains only the rendered assets. Blender is not required at runtime. The source models live in [studio.py](Art/studio.py), with viewpoint sampling in [poses.py](Art/poses.py).

## Review safeguards

- Click the bookmark to save a path. Protection excludes overlapping ancestors and descendants from review and in-app moves. The list stores paths, so inspect again after renames. It does not lock the file in other programs. Saved paths need to be present in a fresh scan for the inspector.
- Use the information button for identity, ownership, file size, allocated blocks, last modification, coverage, available growth and process context. In the inspector, press Space or click Quick Look for eligible local files. Do not rely on a filename or a shared folder as proof of origin.
- Tidy performs no automatic file removal. The action in the inspector requires a separate confirmation and live eligibility checks. Folder moves are limited to eligible local folders and supported caches. No operation empties Trash. Activity can reveal a recorded Trash destination while available. Use Finder’s Put Back where supported.

## First-run migration and rollback

Tidy uses its own preferences and `~/Library/Application Support/Tidy Native`. The first launch imports local SpaceTrail and Tidy preview measurements by timestamp, weekly reports, folder evidence and selected settings. New Tidy history is independent. Quit the older app before running Tidy to prevent duplicate monitoring. The old app and its reports remain on disk as a fallback. To roll back, quit Tidy before opening SpaceTrail. Later Tidy measurements are not automatically backported.

After a rebuild, check the installed copy’s access again. In **Storage → Permissions & Full Disk Access** open the privacy panel and grant access to the installed Tidy only if needed. Quit and reopen the app after a change. Restricted folders remain partial. The optional Terminal diagnostic has separate requirements.

## Processes • Temporary projects

- Open **Growth → Processes**. Tidy watches your own folders directly under `/private/tmp` with the selected name prefix. It starts with **mj-pico**. Enter a different prefix without a wildcard and press **Watch**, or choose **Processes** from an expanded Temp patterns row in Growth.
- With sampling enabled, the app asks macOS lsof for open files and working directories for your account every 30 seconds under normal power, roughly every two minutes in Low Power Mode, and when the watched folder list changes. Matching entries show the process name, PID and parent chain captured at that time. A writable handle is not proof that a write occurred. A process can exit between samples. An unobserved folder is not necessarily safe. Use **Pause sampling** to stop this feature.
- **Match Codex** locally checks Codex rollout records for tool calls with matching paths within three minutes of folder birth. It ignores chat text and command output when matching. New folders observed while monitoring are rechecked once against already linked sessions within 30 minutes of creation. An old folder can have project evidence without an original process ID. Matching is an inference. Commands can fail or mention more than one location.
- **Audit folders** refreshes sizes and modification times. **Review builds** requires a recent successful process sample, no observed current or recent use, no recent modification for 24 hours and an audit from the past hour. Recommendations cover only Next.js cache and dependencies with package manifests and lockfiles. Inspect these in Finder. Keep unique work. Never remove a complete temp project based on name or age.
- **Capture events** opens an optional diagnostic in Terminal. The bundled script runs Apple’s eslogger with sudo for create, rename and close events. Terminal requires Full Disk Access. Only enable this if you trust the tool and understand that system-wide event metadata flows through a local unprivileged filter before unrelated entries are discarded. Only the selected prefix for the signed-in user is retained. Stop with Control-C in Terminal. Pausing Tidy sampling does not stop Terminal. No daemon, password collection or automatic privilege elevation is installed.
- This diagnostic can identify a creator PID only for a matching, successfully decoded future folder creation. Modified closes and renames are labeled separately. Apple does not guarantee a stable eslogger schema. Missing permissions, short-lived folders, event suppression and unsupported formats can leave gaps. The built-in client does not have the Apple Endpoint Security entitlement. See [Apple’s entitlement documentation](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.endpoint-security.client).
- Under `~/Library/Application Support/Tidy Native`, audits.json and links.json keep the local summaries, session ID and workspace. process-hits.json keeps recent matching observations for up to seven days of running checks, capped at 35 per folder. trace-events.json stores up to 1,500 filtered diagnostic records. Records older than seven days are hidden and discarded on subsequent capture writes. Stopping monitoring does not erase local records. The app never stores raw commands or raw system event streams.

## Which app or project keeps growing?

1. Open **Growth**. Choose **Projects**, **Apps**, **Codex**, **Temp** or **Temp patterns**. Compare the previous scan, trailing 24 hours, seven days or 30 days. The dates above the list show the actual observed period. An initial reading is a baseline. Use **Measure Mac** before and after working on a project.
2. Choose **Repeat growth** to see folders that grew by at least 1 MB in multiple consecutive-scan comparisons. The smaller amount is the sum of all observed increases, including sub-MB changes. Net change is the ending size minus the starting size. A large folder with zero change is different from a small folder that grows repeatedly.
3. Click a row for the last 12 readings and interval changes. Reveal it in Finder or explore a matching path from the current scan. Pin a directory for future Mac measurements. Only measurements of the entire Mac Data location contribute to history, including incremental ones. Scanning a single folder or another drive replaces Explorer without changing the history.
4. Paths indicate where data accumulated. The app does not intercept process writes. Project markers include Git, common dependency manifests, editing project extensions and workspace folder conventions. App data is identified by support, cache, container and tool locations. A shared library or synced folder can reflect several processes. Temp patterns group similarly named tracked folders in /private/tmp, so verify individual members before interpreting the pattern.
5. In **All tools → Monitoring**, set the automatic interval to 1, 3, 6, 12 or 24 hours, or choose manual only. The default is 3 hours while running. Leave Tidy running in the menu bar. Quitting or sleeping stops readings until the next opportunity. Automatic startup is independent of the scan schedule. The menu bar samples free space once per minute. Optional macOS alerts default to 20 GB and require approval through **Enable notifications**.
6. **Activity → Weekly report** opens the local calendar-week report. Tidy updates it on each completed Mac data scan. The private folder at `~/Library/Application Support/Tidy Native` contains paths and sizes in measurements.json and weekly text reports. History keeps up to 90 recent scans, then daily samples for about eight weeks. Weekly reports persist until you remove them. Folder pins and preferences are stored in user defaults. No file contents or duplicate hashes are stored in the history.

Growth is sampled. Short-lived files between scans can be missed. History prioritizes the largest 500 project and app paths per group and up to 200 each for the other tracked groups. Scans usually skip tiny folders below 1 MB unless recognized or pinned. A missing comparison value is unknown, including when a location first enters the tracked list. Unreadable subtrees suppress growth calculations. Cloud changes and hard-link order can affect sizes. Nested paths overlap. History is independent of the live Explorer snapshot.

## Advanced review

- **Storage map** uses tile area for allocated space. Click to drill down or choose List view.
- **Duplicates** is opt-in. For a Mac or home scan, it checks common personal folders. For other locations it checks the selected subtree. Choose a size threshold and Photos, Videos or All files. Checks group local user-owned files by length, use SHA-256, then compare the data bytes. Common packages, cloud flags, symlinks, hard links, Library, hidden files and empty files are excluded. The oldest modified member is protected in the result. Tags, sidecar files, resource forks and metadata may differ. A duplicate is not proof that either copy is expendable. Reverification runs before an eligible copy goes to Trash.
- **Editing files** lists render, proxy and export folders plus older, large videos whose paths look like outputs. These may be unique masters. **App leftovers** flags older support or cache folders with unmatched bundle identifiers. Helpers, plug-ins and relocated apps can produce false positives. Review these in Finder.
- **Developer** shows Docker virtual disks, npm caches, Xcode build data, pip caches, Python environments and other tooling. Docker usage requests a read-only summary from the local Docker Desktop socket if available. Tidy never prunes images, volumes or databases. The inspector offers a confirmation for eligible npm _cacache, pip caches and individual Xcode derived build directories. Close the tool first. Tree identity, ownership and content metadata are checked again before moving a cache folder. A failed check blocks the move.
- **Snapshots** lists local Time Machine and APFS records for mounted volumes using tmutil and diskutil. It cannot reliably assign exclusive disk usage to a snapshot. There is no snapshot removal.

## First scan

1. Open **Tidy.app**. Choose **Scan** for the writable startup volume, including Users, Applications, Library and private temporary folders. Other mounted drives are separate scans. Use **Scan location** for a folder, your home, system library, external volume or temporary directory. An individual scan replaces the open view and updates the matching saved slot.
2. Check **Scan coverage** first. Unreadable entries have unknown or partial sizes. The errors list includes paths the app couldn't open and directories on other devices. Cloud placeholders have a separate list. An inaccessible directory may hide many entries.
3. If necessary, click **Storage → Permissions & Full Disk Access** and add the exact Tidy.app you run under **System Settings → Privacy & Security → Full Disk Access**. Quit and reopen the app. Only grant this if you trust the build. It can expose sensitive information across accounts. Folder permissions, account isolation and system restrictions can still limit coverage. Do not disable macOS protections. [Apple’s access guide](https://support.apple.com/en-us/149699)
4. **Explorer** opens each folder and includes hidden names. Search a subtree by filename and press Return. Search in other views filters the listed names. Use the size filter, sort menu or page buttons. Click the information button to inspect the location, allocated space, file size, owner, date and advice. Right-click for parent, copy path or Finder. Use ⌘[ to go back and ⌘R to rescan.
5. **Users** compares accessible home folders with files grouped by owner across the scan. These are two ways to view the same data. **Categories** assigns each regular file one group using folder and extension rules. Click a group for individual files. **Codex & AI**, **Developer**, **Cache & temp** and **Trash** are overlapping location views. A Codex folder can include caches. Never sum these views.
6. **All tools → Cleanup ideas** starts with large cache, log and temporary locations for inspection. Individual candidates use age and size thresholds shown in the app. Modification age cannot establish current use. Review exports, backups and active builds first.
7. **Move to Trash** is available only after individual review and confirmation. It checks current ownership, file identity, device, size, modification time, links and location. A changed file requires a rescan. Manual file review uses the same approved location boundaries as folder review, including recent user temp files. Packages, Codex sessions, app assets, hidden locations and cloud items have additional restrictions. Other locations are Finder-only. Review the path even for eligible items. Third-party synchronization and active app use cannot always be detected.
8. Moving a file to Trash usually keeps it on disk. Use Finder to restore or empty Trash yourself, then rescan. There is no automatic removal, permanent erase or snapshot deletion in Tidy. Whole-folder moves have their own manual review rules above.

## What the numbers mean

- Units are decimal KB, MB, GB and TB. The capacity readout reports filesystem capacity and free space for the volume containing the selection. Used is capacity minus free. On APFS this can include space used by other volumes in the same container. Never add the capacity of shared volumes.
- The scan totals allocated regular-file bytes. Large sparse files and cloud placeholders can have much larger logical sizes. Hard links count physical allocation at the first encountered path. Other names can show zero allocated bytes. Symlinks are never followed in traversal. Filesystem metadata, inaccessible data, snapshots, purgeable space and clone sharing prevent exact reconciliation. The app neither measures nor promises reclaimable space.
- Apple's System Data or Other is a catch-all category. Explore Library, app data, developer files, caches, logs and private folders by path. Tidy's Other files group is its own classification. [Apple storage categories](https://support.apple.com/en-us/102624)
- The scanner uses macOS bulk metadata reads with a directory fallback, a compact in-memory tree and background work. The metadata scan does not open regular files to read their contents. Duplicate checks read file contents. Codex matching separately checks local rollout records, as described above. Local history and reports are described above. Access changes also affect this comparison.
- A scan is a point-in-time estimate while files can change. Limits are 12 million entries, 1 GB of filename storage and 500 levels. Scan smaller folders if a limit is hit. Cancellation is cooperative. Select another volume separately, including when reviewing Trash on external drives.


## Feature audit

The [5.8.1 audit](Audit/Feature-audit.md) lists tested functions, coverage limits, live refresh measurements and the release checks.

## Performance checks

The Phase 4 [measurement report](Performance/Phase-4.md) covers process CPU time, energy counters, wakeups, the saved scan and device-wide battery and GPU samples. Measurements are local. The release does not run a benchmark or write a performance log.

Use `./profile.sh` for the isolated optimized AppKit workload. The optional arguments are the version folder, number of active runs, idle duration and sweep duration in seconds. For the historical comparisons, use `./profile.sh 'Version 5.5'` or `./profile.sh 'Version 5.2'`. The 5.2 version had no pointer response. Use `./process-profile.sh` for a generated handle list. Use `./restore-profile.sh` only when a saved Mac index and matching cumulative changes file exist. It reads the local snapshot three times, checks its structure and prints aggregate results and checksums.

## Design and workflow

See [the Tidy design skill](skills/tidy-design/SKILL.md) for current design decisions, motion requirements and access checks.

## Build and test

Use a local copy on this Mac and the macOS Command Line Tools. Run `./journal-test.sh` for deterministic changes, `./journal-test.sh --live` for real FSEvents in a temporary directory, `./test.sh` for the engine fixture suite, `./scene-check.sh all` for offscreen native UI fixtures or `./scene-check.sh compact all` for the minimum window. Run `./scene-check.sh sweep cards scan home clean safety changes apps media lens cloud tools activity` to test pointer events in offscreen hosted views and `./scene-check.sh idle` to count pose work during 60 seconds each of rest and occlusion. Run `./build.sh` to build the app. The scripts unpack Art/Motion.zip locally. To regenerate the 3D frames, run Art/render.sh with Blender 5.3 and then Art/pack.sh with cwebp to populate Motion. The application does not require Blender at runtime.

Use `./restart-check.sh` for the independent old-process exit and reactivation test. Use `./scene-check.sh access` to render three permissions states. Set `TIDY_SIGNING_IDENTITY` to a valid code-signing identity when available and keep it consistent across updates. Without one, the app is locally ad hoc signed and is not notarized for distribution. If moving it, unpack Tidy.zip in a local folder outside iCloud, which can add Finder metadata to a signed bundle. A rebuilt copy can require new privacy grants. This release uses a dark interface.
