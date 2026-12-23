#!/bin/zsh
# Regenerates PeekPack.xcodeproj from project.yml. Always use this instead of plain `xcodegen`:
# XcodeGen writes nested target attributes (the App Groups and Sandbox capabilities) as a string,
# and without them Xcode's automatic signing picks the wildcard profile, which has no App Group,
# so the extensions can't read the settings. This rewrites them as a real dictionary.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen -q
python3 -I - "PeekPack.xcodeproj/project.pbxproj" <<'PY'
import re, sys
path = sys.argv[1]
text = open(path).read()
fixed = '''SystemCapabilities = {
							com.apple.ApplicationGroups.Mac = {
								enabled = 1;
							};
							com.apple.Sandbox = {
								enabled = 1;
							};
						};'''
text, n = re.subn(r'SystemCapabilities = "\[[^"\n]*(?:\\"[^"\n]*)*\]";', fixed, text)
open(path, "w").write(text)
print(f"Wrote the capabilities for {n} targets")
PY
