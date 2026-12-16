[Memora](../README.md) · [English](development.en.md)

# 从源码构建

项目使用 SwiftUI 和 AppKit。构建需要支持 arm64 和 x86_64 目标的 Swift 编译器及 macOS SDK。最低版本读取自 Info.plist，两种架构分别编译后合并为一个应用。在仓库根目录运行以下命令。

```sh
zsh build.command build/v060
zsh test.command --panel
```

产物为 `build/v060/Memora.app`。测试使用模拟数据、隔离存档与独立剪贴板。需要已登录的图形会话，会短暂显示测试面板并在 build 下生成预览。可选执行 `build/test-archive --test-keychain`，创建、读取并删除一个随机命名的临时钥匙串条目。系统登录项和跨应用粘贴请在用户授权后手测。

## 图标和演示

`Sources/Brand.swift` 定义面板、宣传片和图标共用的叠卡标志。重新生成图标后再构建。

```sh
mkdir -p build
swiftc Sources/Brand.swift Tools/Icon.swift -o build/icon
build/icon
iconutil -c icns build/Memora.iconset -o Resources/Memora.icns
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
