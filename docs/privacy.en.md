[Memora](../README.en.md) · [简体中文](privacy.md)

# Privacy and storage

Clipboard history, screenshots, search and OCR run locally. Memora does not automatically upload clips and collects no usage analytics. macOS manages Universal Clipboard separately.

## Website information and mixed content

Starting in 0.6.6, Memora reads titles supplied by the clipboard. Confirming a metadata request for one link lets the system contact that site. The destination, redirects or resource providers may receive URL parameters and your IP address. Avoid this command for private links. Titles, icons and companion images follow the record's storage scope and can appear in backups.

Since 0.6.7, original format can include a companion image. Internal drags share only a record identifier within Memora. In-memory drafts expire at the earliest explicit deadline among their sources. Switching to save all restarts retention for existing ordinary records and preserves explicit deadlines. Export a backup before downgrading. Older versions share storage capacity and may drop records or companion images.

## Update checks

Starting with 0.5.1, Memora requests the public GitHub release list, including prereleases, when you check manually or opt into automatic checks. Automatic checks are off by default. The fixed HTTPS request sends no clips, screenshots, search terms or device identifiers. GitHub receives normal request metadata such as your IP address. Downloads and release details open in your browser.

Memora stores your update preference, last successful check time, latest release information and skipped build locally. Turn off automatic checks to stop future background requests.

## App Lock and timed cleanup (0.6.4 and later)

App Lock is opt-in and uses [Mac authentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication). Memora receives no fingerprint or system password. The lock gates history and settings in the interface. Archive encryption, the system clipboard and other apps are separate. Turning the lock off also requires authentication. Recording and timers continue while locked.

**Preview masking is on by default.** Under **… → 隐私中心**, you can hide previews that may contain passwords, verification codes or keys. Images stay hidden during analysis. This changes what is visible, not what is stored, searchable or copied. Detection can miss sensitive data. Pause before copying private information.

Optional sensitive filtering checks newly copied external text. It can make mistakes and does not inspect images or past history. Skipping, filtering and timed clearing are independent. Clipboard timers run while the app is running and may be delayed during sleep. An old timer cannot clear a new copy.

Type filters affect new clips. Memora can read representations to identify a type. If you enable automatic clearing, it also applies to skipped, filtered or type-excluded copies.

## When Memora reads the clipboard

On first launch, the panel shows built-in samples. Recording starts only when you opt in. You can exclude apps under **设置 → 隐私中心** (Settings → Privacy Center). Memora estimates the source by checking the foreground app. Switching apps quickly can lead to mistakes. Adding an exclusion does not remove existing clips.

Memora skips some password managers and entries marked confidential or temporary. Passwords and verification codes copied from websites, chats or documents can still be captured. **Click the green dot to pause before copying sensitive information.**

Manual pauses last for the current run. Timed pauses store a local deadline and resume automatically, including after a restart.

Hidden drafts stay in memory. Saving a separate clip follows the storage scope. Dragging shares content with the drop target. Opening a link sends it to the default browser. The Copy button sends the edited result to the system clipboard. Saving a PNG creates a separate, unencrypted image at the chosen location. Clearing history leaves that file intact.

## Region capture

Starting with 0.5.0 build 9, Memora requests screen recording permission and opens the macOS region selector only when you invoke capture. Releasing the mouse copies the image to the system clipboard without creating a desktop file. When recording is paused or the foreground app is excluded, the image stays out of history and OCR. Exclusions rely on the foreground app and cannot mask other windows in a selection. Check the area before releasing the mouse.

## Automatic collection of Mac screenshots

This option is off by default. While enabled and recording, Memora watches for changes in the screenshot folder and checks new files for the system screenshot marker. Eligible images are copied into history for local text recognition. Memora reads saved files without taking a new screen capture. A manually chosen folder path is stored in local preferences.

App exclusions use the foreground app when the file event arrives. Delayed saves and switching windows can affect that estimate. Pause recording before taking sensitive screenshots and wait for the file to save before resuming. Deleting a clip leaves the original file intact. Deleting the file leaves its history copy in place.

## Image text

Memora uses Apple Vision on the Mac to recognize text and QR codes in recorded images. Memora does not open QR destinations automatically. The results are available for search and copying and stay in memory. The archive contains no separate OCR text. Memora processes images again when restoring the encrypted archive. Sensitive text in screenshots can appear in searches.

## Retention

| Storage scope | Regular clips | Unstarred pinned, Work and custom group clips | Favorites |
| --- | --- | --- | --- |
| Session only | Cleared on quit | Cleared on quit | Cleared on quit |
| Encrypted favorites only | Cleared on quit | Cleared on quit | No time limit |
| Encrypt all clips | Seven days by default, configurable from 1–3650 days or no age limit | No time limit | No time limit |

In session-only mode, clips, favorites and groups remain in memory. Switching to this mode removes the local archive after confirmation. Exported backups remain separate.

Memora saves history on this Mac by default. You can switch to favorites only in History settings. After switching, unstarred clips remain available until you quit. In favorites-only mode, unstarring a clip removes it from the archive. Group names and order are saved.

When saving all clips, Memora checks for expiration on restore, when opening the panel and about once per minute while running. Removing the last star, pin or group membership restarts the regular retention period and preserves the original copy time.

The default limits for unstarred history are 100 clips and 64 MiB. Since 0.6.7, favorites have a separate allowance of 500 clips and 256 MiB. A favorite stays starred if history cannot fit it. Choose 50, 100, 200 or 500 clips and 32, 64, 128 or 256 MiB. Estimated usage includes formatting and file paths and can differ from the encrypted file size. The oldest regular clips go first by default when either limit is reached. From 0.6.5, enabling promotion removes the least recently used regular clips first. Retention periods and explicit deadlines stay unchanged. Memora skips a new clip without changing history if it cannot fit after evicting every regular clip. Lowering limits may remove regular clips early. If protected clips exceed the limits, raise them before removing the last protection.

## Formatting and combined clips

Starting in 0.6.0, text clips can include RTF or HTML. Formatting may include links and information hidden in the preview. Memora does not render HTML. Choosing plain text affects output only. The original clip retains available formats. Edited and combined results go to the system clipboard as plain text. Use **合并后编辑** to review full paths and recognized image text before sharing.

## Clip expiration

An explicit clip deadline travels with the archive and backup and overrides the usual protection rules. Expiration leaves originals, separate backups and the system clipboard intact. If the app was closed or storage unavailable, cleanup happens on the next successful load. Older builds may ignore or discard deadlines.

## Search and clipboard (0.6.2 build 17 and later)

Search indexes and highlights stay in memory. App filtering uses the saved source name. Opening file details checks availability and size at the recorded paths. Favorites-only storage asks before removing even a single star.

Clearing the system clipboard stops sequential paste and keeps history, favorites, exported files and copies saved by other apps. A newer copy detected during confirmation is preserved. Undo at capacity asks before permanently removing older regular clips.

## Undo and backups (0.6.1 build 16 and later)

Single and batch deletions update the archive. The last manually deleted batch stays in memory for up to 30 seconds for undo. Another deletion, clearing all, changing storage scope successfully, restoring a backup or quitting ends the undo window. Expiration and storage cleanup cannot be undone.

Pins protect against eviction. Unstarred pins still disappear on quit in favorites-only mode. Notes, manual favorite ranks and pin information follow the clip's retention scope. Copying a clip excludes its note. Date filters use the latest copy time and local calendar days.

Export is an explicit save operation, regardless of storage scope. A favorites-only export includes all group names and order. The backup may contain hidden formatting, images, file paths and notes. It excludes the actual files, keychain key and app settings. Memora does not store the independent backup password. Keep the password and file safe. Restore requires decryption and confirmation, then follows the current storage scope. Clearing history leaves exported files intact.

The sequence queue holds clip IDs only for the current session. Trigger each step manually. Direct paste checks the app process but cannot distinguish different windows or fields in that app. Check the cursor before continuing.

## Archive and deletion

The AES-GCM encrypted archive lives at `~/Library/Application Support/Memora/history-v1.enc`. The login keychain holds the key. If the key is unavailable or authentication fails, Memora leaves the original archive untouched. UserDefaults stores preferences and app exclusions separately.

Version 0.6.0 reads 0.5.3 archives and keeps your previous storage setting. Older versions cannot read archives containing custom groups. Save important content separately before downgrading and avoid clearing or overwriting the archive in the older app.

Memora reads the keychain when opening or unlocking encrypted history and reuses the approved key during that run. If unlocking fails, recording pauses. Choose **解锁加密历史** (Unlock encrypted history) in History settings to retry. Automatic recording follows your startup preference. If a write fails, check disk space and choose **重新保存** (Retry save) before quitting.

- **Clear all records** to remove history, favorites, Work clips, custom groups and the archive. Changes during confirmation cancel the operation. Recording continues if it was enabled.
- Clearing history leaves the current system clipboard, backups and copies held by other apps intact.

Direct paste requires macOS permission. Memora sends ⌘V to the original app when you choose to paste. Until permission takes effect, the paste action leaves the system clipboard unchanged.
