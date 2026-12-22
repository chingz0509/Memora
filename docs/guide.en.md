[Memora](../README.en.md) · [简体中文](guide.md)

# User guide

[Keyboard shortcuts](#keyboard-shortcuts) · [Recording and startup](#recording-and-startup) · [Supported formats](#supported-formats) · [Privacy and storage](privacy.en.md)

## First launch

Memora 0.8.0 (build 29) is a universal beta targeting Apple silicon and Intel Macs running macOS 13 or later. Testing on macOS 13 and physical Intel Macs is pending. This build has an ad hoc signature and has not been notarized by Apple. If macOS blocks it, stop and check the [installation notes](https://chingz0509.github.io/Memora/en/#security). Developers can [build from source](development.en.md).

1. Unzip the beta, drag Memora.app to Applications and open it. Even in demo mode, you can bring the panel back with ⇧⌘V, the menu bar M or by opening the app again.
2. Explore the sample clips. Demo mode does not read or write the system clipboard. Click **开启记录** (Start recording), choose how to store clips and confirm. Login, automatic recording and direct paste are separate choices. Cancel to keep exploring the demo. If macOS requests paste permission, Memora needs it to read new clips.
3. Copy two lines of ordinary text in Notes, about a second apart. Press ⇧⌘V to bring up the panel at the bottom of the screen, or click the menu bar icon. Type a keyword and use the arrow keys to select a card.
4. Press Return or double-click to paste into the previous app. Allow direct paste when prompted and press Return again, or choose **这次仅复制** (Copy this time) and press ⌘V in the destination app. This leaves your direct paste preference unchanged. Use ⌘C or **复制到剪贴板** to copy only.

If the panel shortcut is unavailable, click the menu bar M. Quit the app using that shortcut and click **重试** (Retry), or click **更换快捷键…** (Change shortcut) to choose another combination. Both options work before you start recording.

## Everyday use in 0.8.0 (build 29)

- **Mix Chinese and pinyin.** Try bei京dx for 北京大学 or cqyh for 重庆银行. Common phrases have custom readings. The panel uses a translucent background and respects Reduce Transparency and Reduce Motion.
- **Filter by date.** Try 昨天的截图 订单 for yesterday’s screenshots containing 订单, or 上周 链接 for last week’s links. Weeks start on Monday. 截图 covers region captures and collected system screenshots. 图片 includes other images too. Type "昨天" with straight quotes to search for the word itself.
- **Use part of an image.** Press ⌘Y to step through matches and click 复制命中行 to copy one line. Memora suggests a title for region and system screenshots, also used when saving a PNG. Original files keep their names.
- **Extract and copy.** In a text or image preview, click a phone number, email, URL, amount or QR payload in 提取并复制. Text extraction scans the first 32,768 characters. Check the result before use. QR destinations never open automatically.
- **Control previews.** Go to … → 隐私中心 to check permissions, retention and recording. Suspected sensitive previews are hidden by default. Click 临时显示 to reveal one until you switch clips or close the preview.

- History is encrypted on this Mac by default. Regular clips stay for up to seven days by default and may be removed sooner at 100 clips or 64 MiB. Favorites have separate limits. Choose **只保留收藏** to keep favorites or **退出时清空** to clear everything on quit. Turn off direct paste to copy with Return, double-click, ⌘1–9 or the queue, then press ⌘V in the destination app.
- Search for 文案定稿 with wenan, wa or 文稿. Literal matches rank above phonetic and nearby-character matches. Use full type names such as 文本 for category searches. Search terms still combine with AND. Phonetic and loose matching cover the first 512 characters of the main text and another 512 across notes, titles and recognized text. Literal search covers the full content. Characters with multiple readings can be ambiguous.
- Type dongjing or dj to see 东京 highlighted in context. Open the preview to navigate matches. The Return action appears in the footer or next to active filters. On an image with recognized text, press ⌘↩ to copy the text or Return to use the original image. In the editor, ⌘↩ still copies your edits.
- Under **设置 → 隐私中心 → 收录类型**, select text, links, images, files or colors. Mixed groups containing a disabled type are skipped. Disabling images stops recording screenshots. You can still capture a region to the system clipboard.
- Original format preserves the order of multiple text, link and image items. A group of images previews and recognizes the first image. Plain text joins the text portions with newlines. Links can store both their original display text and URL. Use **复制网址** for the address alone.
- A group allows up to 100 items, 512 KiB of text including URLs and 16 MiB of images in total. Details show when format data was dropped. File groups are supported separately. Independent files mixed with other items are skipped with a warning.

## Organization and protection (0.6.7 build 22 and later)

- History keeps recent items first. Select the pin count on the left to see only pins. Favorites and groups continue to put pins first.
- Drag a card body to Favorites or the group menu. With no custom groups, dropping on Work adds it directly. Drag between favorites to switch to manual order within the pinned or unpinned section. Use the arrow handle to drag content to another app.
- Favorites have a separate 500-clip, 256 MiB allowance. An item stays starred if history cannot fit it. Review counts before changing scope or clearing everything. Changes during confirmation cancel the operation. Switching to save all restarts ordinary retention for existing clips.
- Esc and Quit ask before discarding changes. Drafts and saved copies inherit the earliest explicit expiry of their sources. After a restore, Settings lists added, merged, expired, saved and session-only records and new groups.
- Original format can keep text with one PNG or TIFF on the same item or as two ordered items. Plain text drops the companion image. The receiving app determines how these appear.

## Text editing and links

- Press ⌘N to create text or ⌘E to edit. Save and Copy creates a new record. Updating one text record preserves its organization, note and expiry, removing formatting and attached images. ⌘Return only copies.
- Links can use titles supplied by the clipboard. Fetching website titles and icons requires a separate confirmation for the selected URL.
- Clean ordinary clips from the last 5, 15 or 30 minutes, 1 hour or 24 hours. Set a custom pause of 1–1440 minutes in Privacy. Capture failures due to limits or denied access show a warning.

## Everyday improvements (0.6.5 build 20 and later)

- On narrow panels, hover over the filter icon to see active filters. Open its menu to change or clear them.
- Confirming deletion or removing stars skips clips copied again since the prompt opened. Undo reports restored, merged and expired counts separately. When undo merges duplicates, the earlier explicit expiration applies.
- With promotion enabled, reaching a count or storage limit removes the least recently used regular clips first. Clips never used are ranked by copy time. With promotion off, cleanup follows history order. Using a clip does not extend its retention period.
- If a draft pauses sequential paste, finish or cancel the edit in the panel, then press ⌃⌥⌘V to continue from the same clip.
- Pausing or resuming reports whether recording will start on the next launch. Use a timed pause to keep that preference. Draft and favorite messages reflect the current storage scope. Storage, permission and capacity warnings appear separately below the toolbar. Hover for details.

## Privacy and retention (0.6.4 build 19 and later)

**Skip once.** Right-click the recording indicator and choose 跳过下一次复制 to skip the next eligible clipboard change. Choose it again to cancel.

**Retention.** Under History with encrypted storage for all clips, choose 1–3650 days or disable age-based cleanup. Right-click a clip to set, change or cancel its deadline. Explicit expiration overrides normal age limits and protection from stars, pins and groups. Session and capacity limits still apply. Expired clips are skipped on launch and restore. Expiration cannot be undone.

## Everyday actions (0.6.3 build 18 and later)

- Hover over a card and drag its arrow into a compatible app to transfer plain text, an image or files. Right-click a web link to open it or copy the URL or domain.
- Keep the panel open from its menu for repeated copies. Sequential paste hides the panel. Enable promotion in General to move used cards up while keeping copy dates and favorite order.
- Search shows position and result count. Navigate matches in text, links or recognized text in preview. Select several cards and press ⌘P to pin them or unpin an entirely pinned selection.
- Hide the panel to resume a draft later. Cancel, copy, save, clear history or quit to end it. Saving creates a plain-text clip following the storage scope. Full history leaves the draft intact.
- Get warnings for text over 512 KiB, images over 16 MiB or 24 megapixels and sets over 100 files. Confirm before copying or revealing only the available files. Cleanup skips recaptured clips.

## Search and cleanup (0.6.2 build 17 and later)

**Filter by app.** Choose 来源应用 in the filter menu. Combine it with a date range, type, group or query. Sources use the saved display name and reflect the most recent copy. 清除筛选 clears the filters while keeping the query.

**Highlights and details.** Separate terms with spaces. Cards show matching passages and preview highlights matches without changing the copied content. Right-click a card and choose 内容详情 or use ⓘ in preview to see source, time, estimated history usage and type-specific details. File sizes are read on demand. Folders are never scanned recursively.

**Clear the system clipboard.** In Settings → History, choose 清空系统剪贴板 and confirm. This ends sequential paste and keeps history, favorites and backups. A newer copy during confirmation cancels the action. Delete recorded clips separately.

**Undo at capacity.** Undo preserves the order of recent copies and the original retention period. If space runs out, Memora asks before removing a specified number of eligible regular clips. That cleanup is irreversible. To keep those clips, or if none qualify, raise the limit and retry within the 30-second window.

**Favorites and restore.** Favorites-only storage asks before removing even a single star. Restoring a backup keeps the local path for a relocated file card. If the merge would exceed capacity, restore stops without removing existing cards.

## Organization and recovery (0.6.1 build 16 and later)

**Undo.** Click 撤销 or press ⌘Z while browsing cards within 30 seconds of the latest single or batch deletion. A new deletion replaces the previous undo opportunity. Clearing all clips, manual cleanup in Settings and automatic eviction cannot be undone.

**Encrypted backup.** Enable recording once and unlock any existing archive. In Settings → History, choose 导出备份. Export favorites or all current clips with an independent password of at least ten characters. Store it separately. Lost passwords cannot be recovered. The .memora file includes all group names, selected clips, notes and formats. File clips contain paths only.

**Restore.** Choose 恢复备份, enter your password and select a trusted backup. Review counts and storage scope before confirming. Same-name groups merge. Identical content and formatting retain the local note and combine stars, pins and group membership. Newly restored regular clips restart retention. If the result would exceed capacity, raise the limit before retrying. The existing storage scope still applies.

**Pins and notes.** Press ⌘P to toggle pinning. Pinned items have a dedicated view and are protected from automatic eviction. Retention across launches follows the storage scope. Right-click to add a searchable note of up to 200 characters. Press Return to save. Copying a clip excludes the note. Save an empty note to remove it.

**Date and ordering.** Use the filter menu to the left of search for today, yesterday, the last seven or thirty calendar days, or an inclusive custom range. In Favorites, use the same menu to sort by most recent copy, newest star, oldest copy or manual order. Right-click to move a favorite forward or back within its pinned or regular section.

**Missing files.** Right-click a file clip or select a missing file in preview and choose 重新定位. Pick the replacement for each missing path. Original files stay in place.

**Sequential paste.** Place the cursor in your target app and open the panel. Click 顺序粘贴, then click cards to add them to the queue. Drag to reorder. Click 粘贴下一条 or press ⌃⌥⌘V to paste items in order. If you switch apps, return to the original app to continue. Use Skip to remove the next item or End to clear the queue.

**Shortcuts and layout.** Click the menu bar icon or press ⇧⌘V to show or hide the panel at the bottom of the screen. Right-click the menu bar icon to create a text clip, open settings, pause recording, or quit. In Settings → General, click the current shortcut to change it. Press Esc to cancel or right-click to restore the default.

## Search and selection (0.6.1 and later)

**Search.** Press ⌘F. Combine custom group names, file paths, source apps, recognized text and content. Try 富文本 (rich text), 收藏 (favorites) or 工作 (Work). Searching for “Reports Budget 文件” can find file clips in a Reports group with Budget in their paths. Search uses recorded information without scanning the disk.

**Keyboard.** While editing a query, use ⌘A to select the text and ⌘Delete to clear it. Press ↑ or ↓ to navigate cards, then ⌘C to copy only or Return for the default action. Esc exits the current action, clears the query, resets type, date and source filters and hides the panel in separate steps. ⌘W hides the panel immediately.

**Batch favorites.** Select multiple cards and press ⌘D or click 收藏. Existing stars stay in place. If all are starred, ⌘D removes their stars. In favorites-only mode, review the confirmation before removing stars in bulk. On narrow panels, open 操作. Deleting a single favorite or grouped clip requires confirmation. Deleting a single regular clip takes effect immediately.

**Copy and combine.** With a single card checked, ⌘C copies that card. With several, it combines them. Copying identical content and formatting again updates the source and time, retaining selection and click order if the clip still matches the filters. The app remembers your merge order and separator across launches.

## Organize and reuse clips (0.6.0 and later)

**Groups.** Open the Work dropdown to create or switch groups. Right-click a card or select several and use **分组** to add or remove memberships. Each clip can belong to several groups. Rename, reorder or delete groups in **设置 → 分组**. Deleting a group keeps its clips. Deleting a clip removes it from every group.

**Save favorites only.** Choose **只保留收藏** in **设置 → 历史记录 → 保存方式**. Use ⌘D to star a clip. Group names and order persist. All unstarred clips disappear on quit, including grouped ones. Read the [storage and downgrade notes](privacy.en.md) before switching.

**Text formatting.** Set the default in **设置 → 通用 → 文字格式**. Override it with ⇧Return for plain text or ⌥Return for original formatting. Both paste into the previous app. Plain text is the fallback. The destination app decides how to display the result.

**Capacity.** Open **设置 → 历史记录** to check used, free and protected space. Adjust clip and size limits and review any projected removals. Use **清理普通记录** to remove all regular clips, just images or clips older than 1, 7 or 30 days. Favorites, pinned and grouped clips are protected.

**Combine clips.** Command-click at least two cards and press ⌘C. The default joins clips in selection order with line breaks. In **合并复制**, choose list order or reverse list order. Separate clips with a line break, blank line, space, comma or nothing. Choose **合并后编辑** to edit first. Files contribute paths and images contribute recognized text. Deselect images without recognized text before trying again. Combining copies plain text without pasting.

## Everyday actions (0.5.3 and later)

**Edit before copying.** Press ⌘E on text, a link, a color or an image with recognized text. Return inserts a line break. ⌘Return copies the edited text without invoking direct paste. The original stays intact. Esc asks before discarding edits. Hiding the panel keeps it in memory as of build 18.

**Filter by type.** Use the filter icon in the search field for text, links, images, files or colors. Combine it with keywords and tabs. Number shortcuts use the filtered order. Choose **全部类型** or reopen the panel to reset.

**Multiple selection.** Command-click individual cards, Shift-click a range, or use **… → 多选**. Click or press Space to toggle, use arrows to move and ⌘A to select all current results. Press ⌘Delete to review the count before confirming. Removal applies across all groups, including Favorites and Work. Starting with build 16, undo the most recent deletion within 30 seconds. Original files are untouched. Esc or **完成** exits selection mode.

**File and image actions.** Right-click to open a single file, reveal files in Finder, or copy paths separated by line breaks. Stored paths remain available after files move. Copy an image as PNG, save a PNG to a chosen location or zoom in with the magnifier in preview.

### Copy and paste feedback (0.5.2 and later)

While searching, navigating or previewing, your selection stays on the same clip as new items arrive if it remains in the results. Number shortcuts follow the current order.

Return pastes the selection into the original app. If the destination app or clipboard changes before the event is sent, Memora cancels the paste.

## Update checks (0.5.1 and later)

For earlier versions, [download the new build](https://chingz0509.github.io/Memora/en/), save any clips you need and quit the old app. Unzip and replace Memora in Applications. If your earlier version held history only in memory, save the clips you need before upgrading.

Go to **设置 → 关于** (Settings → About) and click **检查更新**, or open **… → 软件更新** in the panel. Recording is optional. Automatic checks are off by default. If enabled, Memora checks GitHub for public releases including betas about once a day while running. Click the panel reminder for release notes. **跳过此构建** hides reminders for that build only. You can still select **立即下载** in About to download it in your browser. Install and restart manually.

## Preview, numbered shortcuts and image text

Press Space to see full text, a larger image or a file. On panels at least 1120 points wide, click the card with a magnifying glass to preview a saved clip, even while recording is paused. Use the arrow keys to move between clips. Space or Esc returns to the selected card. While typing a search, Space still separates keywords. Press ⌘Y to preview directly, or select a card with ↑ or ↓ before pressing Space. For a group of files, choose a file to preview. Copying still uses the entire group.

Press ⌘1 through ⌘9 to use one of the first nine results in the current tab and search. Numbered shortcuts use the same paste action as Return.

Copy an image containing text. Once local recognition finishes, you can search for words in the image. Press Space and choose **复制文字**, or right-click the card and choose **复制图片文字**. Both actions copy only the text. Return still uses the original image. Check the result against the image for errors. File paths do not trigger recognition.

### Region capture (0.5.0 build 9)

After starting recording for the first time, press ⌥⌘A or choose **… → 区域截图** from the panel. Drag to select a region, then release to copy the image or press Esc to cancel. No file is saved to the desktop. Follow the macOS prompt for [screen recording permission](https://support.apple.com/guide/mac-help/mchld6aa7d23/mac) when you first use it.

With recording on, search for **区域截图** or words in the image after recognition finishes. When paused or when the foreground app is excluded, the screenshot goes only to the clipboard. Oversized images and images that cannot fit in history are still available to paste. Change or disable the shortcut in General. The **…** menu also includes **设置** (Settings).

### Automatically collect Mac screenshots (0.5.0 build 10)

1. Start recording and enable **自动收录系统截图** under **设置 → 通用** (Settings → General). This option is off by default. Allow access to the screenshot folder if prompted.
2. Press ⇧⌘4 to select a region or ⇧⌘3 for a full screen. Once macOS saves the file, press ⇧⌘V and search for **系统截图** or, after recognition finishes, for words in the picture. The clipboard and original file stay unchanged.
3. If the folder is incorrect, use **选择…** to pick the actual destination or **跟随系统** to restore automatic detection. These controls do not change the Mac's screenshot settings.

Only newly saved images with the system screenshot marker in the selected folder are eligible. Older files and subfolders are skipped. PNG, TIFF, JPEG and HEIF are supported within the image limits below. JPEG and HEIF are converted to PNG. Pausing recording stops collection. Turning this option off leaves existing history subject to its usual retention rules.

### Copy a Mac screenshot to the clipboard

With recording on, press Control + Shift + Command + 4 and drag over some sample text. [macOS copies the screenshot to the clipboard](https://support.apple.com/en-us/102646). Once recognition finishes, press ⇧⌘V, search for the words, preview the image and choose **复制文字**.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⇧⌘V | Toggle the panel, including in demo mode. If the shortcut is in use, click the menu bar M to change it |
| ⌥⌘A | Capture a region or press Esc to cancel (build 9 and later) |
| ⌘F | Focus search. Separate keywords with spaces |
| Space or ⌘Y | Toggle preview for the selected clip |
| ⌘1–9 | Use the corresponding clip in the current results |
| ⇧Return / ⌥Return | Plain text / original formatting |
| ⌘C | Copy a card or combine multiple checked clips |
| ⌘Z | Undo the latest deletion within 30 seconds while browsing cards |
| ⌘N | Create a text clip |
| ⌘P | Toggle pinning |
| ⌃⌥⌘V | Next item in an active sequence |
| ⌘D | Star or unstar the selection |
| ⇧⌘D | Add to or remove from Work |
| ⌘E | Edit the selected content |
| ⌘Return | Copy recognized image text or copy the edits in the editor |
| Command-click / Shift-click | Select individual clips / a range |
| ⌘A | Select all results in selection mode |
| ⌘⌫ | Clear a query while typing. On cards, delete with confirmation for favorites, grouped clips or multiple clips |
| ⌘, | Open settings |
| Esc / ⌘W | Esc steps out of preview, clears search, resets filters and hides the panel. ⌘W hides the panel immediately |

## Recording and startup

Recording starts automatically by default after setup. Change this in General settings. Existing preferences and previously saved pauses are respected. Click the green dot to pause for this run or **继续记录** to resume. Launch at login is off by default.

Right-click the green dot or open **设置 → 隐私中心** to pause for 5, 30 or 60 minutes. Recording and screenshot collection stop until the deadline. Click **继续记录** to resume early, or cancel the timer to stay paused until you quit. A timed pause keeps its deadline when Memora restarts.

Memora saves history locally by default. See [privacy and storage](privacy.en.md) for details.

## Supported formats

Memora saves plain text up to 512 KiB, HTTP(S) links, six-digit hex colors and PNG or TIFF images up to 16 MiB and 24 megapixels. RTF and HTML share an additional 2 MiB per clip. Memora tries RTF first and skips formats that exceed the remaining budget. It can extract text from RTF alone or basic text from UTF-8 HTML without loading a webpage. A clip stores up to 100 file paths. Moving or deleting an original file may break reuse. Links can include a title and site icon. The photo previews in demo mode are bundled examples.

Memora checks about every 20 ms for 1.5 seconds after recording starts or a change is detected, then about every 60 ms. Copies overwritten between checks may still be missed. There is no device sync or unattended installation in this beta.

[Report an issue](https://github.com/chingz0509/Memora/issues/new) with your macOS version, steps, expected behavior and actual result. Use sample data only.
