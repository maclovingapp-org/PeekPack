#!/usr/bin/env python3 -I
"""Writes PeekPack's sample files: one per supported type, plus the awkward cases.

Usage: script/make-fixtures.py [--large]

Small fixtures go to Fixtures/ and are committed. With --large it also writes the performance
files (a 1 MB Swift file, a 50 MB CSV and a 500 MB log) to Fixtures/Large/, which git ignores.
Everything here is made up for PeekPack; none of it is anyone's real data.
"""
import base64
import binascii
import gzip
import json
import os
import plistlib
import random
import struct
import subprocess
import sys
import tempfile
import zlib

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Fixtures")
ROOT = os.path.normpath(ROOT)


def write(rel, content, mode="w", encoding="utf-8"):
    path = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if "b" in mode:
        with open(path, mode) as f:
            f.write(content)
    else:
        with open(path, mode, encoding=encoding, newline="") as f:
            f.write(content)
    return path


SWIFT = '''import Foundation

/// A tiny type-specimen catalogue, for testing previews.
struct Specimen: Identifiable, Sendable {
    let id: UUID
    var name: String
    var weights: [Int] = [400, 700]
    var isVariable = false

    func describe() -> String {
        let list = weights.map(String.init).joined(separator: ", ")
        return "\\(name) in \\(list)"
    }
}

@MainActor
final class Catalogue {
    private(set) var specimens: [Specimen] = []

    func add(_ name: String) async throws {
        guard !name.isEmpty else { throw CatalogueError.emptyName }
        specimens.append(Specimen(id: UUID(), name: name))
    }
}

enum CatalogueError: Error { case emptyName }

let sizes = [9, 10, 12, 14, 18, 24, 0x30]
#if DEBUG
print(sizes.reduce(0, +))
#endif
'''

PYTHON = '''#!/usr/bin/env python3
"""Counts letters in a specimen sheet."""
from collections import Counter
import sys

PANGRAM = "Sphinx of black quartz, judge my vow"


class Sheet:
    def __init__(self, text: str, size: float = 12.0) -> None:
        self.text = text
        self.size = size

    @property
    def letters(self) -> Counter:
        return Counter(c.lower() for c in self.text if c.isalpha())


def main(argv: list[str]) -> int:
    sheet = Sheet(argv[1] if len(argv) > 1 else PANGRAM)
    for letter, count in sorted(sheet.letters.items()):
        print(f"{letter}: {count}")
    return 0 if sheet.letters else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
'''

JAVASCRIPT = '''// Lays out specimen cards on a grid.
const COLUMNS = 12;
const gutter = 16;

export function layout(cards, width = 960) {
  const column = (width - gutter * (COLUMNS - 1)) / COLUMNS;
  return cards.map((card, index) => ({
    ...card,
    x: (index % 3) * (column * 4 + gutter * 4),
    y: Math.floor(index / 3) * 240,
    label: `Card ${index + 1}`,
  }));
}

async function load(url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

console.log(layout([{ name: "Red Hat Text" }, { name: "Red Hat Mono" }]));
'''

TYPESCRIPT = '''interface Card {
  readonly id: string;
  title: string;
  weight?: 400 | 500 | 700;
}

type Sheet = Record<string, Card[]>;

export class Press<T extends Card> {
  private queue: T[] = [];

  constructor(private readonly name: string) {}

  enqueue(card: T): number {
    this.queue.push(card);
    return this.queue.length;
  }

  get pending(): ReadonlyArray<T> {
    return this.queue;
  }
}

const press = new Press<Card>("North");
press.enqueue({ id: "a1", title: "Specimen", weight: 700 });
'''

GO = '''package main

import (
\t"fmt"
\t"strings"
)

// Proof is one pull of a page.
type Proof struct {
\tPage  int
\tInked bool
}

func (p Proof) String() string {
\treturn fmt.Sprintf("page %d (inked: %t)", p.Page, p.Inked)
}

func main() {
\tproofs := make([]Proof, 0, 4)
\tfor i := 1; i <= 4; i++ {
\t\tproofs = append(proofs, Proof{Page: i, Inked: i%2 == 0})
\t}
\tfmt.Println(strings.Repeat("-", 20))
\tfor _, p := range proofs {
\t\tfmt.Println(p)
\t}
}
'''

RUST = '''use std::collections::HashMap;

/// Counts glyphs per weight.
#[derive(Debug, Default)]
pub struct Tally<'a> {
    counts: HashMap<&'a str, u32>,
}

impl<'a> Tally<'a> {
    pub fn add(&mut self, weight: &'a str) -> u32 {
        let entry = self.counts.entry(weight).or_insert(0);
        *entry += 1;
        *entry
    }
}

fn main() {
    let mut tally = Tally::default();
    for weight in ["Regular", "Bold", "Regular"] {
        tally.add(weight);
    }
    println!("{:?}", tally);
}
'''

C = '''#include <stdio.h>
#include <string.h>

#define MAX_LINE 256

/* Prints each line of a file with its number. */
int main(int argc, char *argv[]) {
    if (argc < 2) {
        fprintf(stderr, "usage: %s file\\n", argv[0]);
        return 1;
    }
    FILE *file = fopen(argv[1], "r");
    if (file == NULL) return 2;
    char line[MAX_LINE];
    unsigned int number = 0;
    while (fgets(line, sizeof line, file) != NULL) {
        printf("%4u  %s", ++number, line);
    }
    fclose(file);
    return 0;
}
'''

JAVA = '''package app.specimen;

import java.util.List;

/** Prints a list of typefaces. */
public final class Typefaces {
    private static final List<String> NAMES = List.of("Red Hat Text", "Red Hat Display");

    @Override
    public String toString() {
        return String.join(", ", NAMES);
    }

    public static void main(String[] args) {
        var faces = new Typefaces();
        System.out.println(faces + " (" + NAMES.size() + ")");
    }
}
'''

RUBY = '''# A small press queue.
class Press
  attr_reader :jobs

  def initialize(name)
    @name = name
    @jobs = []
  end

  def enqueue(job)
    @jobs << job unless job.nil?
    self
  end

  def empty? = @jobs.empty?
end

press = Press.new("North").enqueue(:proof).enqueue(:print)
puts "#{press.jobs.size} jobs queued"
'''

SHELL = '''#!/bin/zsh
# Rebuilds the specimen sheets.
set -euo pipefail

OUT="${1:-build}"
mkdir -p "$OUT"

for file in sheets/*.txt; do
  name=$(basename "$file" .txt)
  if [[ -s "$file" ]]; then
    echo "Setting $name"
    cp "$file" "$OUT/$name.txt"
  fi
done
echo "Done: $(ls "$OUT" | wc -l) sheets"
'''

HTML = '''<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Specimen</title>
  <style>
    body { font: 16px/1.5 "Red Hat Text", sans-serif; color: #1b1a17; }
    .card { padding: 24px; border: 1px solid #d3cbb8; }
  </style>
</head>
<body>
  <!-- One card per face -->
  <section class="card" data-face="text">
    <h1>Red Hat Text</h1>
    <p>Sphinx of black quartz, judge my vow &amp; more.</p>
  </section>
  <script>
    document.querySelectorAll(".card").forEach((el) => el.classList.add("ready"));
  </script>
</body>
</html>
'''

CSS = '''/* Specimen sheet styles */
:root {
  --paper: #f4eee2;
  --ink: #1b1a17;
}

@media (prefers-color-scheme: dark) {
  :root { --paper: #171511; }
}

.card > h2,
.card .label {
  font-weight: 700;
  margin: 0 0 12px;
  letter-spacing: 0.02em !important;
  color: rgb(210, 52, 31);
}
'''

SQL = '''-- Specimens and their weights
CREATE TABLE specimen (
  id INTEGER PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  created_at TIMESTAMP DEFAULT now()
);

SELECT s.name, COUNT(w.id) AS weights
FROM specimen AS s
LEFT JOIN weight AS w ON w.specimen_id = s.id
WHERE s.name LIKE 'Red Hat%'
GROUP BY s.name
ORDER BY weights DESC
LIMIT 10;
'''

DOCKERFILE = '''# Builds the proofing service
FROM swift:6.0 AS build
WORKDIR /src
COPY . .
RUN swift build -c release

FROM ubuntu:24.04
COPY --from=build /src/.build/release/proof /usr/local/bin/proof
ENV PROOF_PORT=8080
EXPOSE 8080
CMD ["proof", "--port", "8080"]
'''

MAKEFILE = '''# Specimen sheets
SHEETS := $(wildcard sheets/*.txt)
OUT ?= build

.PHONY: all clean

all: $(OUT)/index.txt

$(OUT)/index.txt: $(SHEETS)
\tmkdir -p $(OUT)
\tcat $^ > $@

clean:
\trm -rf $(OUT)
'''

DIFF = '''diff --git a/sheet.txt b/sheet.txt
index 3b18e51..a5c1c7a 100644
--- a/sheet.txt
+++ b/sheet.txt
@@ -1,4 +1,4 @@
 Red Hat Text
-Sphinx of black quartz
+Sphinx of black quartz, judge my vow
 Red Hat Mono
 Red Hat Display
'''

MARKDOWN = '''# PeekPack sample

A short Markdown file with **bold**, *italic*, `inline code`, ~~struck~~ text and a [link](https://example.com).

## Lists

- Paper stock
- Black ink
  - Two coats
- One red accent

1. Proof
2. Print
3. Bind

## Tasks

- [x] Set the type
- [ ] Pull a proof
- [ ] Check the margins

## Table

| Face | Weights | Use |
| :--- | ---: | :---: |
| Red Hat Text | 4 | Body |
| Red Hat Display | 3 | Titles |
| Red Hat Mono | 4 | Code |

> A specimen book shows the type, not the printer.

```swift
let greeting = "Hello, specimen"
print(greeting)
```

![Local swatch](swatch.png)

![Remote picture](https://example.com/picture.png)

---

That is the whole sample.
'''

JSON_DOC = {
    "name": "PeekPack fixtures",
    "version": "1.0.0",
    "private": True,
    "sheets": [
        {"face": "Red Hat Text", "weights": [400, 500, 700], "variable": False},
        {"face": "Red Hat Mono", "weights": [400, 700], "variable": True, "notes": None},
    ],
    "paper": {"stock": "cream", "gsm": 120, "size": {"width": 210, "height": 297, "unit": "mm"}},
    "accent": "#D2341F",
    "ratio": 1.618,
    "unicode": "Café, naïve, 日本語",
}

YAML = '''# Press settings
press:
  name: North
  colours: 2
  duplex: true
  stock: &stock
    weight: 120
    finish: uncoated
sheets:
  - face: Red Hat Text
    sizes: [9, 12, 18]
  - face: Red Hat Mono
    stock: *stock
notes: |
  Proof every sheet.
  Keep the red to one word per card.
released: 2026-11-13
ratio: 1.618
empty: null
'''

BROKEN_YAML = '''press:
  name: North
  colours: [2, 3
'''

TOML = '''# Press configuration
title = "Specimen press"
version = 1
ratio = 1.618
enabled = true
started = 2026-11-13T09:30:00Z

[paper]
stock = "cream"
gsm = 120
sizes = ["A4", "A5", 'Letter']

[paper.margins]
top = 18
bottom = 24

[[faces]]
name = "Red Hat Text"
weights = [400, 500, 700]

[[faces]]
name = "Red Hat Mono"
weights = [400, 700]
inline = { variable = true, axes = 1 }
'''

XML = '''<?xml version="1.0" encoding="UTF-8"?>
<!-- A specimen catalogue -->
<catalogue xmlns="https://example.com/specimen" edition="1">
  <face name="Red Hat Text" category="sans">
    <weight value="400">Regular</weight>
    <weight value="700">Bold</weight>
    <sample><![CDATA[Sphinx of black quartz & judge]]></sample>
  </face>
  <face name="Red Hat Mono" category="mono">
    <weight value="400">Regular</weight>
  </face>
  <note>Printed on cream stock.</note>
</catalogue>
'''

CSV = '''Face,Category,Weights,Released,Licence,Notes
Red Hat Text,Sans,"400, 500, 700",2019-05-01,OFL,Body text
Red Hat Display,Sans,"500, 700, 900",2019-05-01,OFL,Titles and headings
Red Hat Mono,Monospace,"400, 500, 700",2021-03-15,OFL,"Code, tables and logs"
Garamond,Serif,400,1530-01-01,Public domain,"An ""old"" face"
Univers,Sans,"300, 400, 700",1957-01-01,Commercial,
'''

SEMICOLON_CSV = '''Stück;Preis;Menge;Datum
Papier A4;4,50;10;13.11.2026
Tinte schwarz;12,00;2;13.11.2026
Tinte rot;12,00;1;14.11.2026
'''

TSV = 'Sheet\tPages\tInk\tStatus\nNorth\t12\tBlack\tProofed\nSouth\t8\tBlack, red\tPrinting\nEast\t24\tBlack\tWaiting\n'

SRT = '''1
00:00:01,000 --> 00:00:03,500
Press space in Finder.

2
00:00:03,600 --> 00:00:06,200
<i>And actually see the file.</i>

3
00:00:07,000 --> 00:00:10,000
Code, tables, archives,
and the rest.
'''

VTT = '''WEBVTT
Kind: captions

NOTE Made for PeekPack's fixtures.

00:01.000 --> 00:03.500 align:start
Press space in Finder.

intro-2
00:03.600 --> 00:06.200
And actually see the file.
'''

LOG = '''2026-11-13 09:30:01.120 INFO  press[412]: Started press North (2 colours)
2026-11-13 09:30:01.388 DEBUG press[412]: Loaded 3 sheets from /tmp/sheets
2026-11-13 09:30:02.004 WARN  press[412]: Paper stock is low (12 sheets left)
2026-11-13 09:30:04.761 ERROR press[412]: Sheet "South" failed: ink density out of range
2026-11-13 09:30:04.762 INFO  press[412]: Retrying sheet "South" with density 0.92
Nov 13 09:31:10 north-press kernel[0]: notice: fan speed raised
[2026-11-13T09:32:00Z] FATAL press stopped: paper jam in tray 2
2026-11-13 09:32:05.000 INFO  press[413]: Restarted
'''


def notebook():
    png = swatch_png(64, 40, (210, 52, 31))
    return {
        "nbformat": 4,
        "nbformat_minor": 5,
        "metadata": {
            "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"name": "python"},
        },
        "cells": [
            {"cell_type": "markdown", "metadata": {}, "source": ["# Ink usage\n", "\n", "How much **red** each sheet used."]},
            {"cell_type": "code", "execution_count": 1, "metadata": {}, "outputs": [
                {"output_type": "stream", "name": "stdout", "text": ["North 0.42\n", "South 0.17\n"]}],
             "source": ["usage = {'North': 0.42, 'South': 0.17}\n", "for sheet, ml in usage.items():\n", "    print(sheet, ml)"]},
            {"cell_type": "code", "execution_count": 2, "metadata": {}, "outputs": [
                {"output_type": "execute_result", "execution_count": 2, "metadata": {}, "data": {"text/plain": ["0.59"]}}],
             "source": ["sum(usage.values())"]},
            {"cell_type": "code", "execution_count": 3, "metadata": {}, "outputs": [
                {"output_type": "display_data", "metadata": {}, "data": {"image/png": base64.b64encode(png).decode(), "text/plain": ["<Figure>"]}}],
             "source": ["plot(usage)"]},
            {"cell_type": "code", "execution_count": 4, "metadata": {}, "outputs": [
                {"output_type": "error", "ename": "KeyError", "evalue": "'East'", "traceback": ["\u001b[0;31mKeyError\u001b[0m: 'East'"]}],
             "source": ["usage['East']"]},
        ],
    }


def swatch_png(width, height, rgb):
    raw = b"".join(b"\x00" + bytes(rgb) * width for _ in range(height))

    def chunk(kind, data):
        c = struct.pack(">I", len(data)) + kind + data
        return c + struct.pack(">I", binascii.crc32(kind + data) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")


def rar4(entries):
    """A minimal RAR 4 archive with stored (uncompressed) files."""
    def crc16(data):
        return binascii.crc32(data) & 0xFFFF

    out = b"Rar!\x1a\x07\x00"
    main_body = struct.pack("<BHH", 0x73, 0x0000, 13) + b"\x00" * 6
    out += struct.pack("<H", crc16(main_body)) + main_body
    for name, data in entries:
        name_b = name.encode()
        dos_time = (2026 - 1980) << 25 | 11 << 21 | 13 << 16 | 9 << 11 | 30 << 5
        fields = struct.pack("<IIBIIBBHI", len(data), len(data), 2, binascii.crc32(data) & 0xFFFFFFFF, dos_time, 20, 0x30,
                             len(name_b), 0x20)
        size = 7 + len(fields) + len(name_b)
        head = struct.pack("<BHH", 0x74, 0x8000, size) + fields + name_b
        out += struct.pack("<H", crc16(head)) + head + data
    end = struct.pack("<BHH", 0x7B, 0x4000, 7)
    out += struct.pack("<H", crc16(end)) + end
    return out


def make_archives():
    work = tempfile.mkdtemp()
    tree = os.path.join(work, "Specimen")
    os.makedirs(os.path.join(tree, "sheets"))
    os.makedirs(os.path.join(tree, "fonts"))
    with open(os.path.join(tree, "README.txt"), "w") as f:
        f.write("Specimen sheets for PeekPack.\n")
    for name in ["north", "south", "east"]:
        with open(os.path.join(tree, "sheets", name + ".txt"), "w") as f:
            f.write((name.title() + " sheet\n") * 200)
    with open(os.path.join(tree, "fonts", "LICENSE.txt"), "w") as f:
        f.write("SIL Open Font License 1.1 (placeholder text for the fixture)\n" * 20)
    archives = os.path.join(ROOT, "archives")
    os.makedirs(archives, exist_ok=True)

    def run(*args):
        subprocess.run(args, cwd=work, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    for name in ["sample.zip", "sample.tar", "sample.tar.gz", "sample.tar.bz2", "sample.tar.xz", "sample.7z", "encrypted.zip", "damaged.zip"]:
        p = os.path.join(archives, name)
        if os.path.exists(p):
            os.remove(p)
    run("zip", "-qr", os.path.join(archives, "sample.zip"), "Specimen")
    run("tar", "-cf", os.path.join(archives, "sample.tar"), "Specimen")
    run("tar", "-czf", os.path.join(archives, "sample.tar.gz"), "Specimen")
    run("tar", "-cjf", os.path.join(archives, "sample.tar.bz2"), "Specimen")
    run("tar", "-cJf", os.path.join(archives, "sample.tar.xz"), "Specimen")
    run("tar", "--format", "7zip", "-cf", os.path.join(archives, "sample.7z"), "Specimen")
    # Encrypted with the made-up password "peekpack".
    run("zip", "-qr", "-P", "peekpack", os.path.join(archives, "encrypted.zip"), "Specimen")
    with open(os.path.join(archives, "sample.zip"), "rb") as f:
        whole = f.read()
    with open(os.path.join(archives, "damaged.zip"), "wb") as f:
        f.write(whole[: len(whole) // 2])
    with open(os.path.join(archives, "sample.rar"), "wb") as f:
        f.write(rar4([("Specimen/README.txt", b"Specimen sheets for PeekPack.\n"),
                      ("Specimen/sheets/north.txt", b"North sheet\n" * 20)]))
    with gzip.open(os.path.join(archives, "notes.txt.gz"), "wb") as f:
        f.write(b"Proof every sheet.\n" * 500)


def main():
    large = "--large" in sys.argv
    write("code/sample.swift", SWIFT)
    write("code/sample.py", PYTHON)
    write("code/sample.js", JAVASCRIPT)
    write("code/sample.ts", TYPESCRIPT)
    write("code/sample.go", GO)
    write("code/sample.rs", RUST)
    write("code/sample.c", C)
    write("code/Typefaces.java", JAVA)
    write("code/sample.rb", RUBY)
    write("code/build.sh", SHELL)
    write("code/sample.html", HTML)
    write("code/sample.css", CSS)
    write("code/sample.sql", SQL)
    write("code/Dockerfile", DOCKERFILE)
    write("code/Makefile", MAKEFILE)
    write("code/change.diff", DIFF)
    write("markdown/README.md", MARKDOWN)
    write("markdown/swatch.png", swatch_png(96, 48, (210, 52, 31)), "wb")
    write("data/sample.json", json.dumps(JSON_DOC, ensure_ascii=False, indent=2) + "\n")
    write("data/minified.json", json.dumps(JSON_DOC, ensure_ascii=False, separators=(",", ":")))
    write("data/broken.json", '{\n  "name": "PeekPack",\n  "sheets": [1, 2, 3\n  "paper": "cream"\n}\n')
    write("data/events.jsonl", "\n".join(json.dumps({"sheet": s, "pages": p}) for s, p in [("North", 12), ("South", 8), ("East", 24)]) + "\n")
    write("data/sample.yaml", YAML)
    write("data/broken.yaml", BROKEN_YAML)
    write("data/sample.toml", TOML)
    write("data/sample.xml", XML)
    write("data/broken.xml", "<catalogue>\n  <face name=\"Text\">\n</catalogue>\n")
    plist = {"CFBundleName": "Specimen", "CFBundleVersion": "1", "LSMinimumSystemVersion": "26.0",
             "Weights": [400, 700], "Variable": True, "Ratio": 1.618, "Icon": b"\x00\x01\x02\x03"}
    with open(os.path.join(ROOT, "data/sample.plist"), "wb") as f:
        plistlib.dump(plist, f, fmt=plistlib.FMT_XML, sort_keys=False)
    with open(os.path.join(ROOT, "data/binary.plist"), "wb") as f:
        plistlib.dump(plist, f, fmt=plistlib.FMT_BINARY)
    write("tables/sample.csv", CSV)
    write("tables/semicolon.csv", SEMICOLON_CSV)
    write("tables/sample.tsv", TSV)
    write("tables/latin1.csv", "Name,Ville\nCafé du Commerce,Orléans\nNaïve Press,Besançon\n", encoding="cp1252")
    write("text/sample.srt", SRT)
    write("text/sample.vtt", VTT)
    write("text/press.log", LOG)
    write("text/ink.ipynb", json.dumps(notebook(), indent=1) + "\n")
    # A binary file with a text extension.
    rng = random.Random(7)
    write("edge/not-really.json", bytes(rng.randrange(256) for _ in range(4096)), "wb")
    write("edge/utf16.csv", "Face,Size\nRed Hat Text,12\nRed Hat Mono,11\n", encoding="utf-16")
    write("edge/empty.json", "")
    make_archives()
    copy_samples()
    if large:
        make_large()


# The samples the app's specimen cards show, copied into its bundle.
SAMPLES = ["code/sample.swift", "markdown/README.md", "markdown/swatch.png", "data/sample.json", "data/sample.yaml",
           "data/sample.toml", "data/sample.xml", "data/sample.plist", "tables/sample.csv", "tables/sample.tsv",
           "archives/sample.zip", "text/sample.srt", "text/press.log", "text/ink.ipynb"]


def copy_samples():
    import shutil
    target = os.path.join(ROOT, "..", "App", "Resources", "Samples")
    os.makedirs(target, exist_ok=True)
    for rel in SAMPLES:
        shutil.copyfile(os.path.join(ROOT, rel), os.path.join(target, os.path.basename(rel)))


def make_large():
    # PEEKPACK_LARGE_DIR puts the big files on a local disk (this repository may be on a network drive).
    large = os.environ.get("PEEKPACK_LARGE_DIR", os.path.join(ROOT, "Large"))
    os.makedirs(large, exist_ok=True)
    # About 1 MB of Swift.
    with open(os.path.join(large, "big.swift"), "w") as f:
        n = 0
        while f.tell() < 1_000_000:
            f.write(SWIFT.replace("Specimen", f"Specimen{n}").replace("Catalogue", f"Catalogue{n}"))
            n += 1
    # About 50 MB of CSV.
    rng = random.Random(1)
    with open(os.path.join(large, "big.csv"), "w") as f:
        f.write("id,sheet,face,size,ink,pages,printed_at,notes\n")
        i = 0
        faces = ["Red Hat Text", "Red Hat Mono", "Red Hat Display", "Garamond", "Univers"]
        while f.tell() < 50_000_000:
            f.write(f'{i},Sheet {i % 977},{faces[i % 5]},{rng.choice([9, 10, 12, 14, 18])},{rng.random():.4f},{rng.randrange(1, 64)},2026-11-{1 + i % 28:02d}T{i % 24:02d}:00:00Z,"Batch {i // 1000}, run {i % 7}"\n')
            i += 1
    # About 500 MB of log, written in big blocks.
    block = LOG * 2000
    with open(os.path.join(large, "huge.log"), "w") as f:
        while f.tell() < 500_000_000:
            f.write(block)


if __name__ == "__main__":
    main()
