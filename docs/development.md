[Memora](../README.md) · [English](development.en.md)

# 从源码构建

项目使用 SwiftUI 和 AppKit。需要 Apple 芯片 Mac、macOS 14 或更高版本、Swift 编译器和 macOS SDK。在仓库根目录运行以下命令。

```sh
zsh build.command build/v04
zsh test.command --panel
```

产物为 `build/v04/Memora.app`。测试使用模拟数据、隔离存档与独立剪贴板。需要已登录的图形会话，会短暂显示测试面板并在 build 下生成预览。可选执行 `build/test-archive --test-keychain`，创建、读取并删除一个随机命名的临时钥匙串条目。系统登录项和跨应用粘贴请在用户授权后手测。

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
swiftc -D PREVIEW -swift-version 5 -target arm64-apple-macosx14.0 Sources/*.swift Tools/Recruit.swift -o build/recruit
build/recruit
```

请勿提交剪贴板原文、密钥、个人反馈或带私人信息的截屏。当前仓库为私有，尚未选定开源许可。
