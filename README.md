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

Download the DMG or ZIP from [GitHub Releases](https://github.com/Dlz91/Doyi/releases). Open the disk image or extract the archive, then drag `Doyi.app` to Applications. If a download is unavailable, [build from source](#build-from-source).

### First launch

Doyi is ad hoc signed and **has not been notarized by Apple**. If macOS cannot verify the developer, proceed only if you trust the source and have checked the download. Stop if macOS reports damage or malware.

After attempting to open Doyi, go to **System Settings → Privacy & Security** and choose **Open Anyway** for Doyi. See [Apple’s instructions](https://support.apple.com/en-us/102445).

Alternatively, the following command removes the download quarantine attribute from Doyi and its contents. Use it only for a trusted copy installed in Applications, then open Doyi again.

```sh
xattr -dr com.apple.quarantine "/Applications/Doyi.app"
```

## Build from source

Install Xcode or Command Line Tools with Swift 6 on macOS 14 or later. From the project root, run the following command.

```sh
make run
```

To install the resulting app, quit Doyi with ⌘Q and move `Doyi.app` to Applications.

## Change several defaults

1. Open **Images** and select JPEG, PNG and WebP. Click **Change All…**.
2. Choose Preview. Doyi ranks suggested apps by how many selected types they support.
3. Review each change, uncheck any formats you want to keep, and click **Apply Changes**.

Switching away from an app? Open **Applications** and select it to see all the file types and links it handles. **Select All** applies only to the current list, including filtered search results.

macOS may ask for confirmation for each change. Doyi skips defaults that changed elsewhere before writing and checks each result afterward.

## Everyday use

- Drag a file into Doyi to compare the app that opens that file with the default for its type.
- Open **URL Schemes** to manage links such as `https`, `mailto` and `ssh`. Related schemes with the same default app appear together. You can review each one separately.
- Click the sparrow in the menu bar to switch defaults for the first 16 favorites. Right-click a type in the main window to add or remove it.
- Open **History** to undo individual changes or a batch. Doyi keeps the last 50 batches locally. An item with no previous default cannot be restored automatically.

### When you close the window

Automatic Lightweight Mode is on by default. Close the window to release its resources and keep the menu bar icon. The View menu controls both settings. Quit with ⌘Q at any time outside an active change. Your defaults stay in place.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| ⌘F | Search types, schemes and apps |
| ⌘O | Inspect a file |
| ⌘N | Add an extension or URL scheme |
| ⌘A | Select all in the current list |
| ⌘R | Refresh |
| ⌃⌘S | Toggle the sidebar |

## Development

[![CI](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml/badge.svg)](https://github.com/Dlz91/Doyi/actions/workflows/ci.yml)

Doyi uses Swift 6, AppKit, `UTType` and `NSWorkspace`. It has no third-party runtime dependencies. Favorites and change history stay on your Mac.

- `make build` builds an ad hoc signed universal app.
- `make check` runs the automated checks with simulated writes.
- `make check-system` also checks local associations and AppKit interactions. It never writes to your system defaults for file types or URL schemes.
- `make lint` checks formatting. Use `make format` to apply it.
- `make package` creates a DMG, ZIP and SHA-256 checksums in `dist/`.

[Contributing](CONTRIBUTING.md) · [Changelog](https://github.com/Dlz91/Doyi/releases) · [MIT License](LICENSE)
