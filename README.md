<p align="center">
  <a href="https://macloving.app/apps/peekpack"><img src="docs/icon.png" width="128" height="128" alt="PeekPack app icon"></a>
</p>

<h1 align="center">PeekPack for Mac</h1>

<p align="center"><strong>Press space in Finder and see code in colour, Markdown as a page, data as a tree and what is inside an archive.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/peekpack"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/peekpack">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

Quick Look previews and Finder thumbnails for code, Markdown, data files, tables, archives, subtitles, logs and notebooks.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

PeekPack adds previews to Quick Look for the files macOS shows as plain text or not at all. Select a file in Finder and press space: source code appears in colour with line numbers, Markdown is set as a page, JSON, YAML, TOML, XML and property lists open as a tree, TSV files as a table, and archives list their folders and files without being unpacked.

A small app lets you choose the theme, the code font and the size, turn any file type off so macOS shows its own preview again, and proof any file to see it the way Quick Look will. Previews never run anything in a file and never go online.

Use it to:

- Read a source file in colour without opening an editor
- Check what is inside a .zip, .tar or .7z before you unpack it
- Browse a large JSON or YAML file as a tree you can fold
- See a broken data file's error with the line marked
- Read subtitles, logs and saved notebook output from Finder

## Features

- **Code in colour:** About 70 languages with syntax colours, line numbers and optional wrapping of long lines.
- **Markdown set as a page:** Headings, lists, tables, task lists, code blocks and images stored next to the file. Switch to the source at any time.
- **Data as a tree:** JSON, JSON Lines, YAML, TOML, XML and property lists as a tree or as text. A file that won't parse shows its error and the text with the line marked.
- **Tables:** TSV and CSV with a frozen header and row numbers; the delimiter and text encoding are detected. Finder keeps its own CSV preview, so CSV tables show in PeekPack's Proof.
- **Archive contents:** Folders and files with sizes and dates for .zip, .tar, .gz, .bz2, .xz, .7z, .rar and more, read without unpacking. Encrypted archives say so.
- **Subtitles, logs and notebooks:** Subtitle cues with their times, logs with levels set apart, and notebook cells with their saved outputs.
- **Finder thumbnails:** File icons become small pages that show the start of the file, with a badge for its type.
- **Five themes, four fonts:** Specimen, Newsprint, Blueprint, Garden and Ink, each with a light and dark version that follow your Mac. Sizes from 9 to 24 points.
- **Turn types off:** Switch off any file type and macOS shows its own preview for it again.
- **Proof any file:** Drop a file on the window to see the preview Quick Look will show, with your settings. Nothing is changed or uploaded.

## Install

1. [Download PeekPack](https://macloving.app/download/peekpack) from macloving.app.
2. Open the disk image and drag PeekPack to Applications.
3. Open it. PeekPack checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- Open PeekPack once from Applications to start its previews.
- macOS keeps its own previews for CSV files, .ts files (read as video), HTML, SVG and plain .txt.

## Privacy

- **Network:** Only the app goes online, to check for updates. The Quick Look previews have no network access and never load remote images.
- **Your data:** Previews read only the file Quick Look gives them, plus images a Markdown file points to. To show those, macOS gives the Markdown preview read-only access to your files. Nothing is run, collected or sent, and there is no telemetry. Your settings stay on your Mac.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Does PeekPack need any permissions?

No. It asks for no macOS privacy permissions. Its previews start once PeekPack is in Applications and has been opened, and each one can be turned off in System Settings.

### Why does a CSV file still show the macOS preview?

macOS always uses its own previewer for CSV files in Finder. PeekPack's table for CSV is available in the app's Proof area, and TSV files get PeekPack's table in Finder.

### Can a preview run code or scripts in a file?

No. Previews only read the file. Scripts are never run, notebooks are never executed and remote images are never loaded.

### What happens with very large files?

Code and logs show their first 2 MB and data files over 6 MB are shown as text. The header says when a file is cut short.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/PeekPack.git
cd PeekPack
open PeekPack.xcodeproj
```

Pick the **PeekPack** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/PeekPack/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [Linkhound](https://github.com/maclovingapp-org/Linkhound): Crawl your website the way a search engine does and find broken links, redirects and weak pages.
- [MegaDB](https://github.com/maclovingapp-org/MegaDB): Open 50 GB CSVs, SQL dumps, SQLite, DuckDB, Parquet, JSON, and Excel files in a fast native table.
- [RepliClaude](https://macloving.app/apps/repliclaude): Run several Claude Desktop environments side by side.

See [all apps](https://macloving.app/apps).

## License

PeekPack is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and PeekPack names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
