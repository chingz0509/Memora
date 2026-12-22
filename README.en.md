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
  Press <kbd>⇧⌘V</kbd> on your Mac to find text, links, images and files you copied earlier.
</p>

<p align="center">
  <strong><a href="https://github.com/chingz0509/Memora/releases/download/v0.8.0/Memora-0.8.0-Build29-Universal.zip">Download Memora 0.8.0 beta for Mac</a></strong> · Build 29 · ZIP · 9.2 MB<br>
  macOS 13+ · Apple silicon and Intel · Simplified Chinese interface<br>
  <a href="https://chingz0509.github.io/Memora/en/">Website</a> ·
  <a href="https://github.com/chingz0509/Memora/releases/tag/v0.8.0">Release notes and checksum</a> ·
  <a href="https://github.com/chingz0509/Memora/releases">All releases</a>
</p>

> **Before you install** · This beta is ad hoc signed and has not been notarized by Apple. If macOS blocks it, stop and read the [installation notes](https://chingz0509.github.io/Memora/en/#security). Testing on macOS 13 and Intel hardware is still pending.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/history-dark.png">
  <img src="docs/assets/history.png" width="100%" alt="Memora showing a sample photo, trip notes, a link, a color and a PDF">
</picture>

<details>
<summary>Watch the 8-second demo · Search, star and find a clip again</summary>

![Search for Tokyo in the sample clips, press ⌘D to star the trip notes, then open Favorites](docs/assets/demo.gif)

</details>

## Find something you copied earlier

1. Unzip the download, drag Memora to Applications and open it. Demo mode lets you explore sample clips without reading or writing to your clipboard.
2. Click **开启记录** (Start recording). Copy “Saturday exhibition”, wait a second, then copy “3 PM”.
3. Press <kbd>⇧⌘V</kbd> or click **M** in the menu bar. Search for “exhibition”, select the first clip and press <kbd>Return</kbd> to paste it into the previous app.

When prompted, allow direct paste and press Return again, or choose **这次仅复制** (Copy this time) and press <kbd>⌘V</kbd> in the original app. Use <kbd>⌘C</kbd> to copy only. With direct paste off, press Return to copy and <kbd>⌘V</kbd> in the destination app to paste.

## Everyday shortcuts

| Task | How it works |
| --- | --- |
| Find a clip | Press <kbd>⌘F</kbd> and try bei京dx for 北京大学 or 昨天的截图 for yesterday’s screenshots. |
| Preview a result | Press <kbd>⌘Y</kbd> to read the full text or inspect an image or file. Use <kbd>⌘1–9</kbd> to pick a numbered result. |
| Search a screenshot | Capture a region with <kbd>⌥⌘A</kbd>. Press <kbd>⌘↩</kbd> to copy recognized text. The first capture requires Screen Recording access. |
| Copy one matching line | Press <kbd>⌘Y</kbd> to locate the match in an image and choose 复制命中行. |
| Extract details | Preview text or an image to copy a phone number, email, URL, amount or QR payload. |
| Hide sensitive previews | Open **… → 隐私中心**. Masking is on by default and can miss sensitive data. |
| Keep clips handy | Press <kbd>⌘P</kbd> to pin or <kbd>⌘D</kbd> to star a clip. Add searchable notes and organize clips into groups. |
| Edit and reuse text | Press <kbd>⌘E</kbd> to edit. From the list, use <kbd>⇧ Return</kbd> for plain text or <kbd>⌥ Return</kbd> for the original formatting. |
| Use several clips | Command-click to select clips. Press <kbd>⌘C</kbd> to combine text, or start a paste queue and advance with <kbd>⌃⌥⌘V</kbd>. |

[All shortcuts](docs/guide.en.md#keyboard-shortcuts) · [User guide](docs/guide.en.md) · [Build from source](docs/development.en.md)

## Choose what stays

Memora saves history on this Mac by default after you enable recording. You can also keep only favorites or clear all history, favorites and groups on quit. Click the green dot to pause before copying sensitive information, or exclude specific apps.

Memora collects no usage analytics. Update checks contact GitHub. Automatic checks are off by default. Fetching a page title or icon contacts the selected site only after you confirm. [Privacy and storage](docs/privacy.en.md)

---

Maintained by [@chingz0509](https://github.com/chingz0509). Please use sample data when [reporting an issue](https://github.com/chingz0509/Memora/issues/new).

The beta is free to use. The source is public. No open-source license has been granted.
