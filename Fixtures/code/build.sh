#!/bin/zsh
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
