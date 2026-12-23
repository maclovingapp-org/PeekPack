# Working on PeekPack

## What it previews

| Type | Extension | How it is shown |
| --- | --- | --- |
| Source code (about 70 languages: Swift, Python, JavaScript, TypeScript, Go, Rust, C, C++, Java, Kotlin, Ruby, PHP, shell, SQL, CSS, and more) | PeekPack Code | Coloured text, line numbers, optional wrapping |
| Markdown | PeekPack Markdown | Rendered (headings, lists, tables, task lists, code blocks, local images) or Source |
| JSON, JSON Lines, YAML, TOML, XML, property lists | PeekPack Data | Tree or Text; a broken file shows its error and the text with the line marked |
| CSV, TSV | PeekPack Tables | Table with a frozen header and row numbers; delimiter and encoding detected |
| ZIP, tar, gzip, bzip2, xz, 7-Zip, RAR (and cpio, XAR, JAR) | PeekPack Archives | Folders and files with sizes and dates, without unpacking; encrypted archives say so |
| Subtitles (SRT, WebVTT, SBV), logs, Jupyter notebooks | PeekPack Text | Cues with times; logs with levels set apart; notebook cells with saved outputs |

`docs/CapabilityMatrix.md` lists every content type, what was tested in Finder, and what macOS keeps for
itself (for example `.ts`, which macOS reads as video).

## Architecture

```
Packages/PeekPackCore   Swift package, no interface code: type detection, text decoding (encodings, binary
                        detection, limits), the syntax scanner and its ~70 language tables, readers for
                        JSON, TOML, YAML (Yams), XML, property lists, CSV (memory-mapped, lazily indexed),
                        archives (system libarchive), subtitles, logs and notebooks, and the shared settings.
PeekPackKit             Framework shared by the app and the extensions: design tokens and fonts, preview
                        themes, renderers (TextKit attributed text for code, Markdown and notebooks; outline
                        and table views for data, CSV and archives), PreviewViewController, Quick Look glue
                        and the thumbnail renderer.
Extensions/Preview*     Six view-based Quick Look preview extensions (QLPreviewingController). Each is one
                        line of Swift; they differ only in the content types their Info.plist lists.
Extensions/Thumbnails   The Quick Look thumbnail extension (QLThumbnailProvider).
App                     The host app (SwiftUI): Specimens, Setting, Proof, Extensions; MaclovingKit for the
                        About window, updates, onboarding and (if chosen) membership.
script/generate-types.py  One list of content types → every Info.plist and the app's extension table.
```

Rendering is native: TextKit 1 attributed text and AppKit table and outline views, no web view. Settings travel
from the app to the extensions through the App Group's defaults, as one versioned JSON value.

## Permissions and privacy

No macOS privacy permissions. Everything is sandboxed; the extensions read only the file Quick Look gives them
(and, for Markdown, images next to it). Nothing in a file is run: no scripts, no notebook execution, no remote
images. Only the app uses the network, for update checks. Details: `docs/Permissions.md`.

## Data locations

- Settings: the App Group container, `~/Library/Group Containers/YOURTEAMID.com.macloving.peekpack/`, defaults key
  `PeekPackSettings`. A damaged value is kept beside it as `PeekPackSettings.damaged` and the defaults are used.
- Onboarding state: the app's own defaults. Nothing else is stored.

## Build, test, run

```bash
script/make-fixtures.py
```

```bash
script/build_and_run.sh
```

```bash
script/test.sh
```

`script/build_and_run.sh --release` builds the Release configuration.

## Performance

Measured on 13–14 Nov 2026 on an M5 Pro while about 25 other builds were running on the same Mac, so these are
upper bounds. `PEEKPACK_BENCHMARK=<folder>` reruns the first four (files from `script/make-fixtures.py --large`).

| What | Target | Measured |
| --- | --- | --- |
| 1 MB Swift file read, coloured and laid out (Release) | 150 ms | 84–140 ms |
| 50 MB CSV, first rows on screen (Release) | 300 ms | 43–79 ms |
| 500 MB log, first part on screen (Release) | | 84 ms |
| Peak footprint with all three large files in one process (Release) | 120 MB | 73 MB |
| App window on screen after `open` (Debug, cold) | | 433 ms |
| App idle CPU with the main window open (Debug) | | 0.0% |
| App footprint with the main window open (Debug) | | 66 MB |

## Troubleshooting

- **A file still shows macOS's plain preview.** Open PeekPack once from Applications, then check System
  Settings › General › Login Items & Extensions › Quick Look that the PeekPack previews are on. Quick Look
  caches extensions: `qlmanage -r` (or logging out) makes it look again.
- **A type shows the system preview on purpose.** It is turned off in PeekPack's Specimens, or macOS keeps it
  for itself (see the capability matrix).
- **Markdown images are missing.** Only images stored next to the file (or at an absolute path) are shown;
  online images are never loaded.
- **A big file is cut short.** Code and logs show their first 2 MB, data files over 6 MB are shown as text, and
  the header says so.
