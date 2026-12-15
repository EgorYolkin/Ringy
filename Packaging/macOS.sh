#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/Ringy.app
icons=.build/Ringy.iconset
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"
swift build -c release
bin=$(swift build -c release --show-bin-path)
cp "$bin/Ringy" "$app/Contents/MacOS/"
cp Packaging/Info.plist "$app/Contents/"
swift Packaging/Icon.swift "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/Ringy.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent "$app" ".build/Ringy-macOS-$(uname -m).zip"
