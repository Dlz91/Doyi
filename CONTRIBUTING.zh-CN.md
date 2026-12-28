# 参与得宜开发

[English](CONTRIBUTING.md) · 简体中文

遇到问题时，请在 Issues 里附上得宜和 macOS 版本、涉及的扩展名或协议、复现步骤以及预期结果。截图和日志中请隐去个人路径、文件名和账号信息。

## 本地开发

准备一台运行 macOS 14 或更高版本的 Mac，安装带有 Swift 6 的 Xcode 或命令行工具。在项目根目录运行 `make run`，即可构建并打开完整的应用包。

| 目录 | 内容 |
| --- | --- |
| `Sources/Doyi/App` | 应用生命周期、轻量模式和主窗口状态 |
| `Sources/Doyi/Core` | 文件类型、应用声明、协议分组和本地化入口 |
| `Sources/Doyi/Services` | 系统读写、更改验证和历史记录 |
| `Sources/Doyi/Views` 与 `MenuBar` | AppKit 窗口、表格和菜单栏 |
| `Sources/Doyi/Resources` | 简体中文和英文文案 |
| `Tests` 与 `Tools` | 自动化检查、图标生成和打包脚本 |

## 提交拉取请求前

1. 让每次改动聚焦一个问题。修改默认应用写入逻辑时，使用 `SimulatedService` 补上回归测试。测试不得修改开发者的真实默认应用。
2. 新文案请同步更新两份 `Localizable.strings`，保持格式占位符的数量、类型和顺序一致。
3. 用 Swift 工具链自带的 `swift-format` 统一格式。运行 `make format` 后检查差异，再运行 `make lint`、`make check` 和 `make build`。
4. 涉及系统查询或 AppKit 交互时，在已登录桌面的 Mac 上运行 `make check-system`。这组检查会读取本机的应用关联，写入操作使用模拟服务。
5. 在 PR 里说明修改原因和验证结果。涉及界面变化时请提供截图。
