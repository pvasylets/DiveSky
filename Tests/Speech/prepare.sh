#!/bin/bash
set -euo pipefail

app=".build/PrepareEnglish.app"
mkdir -p "$app/Contents/MacOS"
plutil -create xml1 "$app/Contents/Info.plist"
plutil -insert CFBundleIdentifier -string org.divesky.tests.PrepareEnglish "$app/Contents/Info.plist"
plutil -insert CFBundleExecutable -string PrepareEnglish "$app/Contents/Info.plist"
plutil -insert CFBundlePackageType -string APPL "$app/Contents/Info.plist"
plutil -insert CFBundleVersion -string 1 "$app/Contents/Info.plist"
swiftc -parse-as-library Tests/Speech/PrepareEnglish.swift -o "$app/Contents/MacOS/PrepareEnglish"
codesign --force --sign - "$app"
"$app/Contents/MacOS/PrepareEnglish"
