#!/bin/zsh
# Local packaging is the default. Only --notarize submits a build. --check verifies credentials online.
set -euo pipefail
cd "${0:a:h}/.."
mode="${1:---preview}"
case "$mode" in
    --check|--preview|--notarize) ;;
    *) echo "Usage: zsh Tools/Distribution.command [--check|--preview|--notarize]" >&2; exit 2 ;;
esac
fail() { print -u2 -- "$1"; exit 1; }
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
name="Memora-${version}-Universal"
profile="${MEMORA_NOTARY_PROFILE:-Memora}"
if [[ "$mode" != --preview ]]; then
    for tool in notarytool stapler; do xcrun --find "$tool" >/dev/null; done
    identity="${MEMORA_SIGNING_IDENTITY:-}"
    [[ "$identity" == 'Developer ID Application: '* ]] || fail "请设置 MEMORA_SIGNING_IDENTITY。"
    identities=$(security find-identity -v -p codesigning)
    [[ "$identities" == *"\"$identity\""* ]] || fail "未找到指定的签名证书及对应私钥。"
    xcrun notarytool history --keychain-profile "$profile" --output-format json >/dev/null || fail "请检查本机的 notarytool 钥匙串配置。"
    [[ "$mode" != --check ]] || { echo '签名证书和公证凭据可用。未上传文件。'; exit 0; }
fi
mkdir -p build/distribution
work=$(mktemp -d "$PWD/build/distribution/staging.XXXXXX")
echo "构建目录 $work"
root="$work/root"
kind=signed
if [[ "$mode" == --preview ]]; then kind=adhoc; fi
zsh build.command "--$kind"
mkdir "$root"
app="$root/Memora.app"
ditto "build/$kind/Memora.app" "$app"
ln -s /Applications "$root/Applications"
if [[ "$mode" == --preview ]]; then
    name="LOCAL-ONLY-UNNOTARIZED-$name"
else
    info=$(codesign -dv --verbose=4 "$app" 2>&1)
    for value in "Authority=$identity" 'Timestamp=' 'runtime'; do
        [[ "$info" == *"$value"* ]] || fail "缺少签名信息 $value"
    done
fi
codesign --verify --strict --verbose=2 "$app"
image="$work/$name.dmg"
hdiutil create -quiet -volname Memora -srcfolder "$root" -fs HFS+ -format UDZO "$image"
if [[ "$mode" == --notarize ]]; then
    codesign --force --timestamp --sign "$identity" "$image"
    codesign --verify --verbose=2 "$image"
    result="$work/submission.json"
    xcrun notarytool submit "$image" --keychain-profile "$profile" --wait --timeout 45m --output-format json > "$result" || {
        echo "请查看 $result 和 notarytool history，确认任务状态后再继续。" >&2
        exit 1
    }
    sub=$(plutil -extract id raw "$result")
    echo "Apple submission $sub"
    if [[ "$(plutil -extract status raw "$result")" != Accepted ]]; then
        xcrun notarytool log "$sub" --keychain-profile "$profile" "$work/notary-log.json"
        fail "未通过公证，请检查 $work/notary-log.json"
    fi
    xcrun stapler staple "$image"
    xcrun stapler validate "$image"
    spctl --assess --type open --context context:primary-signature --verbose=2 "$image"
fi
hdiutil verify -quiet "$image"
mountpoint="$work/volume"
mkdir "$mountpoint"
hdiutil attach "$image" -readonly -nobrowse -noautoopen -mountpoint "$mountpoint" -quiet
trap 'hdiutil detach "$mountpoint" -quiet' EXIT
[[ "$(readlink "$mountpoint/Applications")" == /Applications ]] || fail "应用程序快捷方式异常。"
test -x "$mountpoint/Memora.app/Contents/MacOS/Memora"
codesign --verify --strict --verbose=2 "$mountpoint/Memora.app"
if [[ "$mode" == --preview ]]; then
    echo "仅供本机检查。此 DMG 未公证，不能公开分发。"
    exit 0
fi
spctl --assess --type execute --verbose=2 "$mountpoint/Memora.app"
out=$(mktemp -d "$PWD/build/distribution/verified.XXXXXX")
cp "$image" "$out/$name.dmg"
(cd "$out" && shasum -a 256 "$name.dmg" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
echo "已通过公证和分发检查，尚未上传下载站。$out"
