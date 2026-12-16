<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/wordmark-dark.png">
    <img src="docs/assets/wordmark.png" width="224" alt="Memora">
  </picture>
</h1>

<p align="center">
  <strong>让复制拥有记忆。</strong><br>
  在 Mac 上按 <kbd>⇧⌘V</kbd>，找回被下一次复制覆盖的文字、图片和链接。
</p>

<p align="center">
  <strong><a href="https://github.com/chingz0509/Memora/releases/download/v0.5.1/Memora-0.5.1-Build11-Universal.zip">免费下载 Memora 0.5.1 通用测试版（构建 11）</a></strong> · ZIP · 6.9 MB<br>
  macOS 13 及以上 · M 系列与 Intel · 未经 Apple 公证<br>
  <a href="https://chingz0509.github.io/Memora/">官网与安装说明</a> · <a href="https://github.com/chingz0509/Memora/releases/tag/v0.5.1">版本说明与校验值</a>
</p>

<p align="center">
  <a href="docs/guide.md">使用指南</a> ·
  <a href="docs/privacy.md">隐私与存储</a> ·
  <a href="docs/development.md">从源码构建</a> ·
  <a href="https://github.com/chingz0509/Memora/issues/new">反馈问题</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/history-dark.png">
  <img src="docs/assets/history.png" width="100%" alt="Memora 示例面板，依次展示富士山照片、东京旅行清单、链接、色值和 PDF 文件">
</picture>

<details>
<summary>观看 8 秒演示 · 搜索、收藏、再次找回</summary>

![在示例中搜索「东京」，按 ⌘D 收藏旅行清单，再切换到收藏查看](docs/assets/demo.gif)

</details>

## 试试找回上一条

解压 ZIP，把 Memora 拖到「应用程序」。目标系统为 macOS 13.0 及以上，M 系列与 Intel Mac 共用一个包。尚未在 macOS 13 或 Intel 真机验证。**未经 Apple 公证**，首次打开可能被拦截。

1. 打开 Memora，点「开启记录」。先复制「周六看展」，等一秒，再复制「下午三点」。
2. 按 <kbd>⇧⌘V</kbd>，搜「看展」。选中第一句，按 <kbd>回车</kbd> 复制，再按 <kbd>⌘V</kbd> 粘贴。
3. 常用内容按 <kbd>⌘D</kbd> 收藏。还可以按来源应用、文件名或内容类型搜索。

## 0.5.1 检查更新

点击「设置 → 关于 → 检查更新」，或从面板「… → 软件更新」进入。自动检查默认关闭，开启后约每天检查一次 GitHub 上的公开发布（含预发布版）。发现新版可查看更新说明、跳过该构建或在浏览器中下载，安装仍需手动完成。升级前请保留需要的内容，再退出旧版并替换应用。

## 0.5.0 新功能

- **自动收录系统截图**　在「设置 → 隐私」开启后，记录期间用 ⇧⌘3 或 ⇧⌘4 新保存的截图也能在历史中找到。不改动原图和剪贴板。构建 10 新增，默认关闭。
- **区域截图**　按 ⌥⌘A 拖动框选，松开复制，Esc 取消。构建 9 新增，首次使用需允许屏幕录制。
- **本地 OCR**　搜索截图里的中英文，预览时可复制图片文字。
- **空格预览**　查看完整文字、图片和文件，用方向键切换。
- **⌘1–9**　快速使用当前结果中的前九张卡片，沿用直接粘贴设置。

## 由你决定记多久

默认退出即清空，包括收藏。开启本机加密保存后，普通记录默认保留 7 天，收藏和工作分组不过期。Memora 不上传剪贴板内容，不收集使用统计。复制敏感信息前，请点绿点暂停记录。

由 [@chingz0509](https://github.com/chingz0509) 维护。反馈时请用示例内容复现问题，避免分享私人数据。

测试版免费使用。源码公开可查，暂未授予开源许可。
