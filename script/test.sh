#!/bin/zsh
# Runs PeekPack's tests without touching the screen:
#  1. PeekPackCore (Swift Testing, swift test): detection, highlighter, every reader, settings.
#  2. PeekPackKitTests (XCTest): rendering every fixture offscreen, themes and contrast, thumbnails.
#     Built with build-for-testing and run with `xcrun xctest`, not `xcodebuild test`: on the shared build
#     Mac the test runner often hangs waiting for testmanagerd, and the kit tests need no test host.
# Make the fixtures first with script/make-fixtures.py (add --large for the performance files).
set -euo pipefail
cd "$(dirname "$0")/.."
echo "== PeekPackCore"
(cd Packages/PeekPackCore && swift test --scratch-path "$HOME/Library/Caches/PeekPack-spm")
echo "== PeekPackKit"
# The kit tests read a local copy of the fixtures (see KitTests.swift).
LOCAL="$HOME/Library/Caches/PeekPack-fixtures/small"
rm -rf "$LOCAL" && mkdir -p "$LOCAL" && cp -R Fixtures/ "$LOCAL/"
LOG="$HOME/Library/Caches/PeekPack-build-for-testing.log"
if ! script/build.sh Debug build-for-testing > "$LOG" 2>&1; then
    grep -E "error:" "$LOG" | head -20; echo "Build for testing failed; the log is $LOG"; exit 1
fi
PRODUCTS="${PEEKPACK_DERIVED_DATA:-$HOME/Library/Developer/Xcode/DerivedData/PeekPack-local}/Build/Products/Debug"
[ -d "$PRODUCTS/PeekPackKitTests.xctest" ] || { echo "PeekPackKitTests.xctest was not built"; exit 1; }
cd "$HOME"
PEEKPACK_FIXTURES="$LOCAL" DYLD_FRAMEWORK_PATH="$PRODUCTS" xcrun xctest "$PRODUCTS/PeekPackKitTests.xctest" 2>&1 \
    | grep -E "error:|Test Case.*(passed|failed)|Executed" | grep -v "CoreData" | sed 's/^.*Test Case/Test Case/'
exit ${pipestatus[1]}
