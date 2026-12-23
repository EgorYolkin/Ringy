#!/bin/bash
# Build the local app by default or a separate app for the requested target.
# Writes Ringy-macOS-<target>.zip in .build. Build logs go to the terminal.
# Invalid arguments exit with status 2. Tool failures stop packaging.
set -euo pipefail
cd "$(dirname "$0")/.."

target=${1-$(uname -m)}
if (( $# > 1 )) ||
    [[ $target != arm64 && $target != x86_64 && $target != universal ]]; then
  printf 'Usage: %s [arm64|x86_64|universal]\n' "$0" >&2
  exit 2
fi

architectures=("$target")
if [[ $target == universal ]]; then
  architectures=(arm64 x86_64)
fi
build_args=(-c release)
for architecture in "${architectures[@]}"; do
  build_args+=(--arch "$architecture")
done
swift build "${build_args[@]}"
bin=$(swift build "${build_args[@]}" --show-bin-path)
for architecture in "${architectures[@]}"; do
  lipo "$bin/Ringy" -verify_arch "$architecture"
done

output=.build
if (( $# )); then
  output=".build/packages/$target"
fi
app="$output/Ringy.app"
icons="$output/Ringy.iconset"
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/Ringy" "$app/Contents/MacOS/"
cp Packaging/Info.plist "$app/Contents/"
swift Packaging/Icon.swift "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/Ringy.icns"
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
ditto -c -k --norsrc --keepParent "$app" ".build/Ringy-macOS-$target.zip"
