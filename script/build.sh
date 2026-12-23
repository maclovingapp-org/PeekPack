#!/bin/zsh
# Builds PeekPack with xcodebuild. Shared by build_and_run.sh and test.sh.
#   script/build.sh [Debug|Release] [extra xcodebuild arguments…]
# DerivedData lives on the local disk: this repository may be on a network drive, where a
# DerivedData folder breaks code signing. On the shared build Mac it waits for a build slot.
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-Debug}"; shift || true
DERIVED="${PEEKPACK_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/PeekPack-local}"
KEY="${ASC_KEY_PATH:-}"
auth=()
[ -f "$KEY" ] && auth=(-allowProvisioningUpdates -authenticationKeyPath "$KEY" -authenticationKeyID "${ASC_KEY_ID:-}" -authenticationKeyIssuerID "${ASC_ISSUER_ID:-}")
run=()
"${run[@]}" xcodebuild -project PeekPack.xcodeproj -scheme PeekPack -configuration "$CONFIG" \
    -derivedDataPath "$DERIVED" -destination 'platform=macOS,arch=arm64' "${auth[@]}" "$@"
