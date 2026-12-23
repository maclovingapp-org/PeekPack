# Licences

PeekPack's own code and artwork: GPL-3.0 (see LICENSE). © 2026 Macloving, a Space Cherries LLC product.

| Dependency | Version | Licence | Used for | How it is included |
| --- | --- | --- | --- | --- |
| Red Hat Display, Red Hat Text, Red Hat Mono (Red Hat, Inc.) | master, Nov 2026 | SIL Open Font License 1.1 (`PeekPackKit/Resources/Fonts/OFL.txt`) | Interface and preview type | Font files bundled in PeekPackKit.framework |
| swift-markdown (Apple / Swift project) | 0.7.3 | Apache License 2.0 | Markdown parsing | Swift package, statically linked into PeekPackKit |
| swift-cmark (cmark-gfm fork) | via swift-markdown | BSD 2-Clause (cmark) / MIT (GFM extensions) | Markdown parsing underneath swift-markdown | Swift package |
| Yams (JP Simard) | 6.2.2 | MIT | YAML parsing | Swift package |
| LibYAML (inside Yams) | via Yams | MIT | YAML parsing | Swift package |
| libarchive | the copy in macOS (`/usr/lib/libarchive.2.dylib`) | BSD 2-Clause | Listing archives | Dynamically linked system library; PeekPack declares the functions it uses in its own header |
| MaclovingKit | 1.0.0 | MIT, https://github.com/maclovingapp-org/macloving-kit | About window, updates, onboarding | Swift package |
| Sparkle (via MaclovingKit) | 2.x | MIT | Updates | Framework embedded in the app |

No GPL, AGPL or paid dependencies. Syntax colouring, JSON, TOML, CSV, subtitle, log and notebook readers are
PeekPack's own code.
