#!/bin/zsh
# Builds the real PeekPack.app and opens it.
#   script/build_and_run.sh            Debug
#   script/build_and_run.sh --release  Release (arm64 only, Hardened Runtime)
# Extra arguments after `--` go to the app (for example `-- --proof Fixtures/data/sample.json`).
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG=Debug
if [ "${1:-}" = "--release" ]; then CONFIG=Release; shift; fi
[ "${1:-}" = "--" ] && shift
script/build.sh "$CONFIG" build | grep -E "error:|warning:|BUILD (SUCCEEDED|FAILED)" || true
APP="${PEEKPACK_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/PeekPack-local}/Build/Products/$CONFIG/PeekPack.app"
[ -d "$APP" ] || { echo "Build failed: no $APP"; exit 1; }
open -n "$APP" --args "$@"
echo "Opened $APP"
