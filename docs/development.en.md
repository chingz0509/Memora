[Memora](../README.en.md) · [简体中文](development.md)

# Build from source

Memora uses SwiftUI and AppKit. The Swift compiler and macOS SDK must support arm64 and x86_64. The build reads the minimum OS from Info.plist and combines both slices before signing. Run these commands from the repository root.

```sh
zsh build.command --adhoc
zsh test.command --panel
```

The ad hoc app in `build/adhoc` is for build verification. Offscreen tests use sample data, an isolated archive, and a private pasteboard.

## Signing for permission testing and GitHub releases

Keep bundle ID `local.memora.clipboard` and the same Apple Developer ID team across updates. Set `MEMORA_SIGNING_IDENTITY` to the full Developer ID Application certificate name shown by `security find-identity -v -p codesigning`. The signing Mac needs the matching private key. Keep it and the notary credentials in the signer’s keychain.

```sh
zsh build.command --install
```

Quit Memora before updating `/Applications/Memora.app`. The command verifies the signed replacement against the previous signed bundle’s identity. The first move from an ad hoc build may require one round of macOS and history keychain authorization.

For GitHub Releases, build with `zsh build.command` using that same identity. The app in `build/signed` has Hardened Runtime and a secure timestamp. Store the `MemoraNotary` profile in the signer’s keychain with `xcrun notarytool store-credentials`.

```sh
app=build/signed/Memora.app
ditto -c -k --keepParent "$app" build/Memora-notary.zip
xcrun notarytool submit build/Memora-notary.zip --keychain-profile MemoraNotary --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
syspolicy_check distribution "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
build_number=$(plutil -extract CFBundleVersion raw "$app/Contents/Info.plist")
release_zip="build/Memora-$version-Build$build_number-Universal.zip"
ditto -c -k --keepParent "$app" "$release_zip"
shasum -a 256 "$release_zip"
```

## Local packaging and test drivers

Run `zsh Tools/Distribution.command --preview` to build and verify an ad hoc Universal DMG under `build/distribution`. Keep it local. The signed path uses the same `MEMORA_SIGNING_IDENTITY` as the app and the keychain profile `MEMORA_NOTARY_PROFILE` (default `Memora`). Only `--check` and `--notarize` contact the notary service. Only `--notarize` submits the image.

Use `zsh test.command --panel --isolated` and `zsh Tests/Launch.command --isolated` for inactive windows and private pasteboards. To test real focus changes with two sample editors, build with `zsh Tests/PasteFocus.command --build` and run with `--run` on an idle desktop. Without Accessibility permission the test checks that paste leaves the clipboard intact. Verify actual app permissions separately in /Applications.

## Interaction tests

Run `zsh test.command --panel --interactive` only when the desktop is available. It also opens a compact panel, previews and settings to test keyboard focus, clicks and sheets.

Run `zsh Tests/Launch.command --interactive` when the desktop is free. It opens windows and briefly registers shortcuts. Add a scenario name to run a focused check, for example `zsh Tests/Launch.command --interactive resume` for automatic recording on relaunch. Shared panel toggling, focus, and reopening are exercised once in the `fresh` scenario.

Optionally run `build/test-archive --test-keychain` to create, read and delete a temporary keychain entry with a random name. Verify login items and cross-app paste manually with the user's consent.

## Icons and campaign assets

The panel, promo and icon share the A3.1 monogram defined in `Sources/Brand.swift`. See the [brand guide and vector layers](brand/brand.md). Rebuild the app after regenerating the icon.

```sh
mkdir -p build
swiftc Sources/Brand.swift Tools/Icon.swift -o build/icon
build/icon
iconutil -c icns build/Memora.iconset -o Resources/Memora.icns
cp build/brand/wordmark.png build/brand/wordmark-dark.png docs/assets/
for size in 16 32 128; do
    cp "build/Memora.iconset/icon_${size}x${size}.png" "docs/assets/favicon-${size}.png"
done
```

The promo script `zsh Tools/Promo/Render.command` requires FFmpeg. To render recruitment artwork from the built-in samples, run these commands in a graphical session.

```sh
mkdir -p build Launch/v0.4/小红书
swiftc -D PREVIEW -swift-version 5 -target "$(uname -m)-apple-macosx13.0" Sources/*.swift Tools/Recruit.swift -o build/recruit
build/recruit
```

Keep actual clipboard data, keys, personal feedback and private screenshots out of commits. The source is public. No open-source license has been granted.

## Update checks

Publish a tag such as `v0.6.9` with an asset named `Memora-0.6.9-Build24-Universal.zip`. Increase the build number for each rebuild. The checker selects the highest uploaded build of the newest supported version. Start the release notes with bullets. Tests use local fixtures by default. Run `build/test-updates --live` separately to check the public GitHub response.

Keep the full change history in [GitHub Releases](https://github.com/chingz0509/Memora/releases). For each release, update the download link, build number and file size in the [Chinese README](../README.md), [English README](../README.en.md), [Chinese site](index.html) and [English site](en/index.html). Check the first-launch instructions in both user guides.

## Encrypted backup format

Build 16 writes the MemoraBackup1 identifier followed by a newline, a fresh 16-byte salt and CryptoKit's combined AES-GCM representation. The identifier, newline and salt are authenticated as additional data. Passwords use NFC-normalized UTF-8. PBKDF2-HMAC-SHA256 derives a 32-byte key with 600,000 iterations, following the [OWASP PBKDF2 parameter guidance](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html#pbkdf2).

Tests/RecoveryTests.swift covers wrong passwords, tampering, repeated restore, failed writes and insufficient capacity. Restore stages the merge in memory and checks count and size limits. When local storage is enabled, it atomically replaces the scoped archive before updating the panel. Keep old decoders and tests when changing the format.
