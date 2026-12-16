#!/usr/bin/env bash
set -euo pipefail

case "${1:-run}" in
  run|--build-only) ;;
  *) echo "Usage: $0 [--build-only]" >&2; exit 2 ;;
esac
cd "$(dirname "${BASH_SOURCE[0]}")/.."
app="$PWD/.build/Practice.app"
mkdir -p "$app/Contents/MacOS"
xcrun --sdk macosx swiftc -swift-version 6 -parse-as-library \
  -target "$(uname -m)-apple-macosx26.0" Examples/Practice/*.swift \
  -o "$app/Contents/MacOS/Practice"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Practice</string>
  <key>CFBundleIdentifier</key><string>org.divesky.example.practice</string>
  <key>CFBundleName</key><string>Practice</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-run}" != --build-only ]]; then open "$app"; fi
