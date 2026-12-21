[Memora](../README.md) · [English](development.en.md)

# 从源码构建

项目使用 SwiftUI 和 AppKit。构建需要支持 arm64 和 x86_64 目标的 Swift 编译器及 macOS SDK。最低版本读取自 Info.plist，两种架构分别编译后合并为一个应用。在仓库根目录运行以下命令。

```sh
zsh build.command --adhoc
zsh test.command --panel
```

`build/adhoc` 中的临时签名产物用于构建检查。离屏测试使用示例数据、隔离存档和独立剪贴板。

## 签名、授权实测与 GitHub 发布

更新时固定应用标识 `local.memora.clipboard` 和 Apple Developer ID 团队。将 `MEMORA_SIGNING_IDENTITY` 设为 `security find-identity -v -p codesigning` 列出的 Developer ID Application 证书全名。签名机需持有对应私钥。私钥与公证凭据保存在签名机的钥匙串中。

```sh
zsh build.command --install
```

退出 Memora 后再更新 `/Applications/Memora.app`。脚本会验证新包是否符合上一个正式签名包的身份要求。首次从临时签名迁移时，macOS 和历史钥匙串可能各需重新授权一次。

发布 GitHub Release 时，用同一身份运行 `zsh build.command`。`build/signed` 中的应用启用了 Hardened Runtime 和安全时间戳。用 `xcrun notarytool store-credentials` 在签名机的钥匙串中保存 `MemoraNotary` 配置，再公证并打包。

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

## 本地打包与隔离测试

运行 `zsh Tools/Distribution.command --preview`，在 `build/distribution` 中生成并检查仅供本地使用的临时签名通用 DMG。正式签名沿用应用的 `MEMORA_SIGNING_IDENTITY`，公证钥匙串配置 `MEMORA_NOTARY_PROFILE` 默认为 `Memora`。`--check` 会联网检查公证凭据，只有 `--notarize` 会提交镜像。

运行 `zsh test.command --panel --isolated` 和 `zsh Tests/Launch.command --isolated`，使用不申请前台焦点的窗口和独立剪贴板。要验证两个示例编辑器之间的焦点切换，先执行 `zsh Tests/PasteFocus.command --build`，桌面空闲时再用 `--run`。没有辅助功能授权时会检查粘贴受阻后剪贴板是否保持不变。正式应用的权限仍需在 /Applications 中单独验证。

## 交互测试

只有在可以占用桌面时，才运行 `zsh test.command --panel --interactive`。它会额外打开小面板、预览和设置窗口，测试真实的键盘焦点、点击和弹窗交互。

桌面空闲时可运行 `zsh Tests/Launch.command --interactive`，检查启动、重启和快捷键行为。测试应用会打开窗口并短暂注册快捷键。可在命令末尾加场景名，例 `zsh Tests/Launch.command --interactive resume` 只测重启后自动记录。面板开合、焦点和重开的共同行为只在 `fresh` 场景验证。

可选执行 `build/test-archive --test-keychain`，创建、读取并删除一个随机命名的临时钥匙串条目。系统登录项和跨应用粘贴请在用户授权后手测。

## 图标和演示

`Sources/Brand.swift` 定义面板、宣传片和图标共用的 A3.1 连笔 M。参阅[标志使用规范与矢量图层](brand/brand.md)。重新生成图标后再构建。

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

宣传片脚本 `zsh Tools/Promo/Render.command` 需要 FFmpeg。招募图使用内置示例数据，可在图形会话中重新生成。

```sh
mkdir -p build Launch/v0.4/小红书
swiftc -D PREVIEW -swift-version 5 -target "$(uname -m)-apple-macosx13.0" Sources/*.swift Tools/Recruit.swift -o build/recruit
build/recruit
```

请勿提交剪贴板原文、密钥、个人反馈或带私人信息的截屏。本仓库公开可见，暂未授予开源许可。

## 更新检查

在 GitHub 发布时使用标签 `v主版本.次版本.修订号` 和文件名 `Memora-版本-Build构建号-Universal.zip`，按版本、构建号递增。同一标签下检查器优先选用最大的已上传构建号。发布说明开头使用无序列表简述更新。默认测试离线运行，执行 `build/test-updates --live` 可单独检查 GitHub 返回的版本和下载地址。

完整更新记录放在 [GitHub Releases](https://github.com/chingz0509/Memora/releases)。每次发布同步更新[中文首页](../README.md)、[英文首页](../README.en.md)、[中文官网](index.html)和[英文官网](en/index.html)的下载链接、构建号与文件大小，并核对两份使用指南中的首次安装说明。

## 加密备份格式

构建 16 的 .memora 文件使用版本标识 MemoraBackup1 和换行符，后接 16 字节随机盐，再接 CryptoKit 生成的 AES-GCM 组合数据。版本标识与盐参与附加数据认证。密码经 NFC 规范化后取 UTF-8 字节，用 PBKDF2-HMAC-SHA256 迭代 600,000 次派生 32 字节密钥。迭代次数参考 [OWASP 的 PBKDF2 参数说明](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html#pbkdf2)。

Tests/RecoveryTests.swift 覆盖错误密码、篡改、重复恢复、写入失败与容量不足。恢复先在内存合并，校验条数与字节上限。启用加密存储时，先按当前保存范围原子替换存档，成功后更新面板。修改格式时请保留旧版本解码和测试。
