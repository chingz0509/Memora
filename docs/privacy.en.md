[Memora](../README.en.md) · [简体中文](privacy.md)

# Privacy and storage

Clipboard history, screenshots, search and OCR run locally. Memora uploads no clips and collects no usage analytics. macOS manages Universal Clipboard separately.

## Update checks

Starting with 0.5.1, Memora requests the public GitHub release list, including prereleases, when you check manually or opt into automatic checks. Automatic checks are off by default. The fixed HTTPS request sends no clips, screenshots, search terms or device identifiers. GitHub receives normal request metadata such as your IP address. Downloads and release details open in your browser.

Memora stores your update preference, last successful check time, latest release information and skipped build locally. Turn off automatic checks to stop future background requests.

## When Memora reads the clipboard

On first launch, the panel shows built-in samples. Recording starts only when you opt in. You can exclude apps under **设置 → 隐私** (Settings → Privacy). Memora estimates the source by checking the foreground app. Switching apps quickly can lead to mistakes. Adding an exclusion does not remove existing clips.

Memora skips some password managers and entries marked confidential or temporary. Passwords and verification codes copied from websites, chats or documents can still be captured. **Click the green dot to pause before copying sensitive information.**

Timed pauses store a local deadline and resume automatically. To stay paused, cancel automatic resumption before the deadline. Silent launch only affects panel visibility.

Drafts are excluded from the history archive. The Copy button sends the edited result to the system clipboard. Saving a PNG creates a separate, unencrypted image at the chosen location. Clearing history leaves that file intact.

## Region capture

Starting with 0.5.0 build 9, Memora requests screen recording permission and opens the macOS region selector only when you invoke capture. Releasing the mouse copies the image to the system clipboard without creating a desktop file. When recording is paused or the foreground app is excluded, the image stays out of history and OCR. Exclusions rely on the foreground app and cannot mask other windows in a selection. Check the area before releasing the mouse.

## Automatic collection of Mac screenshots

This option is off by default. While enabled and recording, Memora watches for changes in the screenshot folder and checks new files for the system screenshot marker. Eligible images are copied into history for local text recognition. Memora reads saved files without taking a new screen capture. A manually chosen folder path is stored in local preferences.

App exclusions use the foreground app when the file event arrives. Delayed saves and switching windows can affect that estimate. Pause recording before taking sensitive screenshots and wait for the file to save before resuming. Deleting a clip leaves the original file intact. Deleting the file leaves its history copy in place.

## Image text

Memora uses Apple Vision on the Mac to recognize text in recorded images. The results are available for search and copying and stay in memory. The archive contains no separate OCR text. Memora processes images again when restoring the encrypted archive. Sensitive text in screenshots can appear in searches.

## Retention

| Mode | Regular history | Favorites and Work |
| --- | --- | --- |
| Session only (default) | Cleared on quit | Cleared on quit |
| Encrypted local storage | Seven days by default, with one- and 30-day options | No time limit |

To save both existing and new clips, turn on **加密保存到这台 Mac** under **设置 → 历史记录** (Settings → History) and confirm. Memora checks for expired clips when restoring the archive, opening the panel and about once per minute while running. Cleanup does not run while the app is closed.

The default limit is 100 clips. You can also choose 50, 200 or 500. The content budget is approximately 64 MiB. Older regular clips are evicted first, sometimes before their expiration date. If protected clips fill the available space, new clips cannot be added. Lowering limits may remove regular clips immediately.

Starting in 0.5.2, a clip that cannot fit even after evicting all regular clips is skipped without changing history. Removing the last Favorite or Work flag restarts the regular retention period and preserves the original copy time. If protected clips already exceed the limit, raise the limit before removing the last flag.

## Archive and deletion

The AES-GCM encrypted archive lives at `~/Library/Application Support/Memora/history-v1.enc`. The login keychain holds the key. If the key is unavailable or authentication fails, Memora leaves the original archive untouched. UserDefaults stores preferences and app exclusions separately.

If the archive cannot be unlocked, recording pauses. Check your keychain and click **重试解锁** (Retry unlock) in History settings, then resume manually. If a write fails, check disk space and your keychain and choose **重新保存** (Retry save) before quitting. Turning off storage or clearing history deletes the original archive.

- **Turn off encrypted storage** and confirm to remove the archive. Current clips remain available in memory until you quit.
- **Clear all records** to remove history, favorites, Work clips and the archive. Copies pending at the time of clearing are skipped. Recording continues if it was enabled.
- Neither action clears the current system clipboard, backups or copies held by other apps.

Direct paste is optional. It requires Accessibility access to send ⌘V to the original app. You can always paste manually.
