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
  <strong><a href="https://github.com/chingz0509/Memora/releases/download/v0.6.0/Memora-0.6.0-Build14-Universal.zip">免费下载 Memora 0.6.0 通用测试版（构建 14）</a></strong> · ZIP · 7.4 MB<br>
  macOS 13 及以上 · M 系列与 Intel · 未经 Apple 公证<br>
  <a href="https://chingz0509.github.io/Memora/">官网与安装说明</a> · <a href="https://github.com/chingz0509/Memora/releases/tag/v0.6.0">版本说明与校验值</a>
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

## 0.6.0 构建 14 · 整理与复用

- 从「工作」菜单新建分组，右键或多选后归类。一条记录可以加入多个分组。
- 「设置 → 历史记录」可单独加密保存收藏，查看容量占用，按时间或图片类型清理普通记录。
- ⇧ 回车使用纯文本，⌥ 回车使用原格式。多选后按 ⌘C 合并复制，也可以先选择顺序、分隔符或编辑结果。

[查看 0.6.0 操作说明](docs/guide.md)

## 0.5.3 构建 13 · 日常操作

- 按 ⌘E 编辑文字、链接、色值或已识别的图片文字，⌘ 回车复制修改后的内容，原记录保留。
- 点搜索框左侧的筛选图标按类型查找。按住 ⌘ 点选或 Shift 连选，⌘⌫ 确认后批量删除。
- 右键文件可打开单个文件、在访达中显示或复制路径。图片支持复制为 PNG、另存为 PNG 和预览放大。
- 右键绿点可暂停 5 分钟、30 分钟或 1 小时。可在「设置 → 通用」开启静默启动。

## 0.5.2 构建 12 · 剪贴板可靠性改进

- 连续复制时加快检查。搜索、选择和预览期间收到新内容，仍选中原来的卡片。
- 容量不足以接纳新内容时保留原记录。清空历史后跳过清空前尚未收录的内容。
- 取消最后一个收藏或工作标记后，重新计算普通记录保留期。存档解锁失败时暂停记录，可在历史记录设置里重试。
- 复制和直接粘贴有操作提示。未能发送粘贴指令时，请按提示手动粘贴。

## 0.5.1 检查更新

点击「设置 → 关于 → 检查更新」，或从面板「… → 软件更新」进入。自动检查默认关闭，开启后约每天检查一次 GitHub 上的公开发布（含预发布版）。发现新版可查看更新说明、跳过该构建或在浏览器中下载，安装仍需手动完成。升级前请保留需要的内容，再退出旧版并替换应用。

## 0.5.0 新功能

- **自动收录系统截图**　在「设置 → 隐私」开启后，记录期间用 ⇧⌘3 或 ⇧⌘4 新保存的截图也能在历史中找到。不改动原图和剪贴板。构建 10 新增，默认关闭。
- **区域截图**　按 ⌥⌘A 拖动框选，松开复制，Esc 取消。构建 9 新增，首次使用需允许屏幕录制。
- **本地 OCR**　搜索截图里的中英文，预览时可复制图片文字。
- **空格预览**　查看完整文字、图片和文件，用方向键切换。
- **⌘1–9**　快速使用当前结果中的前九张卡片，沿用直接粘贴设置。

## 由你决定记多久

默认退出即清空，包括收藏。加密保存全部时，普通记录默认保留 7 天，收藏和分组中的记录不过期。0.6.0 可仅保存收藏，未加星的记录退出即清空。Memora 不上传剪贴板内容，不收集使用统计。复制敏感信息前，请点绿点暂停记录。

由 [@chingz0509](https://github.com/chingz0509) 维护。反馈时请用示例内容复现问题，避免分享私人数据。

测试版免费使用。源码公开可查，暂未授予开源许可。
