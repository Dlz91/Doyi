<p align="center">
  <img src="docs/images/doyi.png" width="112" height="112" alt="Doyi’s paper sparrow on an apricot branch">
</p>

<h1 align="center">Doyi · 得宜</h1>

<p align="center">Choose which apps open your files and links.</p>

<p align="center">
  macOS 14+ · Apple Silicon / Intel · English / <a href="README.zh-CN.md">简体中文</a> · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <img src="docs/images/main-en.png" alt="Doyi’s Favorites view showing file types and their default apps" width="970">
</p>

## Why

Doyi ([దోయి](https://en.wiktionary.org/wiki/దోయి), *dōyi*) means “a pair” in Telugu. It’s a native macOS app for managing default apps. You can change how several file types or links open at once, switch defaults from the menu bar, and see which files and links each app handles.

The Chinese name 得宜 (*dé yí*) draws on [各得其宜](https://ctext.org/text.pl?if=gb&node=12546&show=parallel) from the *Xunzi*, the idea that each should have what suits them best. You decide which PDF reader or browser is the right match for you.

## Install

Download [Doyi.dmg](https://github.com/Dlz91/Doyi/releases/latest/download/Doyi.dmg) or the [ZIP from Releases](https://github.com/Dlz91/Doyi/releases/latest). Open the disk image or extract the ZIP, then drag `Doyi.app` to Applications.

### First launch

Doyi is ad hoc signed and **has not been notarized by Apple**. Verify the download before opening it. Stop if macOS reports damage or malware.

If macOS can’t verify the developer, try opening Doyi once, then choose **Open Anyway** in **System Settings → Privacy & Security**. See [Apple’s instructions](https://support.apple.com/en-us/102445).

Alternatively, for a verified copy in Applications, remove the quarantine attribute and reopen Doyi.

```sh
xattr -dr com.apple.quarantine "/Applications/Doyi.app"
```

## Features

- **Batch changes** — Select multiple file types or URL schemes and review the changes before applying them.
- **App replacement** — See what an app opens, review suggested replacements by type, and choose which defaults to switch.
- **Custom types** — Add extensions and URL schemes directly from an empty search result. Removing an entry from Doyi keeps its macOS default.
- **File inspection** — Drop a file into Doyi to compare the app that opens it with the default for its type.
- **Menu bar** — Switch default apps for favorite types. Automatic Lightweight Mode frees up memory when you close the window.
- **History** — Undo individual changes or a whole batch when a previous default exists.
- **Configuration** — Import and export preferences, favorites, custom types and default app assignments as JSON. Changes to default apps require separate confirmation.
- **Personalization** — Choose English or Simplified Chinese, switch between light and dark modes, and launch Doyi at login.

> [!WARNING]
> **Clear a default (experimental)** is off by default. For eligible custom extensions, Doyi backs up your associations before clearing the default and restarting Launch Services for your account. Opening files may be briefly interrupted. **You can’t undo this action from History.**

## Shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘, | Open Settings |
| ⌘F | Search types, schemes and apps |
| ⌘O | Inspect a file |
| ⌘N | Add an extension or URL scheme |
| ⌘A | Select all in the current list |
| ⌘R | Refresh |
| ⌃⌘S | Toggle the sidebar |

## Development

[![CI](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml/badge.svg)](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml)

Doyi uses Swift 6 and AppKit with no third-party runtime dependencies. Install Xcode or Command Line Tools with Swift 6, then run `make run` from the project root to build and open the app. To install it, quit Doyi and move `Doyi.app` to Applications.

[Contributing](CONTRIBUTING.md) · [Changelog](https://github.com/Dlz91/Doyi/releases) · [MIT License](LICENSE)
