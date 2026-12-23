#!/usr/bin/env python3 -I
"""Writes every Info.plist in PeekPack, and the Swift table the app shows, from one list of types.

Quick Look picks an extension by content type (UTI), so each preview extension lists the types it
takes, and the app imports a type for every file name extension macOS doesn't know. Change the
lists here, run `script/generate-types.py`, then `xcodegen`. docs/CapabilityMatrix.md explains
what macOS keeps for itself.
"""
import os
import plistlib

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
PREFIX = "com.macloving.peekpack.type."

# Types macOS (or common apps) already declare, per family.
SYSTEM = {
    "Code": [
        "public.source-code", "public.script", "public.shell-script", "public.bash-script", "public.zsh-script", "public.csh-script",
        "public.swift-source", "public.objective-c-source", "public.objective-c-plus-plus-source", "public.c-source",
        "public.c-header", "public.c-plus-plus-source", "public.c-plus-plus-header", "com.sun.java-source",
        "com.netscape.javascript-source", "com.microsoft.typescript", "public.python-script", "public.ruby-script",
        "public.php-script", "public.perl-script", "com.apple.applescript.text", "org.iso.sql", "public.protobuf-source",
        "public.css", "public.make-source", "public.patch-file", "public.assembly-source", "public.fortran-source",
        "public.fortran-90-source", "public.fortran-95-source", "public.pascal-source", "public.ada-source",
        "org.khronos.glsl-source", "org.khronos.glsl.fragment-shader", "org.khronos.glsl.vertex-shader", "com.apple.metal",
        "com.microsoft.hlsl", "com.microsoft.ini", "com.apple.xcode.configsettings", "com.apple.xcode.strings-text",
        "com.apple.rez-source", "public.lex-source", "public.yacc-source", "com.apple.dt.playground",
    ],
    "Markdown": ["net.daringfireball.markdown", "public.markdown"],
    "Data": [
        "public.json", "public.ndjson", "public.geojson", "public.yaml", "public.toml", "public.xml",
        "com.apple.property-list", "com.apple.xml-property-list", "com.apple.binary-property-list",
        "com.apple.xcode.entitlements-property-list", "com.apple.xcode.privacy-manifest", "com.apple.dt.document.scheme",
        "com.apple.interfacebuilder.document.cocoa", "com.apple.InterfaceBuilder3.Storyboard.XIB",
    ],
    "Tables": ["public.comma-separated-values-text", "public.tab-separated-values-text", "public.utf8-tab-separated-values-text"],
    "Archives": [
        "public.zip-archive", "public.tar-archive", "org.gnu.gnu-zip-archive", "org.gnu.gnu-zip-tar-archive", "public.bzip2-archive",
        "public.tar-bzip2-archive", "org.tukaani.xz-archive", "org.tukaani.tar-xz-archive", "org.7-zip.7-zip-archive",
        "com.rarlab.rar-archive", "public.cpio-archive", "com.apple.xar-archive", "com.sun.java-archive", "public.lzma-archive",
        "org.tukaani.lzma-archive", "com.facebook.zstandard-archive",
    ],
    "Text": ["com.firecore.fileformat.srt", "public.srt", "org.w3.webvtt", "com.apple.log", "public.log", "org.jupyter.ipynb"],
}

# Types PeekPack imports for extensions macOS doesn't declare: (id suffix, description, extensions, conforms to, family).
SOURCE = ["public.source-code", "public.plain-text"]
SCRIPT = ["public.script", "public.plain-text"]
IMPORTED = [
    ("csharp", "C# source", ["cs", "csx"], SOURCE, "Code"),
    ("kotlin", "Kotlin source", ["kt", "kts"], SOURCE, "Code"),
    ("scala", "Scala source", ["scala", "sc", "sbt"], SOURCE, "Code"),
    ("groovy", "Groovy source", ["groovy", "gradle", "gvy"], SOURCE, "Code"),
    ("go", "Go source", ["go"], SOURCE, "Code"),
    ("rust", "Rust source", ["rs"], SOURCE, "Code"),
    ("zig", "Zig source", ["zig", "zon"], SOURCE, "Code"),
    ("nim", "Nim source", ["nim", "nims", "nimble"], SOURCE, "Code"),
    ("d", "D source", ["d", "di"], SOURCE, "Code"),
    ("dart", "Dart source", ["dart"], SOURCE, "Code"),
    ("javascript-module", "JavaScript source", ["cjs", "jsx"], SOURCE, "Code"),
    ("typescript-module", "TypeScript source", ["mts", "cts"], SOURCE, "Code"),
    ("python-stub", "Python source", ["pyi", "pyw", "pyx"], SCRIPT, "Code"),
    ("lua", "Lua script", ["lua", "luau", "rockspec"], SCRIPT, "Code"),
    ("julia", "Julia source", ["jl"], SOURCE, "Code"),
    ("haskell", "Haskell source", ["hs", "lhs"], SOURCE, "Code"),
    ("ocaml", "OCaml source", ["ml", "mli"], SOURCE, "Code"),
    ("fsharp", "F# source", ["fsx", "fsi"], SOURCE, "Code"),
    ("elixir", "Elixir source", ["ex", "exs", "heex"], SOURCE, "Code"),
    ("erlang", "Erlang source", ["erl", "hrl"], SOURCE, "Code"),
    ("clojure", "Clojure source", ["clj", "cljs", "cljc", "edn"], SOURCE, "Code"),
    ("lisp", "Lisp source", ["lisp", "lsp", "el", "scm", "ss", "rkt", "fnl"], SOURCE, "Code"),
    ("elm", "Elm source", ["elm"], SOURCE, "Code"),
    ("crystal", "Crystal source", ["cr"], SOURCE, "Code"),
    ("fish", "Fish script", ["fish"], SCRIPT, "Code"),
    ("powershell", "PowerShell script", ["ps1", "psm1", "psd1"], SCRIPT, "Code"),
    ("batch", "Batch file", ["bat", "cmd"], SCRIPT, "Code"),
    ("graphql", "GraphQL", ["graphql", "gql", "graphqls"], SOURCE, "Code"),
    ("thrift", "Thrift IDL", ["thrift"], SOURCE, "Code"),
    ("vue", "Vue component", ["vue"], SOURCE, "Code"),
    ("svelte", "Svelte component", ["svelte", "astro"], SOURCE, "Code"),
    ("scss", "Sass style sheet", ["scss", "sass"], SOURCE, "Code"),
    ("less", "Less style sheet", ["less"], SOURCE, "Code"),
    ("config", "Configuration file", ["conf", "properties", "env", "editorconfig", "npmrc", "gitconfig"], ["public.plain-text"], "Code"),
    ("cmake", "CMake script", ["cmake"], SOURCE, "Code"),
    ("nix", "Nix expression", ["nix"], SOURCE, "Code"),
    ("hcl", "Terraform configuration", ["tf", "tfvars", "hcl", "nomad"], SOURCE, "Code"),
    ("asm", "Assembly source", ["asm", "nasm"], SOURCE, "Code"),
    ("verilog", "Verilog source", ["v", "sv", "svh", "vh"], SOURCE, "Code"),
    ("vhdl", "VHDL source", ["vhd", "vhdl"], SOURCE, "Code"),
    ("tcl", "Tcl script", ["tcl", "tk", "itcl"], SCRIPT, "Code"),
    ("solidity", "Solidity source", ["sol"], SOURCE, "Code"),
    ("shader", "Shader source", ["wgsl", "vert", "frag", "geom", "comp", "shader", "cginc"], SOURCE, "Code"),
    ("latex", "LaTeX document", ["tex", "sty", "cls", "bib", "ltx"], ["public.plain-text"], "Code"),
    ("vim", "Vim script", ["vim", "vimrc"], SCRIPT, "Code"),
    ("awk", "Awk script", ["awk"], SCRIPT, "Code"),
    ("visual-basic", "Visual Basic source", ["vb", "vbs", "bas"], SOURCE, "Code"),
    ("cobol", "COBOL source", ["cob", "cbl", "cpy"], SOURCE, "Code"),
    ("gleam", "Gleam source", ["gleam"], SOURCE, "Code"),
    ("dockerfile", "Dockerfile", ["dockerfile", "containerfile"], ["public.plain-text"], "Code"),
    ("markdown-variant", "Markdown document", ["mdx", "rmd", "rmarkdown", "mdown", "mkd", "mkdn"], ["public.plain-text"], "Markdown"),
    ("json-variant", "JSON with comments or lines", ["jsonc", "json5", "jsonl", "webmanifest", "har", "jsonld", "topojson", "avsc"], ["public.json"], "Data"),
    ("xml-variant", "XML document", ["xsd", "xsl", "xslt", "rss", "atom", "xaml", "kml", "gpx", "opml", "xliff", "xlf", "csproj", "resx"], ["public.xml"], "Data"),
    ("tsv-variant", "Delimited text", ["tab", "psv"], ["public.delimited-values-text"], "Tables"),
    ("subtitles-sbv", "SBV subtitles", ["sbv"], ["public.plain-text"], "Text"),
    ("output-log", "Output log", ["out", "err"], ["public.log", "public.plain-text"], "Text"),
]

# Jupyter's own identifier, imported in case no installed app declares it.
EXTRA_IMPORTS = [
    ("org.jupyter.ipynb", "Jupyter notebook", ["ipynb"], ["public.plain-text"]),
    ("com.firecore.fileformat.srt", "SubRip subtitles", ["srt"], ["public.plain-text"]),
    ("org.w3.webvtt", "WebVTT subtitles", ["vtt", "webvtt"], ["public.plain-text"]),
    ("org.7-zip.7-zip-archive", "7-Zip archive", ["7z"], ["public.data", "public.archive"]),
    ("com.rarlab.rar-archive", "RAR archive", ["rar"], ["public.data", "public.archive"]),
    ("org.tukaani.xz-archive", "XZ archive", ["xz", "txz"], ["public.data", "public.archive"]),
]

FAMILIES = [
    # (target, display name, family key in Swift)
    ("PreviewCode", "PeekPack Code", "Code", "code"),
    ("PreviewMarkdown", "PeekPack Markdown", "Markdown", "markdown"),
    ("PreviewData", "PeekPack Data", "Data", "data"),
    ("PreviewTables", "PeekPack Tables", "Tables", "table"),
    ("PreviewArchives", "PeekPack Archives", "Archives", "archive"),
    ("PreviewText", "PeekPack Text", "Text", "text"),
]


def family_types(key):
    types = list(SYSTEM[key])
    types += [PREFIX + suffix for suffix, _, _, _, fam in IMPORTED if fam == key]
    return types


def version_keys(plist):
    plist.update({
        "CFBundleDevelopmentRegion": "en",
        "CFBundleExecutable": "$(EXECUTABLE_NAME)",
        "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
        "CFBundleInfoDictionaryVersion": "6.0",
        "CFBundleShortVersionString": "$(MARKETING_VERSION)",
        "CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
        "LSMinimumSystemVersion": "$(MACOSX_DEPLOYMENT_TARGET)",
        "NSHumanReadableCopyright": "© 2026 Macloving, a Space Cherries LLC product. All rights reserved.",
    })


def write_plist(rel, plist):
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        plistlib.dump(plist, f, sort_keys=True)


def main():
    imports = []
    for suffix, description, exts, conforms, _ in IMPORTED:
        imports.append({
            "UTTypeIdentifier": PREFIX + suffix,
            "UTTypeDescription": description,
            "UTTypeConformsTo": conforms,
            "UTTypeTagSpecification": {"public.filename-extension": exts},
        })
    for identifier, description, exts, conforms in EXTRA_IMPORTS:
        imports.append({
            "UTTypeIdentifier": identifier,
            "UTTypeDescription": description,
            "UTTypeConformsTo": conforms,
            "UTTypeTagSpecification": {"public.filename-extension": exts},
        })

    viewable = sorted({t for key in SYSTEM for t in family_types(key)})
    app = {
        "CFBundleName": "PeekPack",
        "CFBundleDisplayName": "PeekPack",
        "CFBundlePackageType": "APPL",
        "CFBundleIconFile": "AppIcon",
        "CFBundleIconName": "AppIcon",
        "LSApplicationCategoryType": "public.app-category.developer-tools",
        "NSPrincipalClass": "NSApplication",
        "NSSupportsAutomaticTermination": True,
        "NSSupportsSuddenTermination": True,
        "SUEnableInstallerLauncherService": True,
        "UTImportedTypeDeclarations": imports,
        # PeekPack can open these to proof them, but never asks to be their default app.
        "CFBundleDocumentTypes": [{
            "CFBundleTypeName": "Files PeekPack previews",
            "CFBundleTypeRole": "Viewer",
            "LSHandlerRank": "None",
            "LSItemContentTypes": viewable,
        }],
    }
    # Sparkle (through MaclovingKit). An empty SUPublicEDKey stops Sparkle from starting and shows an alert
    # at every launch, so the key is only written once Config/Version.xcconfig has one (first release).
    with open(os.path.join(ROOT, "Config/Version.xcconfig")) as f:
        key_line = [l for l in f if l.startswith("PEEKPACK_SPARKLE_PUBLIC_KEY")]
    if key_line and key_line[0].split("=", 1)[1].strip():
        app["SUPublicEDKey"] = "$(PEEKPACK_SPARKLE_PUBLIC_KEY)"
    version_keys(app)
    write_plist("App/Info.plist", app)

    for target, name, key, _ in FAMILIES:
        plist = {
            "CFBundleDisplayName": name,
            "CFBundleName": target,
            "CFBundlePackageType": "$(PRODUCT_BUNDLE_PACKAGE_TYPE)",
            "NSExtension": {
                "NSExtensionAttributes": {
                    "QLIsDataBasedPreview": False,
                    "QLSupportedContentTypes": family_types(key),
                    "QLSupportsSearchableItems": False,
                },
                "NSExtensionPointIdentifier": "com.apple.quicklook.preview",
                "NSExtensionPrincipalClass": "$(PRODUCT_MODULE_NAME).PreviewViewController",
            },
        }
        version_keys(plist)
        write_plist(f"Extensions/{target}/Info.plist", plist)

    thumb_types = [t for key in ["Code", "Markdown", "Data", "Tables", "Text"] for t in family_types(key)]
    thumb = {
        "CFBundleDisplayName": "PeekPack Thumbnails",
        "CFBundleName": "Thumbnails",
        "CFBundlePackageType": "$(PRODUCT_BUNDLE_PACKAGE_TYPE)",
        "NSExtension": {
            "NSExtensionAttributes": {"QLSupportedContentTypes": thumb_types, "QLThumbnailMinimumDimension": 0},
            "NSExtensionPointIdentifier": "com.apple.quicklook.thumbnail",
            "NSExtensionPrincipalClass": "$(PRODUCT_MODULE_NAME).ThumbnailProvider",
        },
    }
    version_keys(thumb)
    write_plist("Extensions/Thumbnails/Info.plist", thumb)

    # The table the app's Extensions page shows.
    lines = [
        "// Generated by script/generate-types.py. Don't edit; change the script and run it again.",
        "",
        "public extension PreviewFamily {",
        "    /// The content types this family's extension lists in its Info.plist.",
        "    var contentTypes: [String] {",
        "        switch self {",
    ]
    for _, _, key, swift in FAMILIES:
        lines.append(f"        case .{swift}: [")
        for t in family_types(key):
            lines.append(f'            "{t}",')
        lines.append("        ]")
    lines += ["        }", "    }", "", "    /// File name extensions PeekPack declares itself because macOS doesn't.", "    var importedExtensions: [String] {", "        switch self {"]
    for _, _, key, swift in FAMILIES:
        exts = [e for _, _, es, _, fam in IMPORTED if fam == key for e in es]
        lines.append(f"        case .{swift}: {exts!r}".replace("'", '"'))
    lines += ["        }", "    }", "}", ""]
    with open(os.path.join(ROOT, "Packages/PeekPackCore/Sources/PeekPackCore/ContentTypes.generated.swift"), "w") as f:
        f.write("\n".join(lines))
    print(f"Wrote App/Info.plist ({len(imports)} imported types), {len(FAMILIES)} preview extensions and the thumbnail extension.")


if __name__ == "__main__":
    main()
