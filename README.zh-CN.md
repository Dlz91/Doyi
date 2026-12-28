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

前往 [GitHub Releases](https://github.com/Dlz91/Doyi/releases)，在 **Assets** 中下载得宜的安装包。打开 DMG 或解压 ZIP，将 `Doyi.app` 拖到「应用程序」文件夹。如果暂无安装包，可以[从源码安装](#从源码安装)。

### 首次打开

得宜目前使用临时签名，**尚未经过 Apple 公证**。首次打开时，如果 macOS 提示无法验证开发者，请先确认安装包来自本项目的 Releases 页面且未被篡改。如果系统提示应用已损坏或包含恶意软件，请停止安装。

推荐按 [Apple 的指引](https://support.apple.com/zh-cn/102445)操作。尝试打开得宜后，前往「系统设置 → 隐私与安全性」，找到得宜，点击「仍要打开」并确认。

也可以在终端执行以下命令，移除 `/Applications/Doyi.app` 及其内容的下载隔离标记，然后重新打开得宜。两种方式任选其一。

```sh
xattr -dr com.apple.quarantine "/Applications/Doyi.app"
```

## 从源码安装

在 macOS 14 或更高版本上，安装包含 Swift 6 的 Xcode 或命令行工具。下载并解压源码后，在项目根目录运行以下命令。

```sh
make run
```

构建完成后，得宜会自动打开。要安装到本机，先按 ⌘Q 退出得宜，再将项目根目录里的 `Doyi.app` 拖到「应用程序」文件夹即可。

## 批量更改默认应用

想用「预览」打开 JPEG、PNG 和 WebP 图片？

1. 在侧边栏选择「图片」，勾选这三种格式，点击「批量设置…」。
2. 选择「预览」。推荐列表会优先显示支持更多所选格式的应用。
3. 核对每一项的新旧应用，取消勾选想保留原设置的格式，点击「应用更改」。

如果你正准备换掉一个应用，可以在「按应用查看」里选中它，集中调整它负责的文件类型和链接协议。**全选只作用于当前列表**，也可以先搜索再全选。

macOS 可能会逐项请求确认。得宜在写入前会跳过默认应用已变化的项目，写入后会逐项检查结果。

## 日常使用

- **把文件拖进窗口**，就能比较这个文件实际使用的应用和同类文件的默认应用。两者不一致时，这个文件可能有独立的打开方式。
- 打开「**链接与协议**」，查找 `https`、`mailto` 或 `ssh`。当 `http` 和 `https` 使用同一应用时，得宜会将它们合并显示，确认时仍可分别选择。
- 点击**菜单栏的纸雀**，找到 `.pdf`，从子菜单里选择阅读器。菜单栏显示前 16 个常用类型，在主窗口中右键点击类型即可加入或移出常用。
- 打开「**更改记录**」，逐项或按批次撤销。得宜在本机保留最近 50 批记录。原本未设置默认应用的项目无法自动撤销。

### 关闭窗口后

得宜默认开启自动轻量模式。关闭主窗口后，得宜会释放窗口资源，保留菜单栏入口。在「显示」菜单里可以分别控制菜单栏图标和自动轻量模式。更改完成后，按 ⌘Q 可完全退出，已更改的默认应用仍然有效。

## 快捷键

| 快捷键 | 操作 |
| --- | --- |
| ⌘F | 搜索扩展名、协议或应用名称 |
| ⌘O | 选择文件并检查打开方式 |
| ⌘N | 添加文件扩展名或链接协议，查看当前设置 |
| ⌘A | 在类型列表中全选 |
| ⌘R | 刷新默认应用 |
| ⌃⌘S | 显示或隐藏侧边栏 |

## 开发

[![CI](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml/badge.svg)](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml)

得宜使用 Swift 6 和 AppKit，通过 `UTType` 识别文件类型，调用 `NSWorkspace` 查询和更改默认应用。项目没有第三方运行时依赖，常用类型和更改记录保存在本机。

- `make build` 构建同时支持 Apple Silicon 和 Intel 的 `Doyi.app`，并进行本地签名。
- `make check` 运行自动化检查，使用模拟数据测试批量设置、冲突处理和撤销。
- `make check-system` 额外检查本机类型、候选应用和界面交互。涉及修改默认应用的测试仍使用模拟服务。
- `make lint` 检查代码格式，`make format` 自动整理格式。
- `make package` 在 `dist/` 下生成 DMG、ZIP 和 SHA-256 校验文件。

欢迎查看[贡献指南](CONTRIBUTING.zh-CN.md)和[更新记录](https://github.com/Dlz91/Doyi/releases)。

## 许可

本项目采用 [MIT 许可证](LICENSE)。
