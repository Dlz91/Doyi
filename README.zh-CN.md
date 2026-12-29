<p align="center">
  <img src="docs/images/doyi.png" width="112" height="112" alt="得宜的杏枝纸雀图标">
</p>

<h1 align="center">Doyi · 得宜</h1>

<p align="center">
  让文件与链接各得其宜。
</p>

<p align="center">
  macOS 14+ · Apple Silicon / Intel · 简体中文 / <a href="README.md">English</a> · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <img src="docs/images/main.png" alt="得宜的常用页面，按文件类型列出扩展名和当前默认应用" width="970">
</p>

## 缘起

Doyi（[దోయి](https://en.wiktionary.org/wiki/దోయి)，dōyi）在泰卢固语里是「一对」的意思。它是一款原生 macOS 默认应用管理工具，支持批量设置文件和链接的打开方式，从菜单栏切换默认应用，也能按应用查看它负责打开哪些文件和链接。

中文名「得宜」取意于[《荀子·正论》](https://ctext.org/text.pl?if=gb&node=12546&show=parallel)中的「各得其宜」。用哪款阅读器打开 PDF，用哪个浏览器看网页，最合适的搭配由你来定。

## 下载安装

下载 [Doyi.dmg](https://github.com/Dlz91/Doyi/releases/latest/download/Doyi.dmg) 或 [Releases 中的 ZIP](https://github.com/Dlz91/Doyi/releases/latest)，打开磁盘映像或解压 ZIP，将 `Doyi.app` 拖入「应用程序」。

### 首次打开

得宜使用临时签名，**尚未经过 Apple 公证**。请先确认安装包来自本项目且未被篡改。如果 macOS 提示应用已损坏或包含恶意软件，请停止安装。

首次打开 Doyi 时，如果 macOS 提示无法验证开发者，请按 [Apple 的指引](https://support.apple.com/zh-cn/102445)前往「系统设置 → 隐私与安全性」，选择「仍要打开」。

也可以在确认安装包可信后，执行以下命令移除下载隔离标记，再重新打开得宜。

```sh
xattr -dr com.apple.quarantine "/Applications/Doyi.app"
```

## 功能特性

- **批量设置** — 为多种文件类型和链接协议批量设置默认应用，提交前可逐项确认。
- **智能替换** — 查看一款应用负责打开的文件和链接，按类型推荐替代应用，支持逐项调整。
- **自定义类型** — 搜索无结果时可直接添加扩展名或链接协议。移除手动记录不影响系统默认应用。
- **检查文件** — 拖入文件，对比它实际使用的应用与同类文件的默认应用。
- **菜单栏** — 快速切换常用类型的默认应用。开启自动轻量模式后，关闭窗口即可释放内存。
- **更改记录** — 支持逐项或按批次撤销，原本没有默认应用的项目除外。
- **配置迁移** — 通过 JSON 导入导出偏好设置、常用项目、自定义类型和默认应用。更改默认应用需单独确认。
- **个性化** — 支持中英文切换、深浅外观和登录时启动。

> [!WARNING]
> **解除系统关联（实验性）** 默认关闭，仅适用于符合条件的自定义扩展名。得宜会先备份系统关联，再清除指定扩展名的默认应用并重启当前用户的启动服务。期间打开文件可能短暂受影响。**此操作无法通过「更改记录」撤销。**

## 快捷键

| 快捷键 | 操作 |
| --- | --- |
| ⌘, | 打开设置 |
| ⌘F | 搜索扩展名、协议或应用名称 |
| ⌘O | 选择文件并检查打开方式 |
| ⌘N | 添加文件扩展名或链接协议，查看当前设置 |
| ⌘A | 在类型列表中全选 |
| ⌘R | 刷新默认应用 |
| ⌃⌘S | 显示或隐藏侧边栏 |

## 开发

[![CI](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml/badge.svg)](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml)

得宜使用 Swift 6 和 AppKit 开发，无第三方运行时依赖。安装带有 Swift 6 的 Xcode 或命令行工具后，在项目根目录执行 `make run` 即可构建并打开应用。如需安装，退出得宜后将 `Doyi.app` 移到「应用程序」。

[贡献指南](CONTRIBUTING.zh-CN.md) · [更新记录](https://github.com/Dlz91/Doyi/releases) · [MIT 许可证](LICENSE)
