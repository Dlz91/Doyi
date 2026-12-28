# Contributing to Doyi

English · [简体中文](CONTRIBUTING.zh-CN.md)

When reporting a bug, include your Doyi and macOS versions, the affected file extension or URL scheme, steps to reproduce, and what you expected to happen. Remove personal paths, filenames, and account details from screenshots and logs.

## Local development

On macOS 14 or later, install Xcode or Command Line Tools with Swift 6. Run `make run` from the project root to build and open the app.

| Directory | Contents |
| --- | --- |
| `Sources/Doyi/App` | App lifecycle, lightweight mode, and window state |
| `Sources/Doyi/Core` | File types, app declarations, URL scheme grouping, and localization |
| `Sources/Doyi/Services` | Reading, changing, and verifying defaults, plus change history |
| `Sources/Doyi/Views` and `Sources/Doyi/MenuBar` | AppKit windows, tables, and menu bar |
| `Sources/Doyi/Resources` | English and Simplified Chinese strings |
| `Tests` and `Tools` | Automated checks, icon generation, and packaging scripts |

## Before opening a pull request

1. Keep each change focused. When changing how Doyi sets defaults, add a regression test using `SimulatedService`. Tests must leave the Mac’s actual defaults untouched.
2. Update both `Localizable.strings` files together. Keep format arguments in the same order and use matching types.
3. Run `make format` with the Swift toolchain’s built-in `swift-format`, review the diff, then run `make lint`, `make check`, and `make build`.
4. For system queries or AppKit interactions, run `make check-system` in a logged-in macOS desktop session. It reads local associations and simulates writes.
5. Explain the reason for the change and how you tested it. Include screenshots for UI changes.
