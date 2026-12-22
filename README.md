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
  在 Mac 上按 <kbd>⇧⌘V</kbd>，找回之前复制的文字、链接、图片和文件。
</p>

<p align="center">
  <strong><a href="https://github.com/chingz0509/Memora/releases/download/v0.8.0/Memora-0.8.0-Build29-Universal.zip">免费下载 Memora 0.8.0 通用测试版</a></strong> · 构建 29 · ZIP · 9.2 MB<br>
  macOS 13 及以上 · Apple 芯片与 Intel Mac · 简体中文界面<br>
  <a href="https://chingz0509.github.io/Memora/">官网</a> ·
  <a href="https://github.com/chingz0509/Memora/releases/tag/v0.8.0">本版说明与校验值</a> ·
  <a href="https://github.com/chingz0509/Memora/releases">全部版本</a>
</p>

> **安装前请注意**　测试版使用本地临时签名，未经 Apple 公证。如果 macOS 阻止打开，请暂停安装并查看[安装说明](https://chingz0509.github.io/Memora/#security)。尚未在 macOS 13 或 Intel 真机上验证。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/history-dark.png">
  <img src="docs/assets/history.png" width="100%" alt="Memora 示例面板，依次展示富士山照片、东京旅行清单、链接、色值和 PDF 文件">
</picture>

<details>
<summary>观看 8 秒演示 · 搜索、收藏、再次找回</summary>

![在示例中搜索「东京」，按 ⌘D 收藏旅行清单，再切换到收藏查看](docs/assets/demo.gif)

</details>

## 试试找回上一条

1. 解压下载包，把 Memora 拖到「应用程序」并打开。首次打开可以先试用示例，示例模式不会读写系统剪贴板。
2. 点「开启记录」，复制「周六看展」，等一秒，再复制「下午三点」。
3. 按 <kbd>⇧⌘V</kbd> 或点菜单栏的 **M**，搜「看展」。选中「周六看展」，按 <kbd>回车</kbd> 粘贴到刚才的应用。

首次直接粘贴时，可授权后再按回车，也可选「这次仅复制」，回到原应用按 <kbd>⌘V</kbd>。只想复制可按 <kbd>⌘C</kbd>。如果已关闭直接粘贴，按回车复制后再到目标位置按 <kbd>⌘V</kbd>。

## 常用操作与快捷键

| 想做什么 | 怎么操作 |
| --- | --- |
| 查找记录 | 按 <kbd>⌘F</kbd>，输入 bei京dx 找到「北京大学」，也可搜「昨天的截图 订单」。 |
| 预览内容 | 按 <kbd>⌘Y</kbd> 查看完整文字、图片或文件。按 <kbd>⌘1–9</kbd> 快速使用对应编号的结果。 |
| 搜索截图里的文字 | 按 <kbd>⌥⌘A</kbd> 框选截图，按 <kbd>⌘↩</kbd> 复制识别结果。首次截图需要屏幕录制权限。 |
| 复制命中行 | 搜到图片后按 <kbd>⌘Y</kbd> 在原图定位，点「复制命中行」。 |
| 提取信息 | 预览文字或图片，点选电话、邮箱、链接、金额或二维码内容即可复制。 |
| 隐藏敏感预览 | 打开「… → 隐私中心」管理。默认开启，仍可能漏判。 |
| 整理常用内容 | 按 <kbd>⌘P</kbd> 置顶、<kbd>⌘D</kbd> 收藏，也可以添加可搜索的备注，按项目分组。 |
| 编辑文字与切换格式 | 按 <kbd>⌘E</kbd> 编辑。在列表中按 <kbd>⇧ 回车</kbd> 使用纯文本，按 <kbd>⌥ 回车</kbd> 保留原格式。 |
| 一次使用多条 | 按住 ⌘ 点选多条，按 <kbd>⌘C</kbd> 合并复制文字。也可以启动顺序粘贴，按 <kbd>⌃⌥⌘V</kbd> 逐条继续。 |

[全部快捷键](docs/guide.md#常用快捷键) · [使用指南](docs/guide.md) · [从源码构建](docs/development.md)

## 由你决定保留哪些内容

首次开启记录时默认「保存在这台 Mac」，重开后还能找回历史。也可选择只保留收藏或退出时清空。复制敏感信息前，点绿点暂停记录，也可以提前排除指定应用。

Memora 不收集使用统计。检查更新时会访问 GitHub，自动检查默认关闭。获取网页标题或图标前会先征求你的确认，再访问所选网址。详见[隐私与存储](docs/privacy.md)。

---

由 [@chingz0509](https://github.com/chingz0509) 维护。[反馈问题](https://github.com/chingz0509/Memora/issues/new)时请用示例内容复现，避免分享私人数据。

测试版免费使用。源码公开可查，暂未授予开源许可。
