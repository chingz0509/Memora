[Memora](../README.en.md) · [简体中文](guide.md)

# User guide

## First launch

Memora 0.4.1 is a universal beta targeting Apple silicon and Intel Macs running macOS 13 or later. Testing on macOS 13 and physical Intel Macs is pending. This build has an ad hoc signature and has not been notarized by Apple. If macOS blocks it, stop and check the [installation notes](https://chingz0509.github.io/Memora/#security). Developers can [build from source](development.en.md).

1. Unzip the beta, drag Memora.app to Applications and open it. Click the M in the menu bar to bring the panel back.
2. Explore the sample clips. Demo mode does not read or write the system clipboard. Click **开启记录** (Start recording) to discard the samples and capture new copies. If macOS requests paste permission, Memora needs it to read new clips.
3. Copy two lines of ordinary text in Notes, about a second apart. Press ⇧⌘V to bring up the panel at the bottom of the screen, or click the menu bar icon. Type a keyword and use the arrow keys to select a card.
4. Press Return or double-click to copy, then press ⌘V to paste. To paste directly, enable **回车或双击直接粘贴** in **设置 → 通用** (Settings → General) and grant Accessibility access. Paste manually if you switched apps or the destination ignores the request. The context menu option **复制到剪贴板** always copies only.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⇧⌘V | Toggle the panel after starting recording. Three alternate shortcuts are available in General |
| ⌘F | Focus search. Separate keywords with spaces |
| ⌘D | Star or unstar the selection |
| ⇧⌘D | Add to or remove from Work |
| ⌘⌫ | Delete the selected clip |
| ⌘, | Open settings |
| Esc or ⌘W | Hide the panel |

## Recording and startup

Launch at login and automatic recording are separate options in General. Both are off by default. Click the green dot to pause and **继续记录** to resume. Pausing also turns off automatic recording on the next launch.

Quitting clears all clips by default, including favorites. See [privacy and storage](privacy.en.md) to keep clips across sessions.

## Supported formats

Memora saves plain text up to 512 KiB, HTTP(S) links, six-digit hex colors and PNG or TIFF images up to 16 MiB and 24 megapixels. Files take precedence over text, then images. A clip stores up to 100 file paths. Moving or deleting an original file may break reuse. Real links show the domain and URL. The photo previews in demo mode are bundled examples.

Polling runs about every 0.48 seconds and may miss copies made in quick succession. There is no device sync or automatic update mechanism in this beta.

[Report an issue](https://github.com/chingz0509/Memora/issues/new) with your macOS version, steps, expected behavior and actual result. Use sample data only.
