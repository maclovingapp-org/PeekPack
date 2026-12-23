#!/usr/bin/env python3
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
