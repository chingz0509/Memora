<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong>
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/wordmark-dark.png">
    <img src="docs/assets/wordmark.png" width="224" alt="Memora">
  </picture>
</h1>

<p align="center">
  <strong>Give your clipboard a memory.</strong><br>
  Press <kbd>⇧⌘V</kbd> on your Mac to find text, images and links you copied earlier.
</p>

<p align="center">
  <strong><a href="https://github.com/chingz0509/Memora/releases/download/v0.6.9/Memora-0.6.9-Build24-Universal.zip">Download Memora 0.6.9 for Mac (build 24)</a></strong> · ZIP · 8.6 MB<br>
  macOS 13+ · Apple silicon and Intel · Beta · Not notarized by Apple. macOS may block the first launch.<br>
  <a href="https://chingz0509.github.io/Memora/">Website</a> · <a href="https://github.com/chingz0509/Memora/releases/tag/v0.6.9">Release notes and checksum</a>
</p>

<p align="center">
  <a href="docs/guide.en.md">User guide</a> ·
  <a href="docs/privacy.en.md">Privacy &amp; storage</a> ·
  <a href="docs/development.en.md">Build from source</a> ·
  <a href="https://github.com/chingz0509/Memora/issues/new">Report an issue</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/history-dark.png">
  <img src="docs/assets/history.png" width="100%" alt="Memora showing a sample photo, trip notes, a link, a color and a PDF">
</picture>

<details>
<summary>Watch the 8-second demo · Search, star and find a clip again</summary>

![Search for Tokyo in the sample clips, press ⌘D to star the trip notes, then open Favorites](docs/assets/demo.gif)

</details>

## Get your previous clip back

Unzip the download and drag Memora to Applications. The beta targets Apple silicon and Intel Macs running macOS 13.0 or later. The interface is in Simplified Chinese. Testing on macOS 13 and physical Intel hardware is pending. **This build is not notarized by Apple** and macOS may block it.

1. Open Memora and click **开启记录** (Start recording). Copy “Saturday exhibition”, wait a second, then copy “3 PM”.
2. Press <kbd>⇧⌘V</kbd> and search for “exhibition”. Select the first clip, press <kbd>Return</kbd> to copy it, then <kbd>⌘V</kbd> to paste.
3. Press <kbd>⌘D</kbd> to star a clip. You can also search by source app, file name or content type.

## 0.6.9 build 24 · Toolbar and clip preview

- On wide panels, use the new magnifying glass over a card to preview the selected clip, even while recording is paused. Hover for the keyboard shortcut.
- Toolbar icons now share a consistent weight, spacing and click area. The group arrow appears to the right of the group name.
- The shortcut hint moved out of the toolbar. Use <kbd>⌘Y</kbd> to preview on narrow panels or while typing a search. Space still separates search terms.

## 0.6.8 build 23 · First launch and panel access

- Open the panel with <kbd>⇧⌘V</kbd>, the menu bar M or by reopening the app, even in demo mode. Memora starts reading new copies only after you enable recording.
- Fixed a focus issue that could close the panel as soon as it appeared. If another app is using the shortcut, click the menu bar M to retry or choose another combination.
- Reduced the panel logo size and added space beside the search field. Fixed missing confirmation dialogs when deleting protected clips or multiple clips.

## 0.6.7 build 22 · Organization and data protection

- Open the pins view from History. Drag cards to favorite them, reorder favorites or add them to groups.
- Favorites have a separate allowance of 500 clips and 256 MiB. If history is full, the clip stays starred. Review counts before changing storage or clearing records, and see a summary after restoring a backup.
- Memora asks before discarding edits. Drafts and saved copies inherit the earliest explicit expiration of their sources.
- Original format can preserve text alongside one PNG or TIFF. Plain text copies just the text.

## 0.6.6 build 21 · Quick paste and editing (included in 0.6.7)

- Enable global quick paste in General. Use ⌃⌥V for current plain text or ⌃⌥B for the latest different clip. Both replace the clipboard and only copy without Accessibility access.
- Press ⌘N to create text or ⌘E to edit. Save and copy a new clip or confirm an in-place edit. Links can use clipboard titles or fetch titles and site icons on request.
- Clear recent ordinary clips, pause for 1–1440 minutes and see warnings when storage is full or clipboard access is denied.

## 0.6.5 build 20 · Everyday reliability

- Search stays readable on narrow panels with long app names. Memora checks the clipboard more often when recording starts and during rapid copies.
- Deletion and unstar confirmations skip clips copied again while the prompt was open. Undo reports restored, merged and expired clips separately.
- Sequential paste explains why it paused. Recording controls show what happens at the next launch. Draft and favorite messages reflect storage preferences, and save warnings appear separately.
- With promotion enabled, capacity cleanup removes the least recently used regular clips first. Retention periods and explicit expiration dates stay unchanged.

## 0.6.4 build 19 · Privacy and retention

- Enable App Lock in Settings → Privacy to require Mac authentication for history and settings. Recording follows your existing preferences.
- Optional shortcuts toggle recording with ⌃⌥⌘P or skip one copy with ⌃⌥⌘S. Sensitive text filtering and timed clipboard clearing are off by default.
- When saving all clips, choose 1–3650 days or disable age-based cleanup. Explicit expiration also removes protected clips.

[Read the guide](docs/guide.en.md) · [Privacy settings](docs/privacy.en.md)

## 0.6.3 build 18 · Everyday actions (included in 0.6.4)

- Drag text, images and files into other apps. Open a link or copy its URL or domain. Keep the panel open or move used clips to the front.
- See result counts, jump between matches in preview and pin multiple cards with ⌘P.
- Resume a draft or save a separate clip. Get size warnings, copy available files from incomplete sets and protect recent copies during cleanup.

## 0.6.2 build 17 · Search and cleanup

- Highlight multiple keywords and see matching passages in long clips. Filter by source app alongside date, type and group.
- Right-click a card or click the info icon in preview for copy time, formats, text statistics, image dimensions or file paths.
- Clear the system clipboard from the panel menu or Settings → Privacy while keeping history and favorites.
- Restore backups after relocating files. Undo preserves recent copies, their order and the original retention period. Memora asks before cleaning up older clips to make room or removing a star in favorites-only storage.

## 0.6.1 build 16 · Organization and recovery

- Undo the latest single or batch deletion with ⌘Z within 30 seconds. Export a password-encrypted backup in Settings → History and merge it on restore.
- Pin with ⌘P. Right-click to add a note or locate a missing file. Use the filter menu to find clips by copy date or sort favorites.
- Start a sequence from multiple cards and press ⌃⌥⌘V for each next item. Record panel and capture shortcuts and change panel size and position in General.
- Search group names, full file paths or 富文本 (rich text). While editing a query, ⌘Delete clears it. Esc steps back one level at a time.
- Use ⌘C to copy a card or combine several. Press ⌘D to star multiple cards. Copying the same content again preserves your selection and click order.
- Deleting a favorite, pinned or grouped clip requires confirmation. The app remembers your merge order and separator after restart.

## 0.6.0 build 14 · Organize and reuse clips

- Create groups from the Work menu. Assign one or more clips to multiple groups.
- Open Settings → History to encrypt favorites independently, check storage usage and clear regular clips by age or image type.
- Use ⇧Return for plain text or ⌥Return for original formatting. Select multiple clips and press ⌘C to combine them. You can change the order and separator or edit the result before copying.

## 0.5.3 build 13 · Everyday actions

- Press ⌘E to edit a copy of text, a link, a color or recognized image text. ⌘Return copies the result and leaves the original intact.
- Filter by type beside the search field. Command-click individual clips or Shift-click a range, then press ⌘Delete to review and confirm removal.
- Right-click files to open a single file, reveal files in Finder or copy paths. Copy or save images as PNG and zoom in during preview.
- Right-click the green dot to pause for 5, 30 or 60 minutes. Enable silent launch in General settings.

## 0.5.2 build 12 · Clipboard reliability improvements

- Faster checks during bursts of copies. New clips preserve your selection while searching, browsing or previewing.
- History stays intact if a new clip cannot fit. Clearing history also skips pending copies made before the clear.
- The regular retention period starts again when you remove the last Favorite or Work flag. Recording pauses if the archive cannot be unlocked. Retry in History settings.
- Copy and direct paste show feedback, including when to paste manually.

## Update checks in 0.5.1

Go to Settings → About → Check for Updates or use the panel’s **… → 软件更新** menu. Automatic checks are off by default. If enabled, Memora checks public GitHub releases including betas about once a day. Review the notes, skip a build or download it in your browser. Save important clips before quitting and manually replacing the app.

## New in 0.5.0

- **Collect Mac screenshots**　In Settings → Privacy, enable **自动收录系统截图** to include new screenshots saved with ⇧⌘3 or ⇧⌘4 while recording. Your original files and clipboard stay unchanged. Added in build 10 and off by default.
- **Region capture**　Press ⌥⌘A and drag to copy a region. Esc cancels. Added in build 9, this feature requires screen recording permission.
- **On-device OCR**　Find English or Chinese text in screenshots and copy it from the preview.
- **Space to preview**　View complete text, images and files, then use the arrow keys to move between clips.
- **⌘1–9**　Use the first nine results with your usual direct paste setting.

## Choose what stays

By default, quitting clears every clip, including favorites. Opt in to encrypted local storage to keep regular clips for seven days by default. Favorites, pinned clips and grouped clips are exempt from age-based cleanup unless you set an explicit expiration. You can also save favorites only. Unstarred clips then disappear on quit. Memora processes clips locally and collects no usage analytics. It contacts a selected website for metadata only after you confirm. Click the green dot to pause before copying sensitive information.

Maintained by [@chingz0509](https://github.com/chingz0509). Please use sample data when reporting issues.

The beta is free to use. The source is public. No open-source license has been granted.
