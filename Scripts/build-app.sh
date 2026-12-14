#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/SymlinkManager.app
if [[ "${1:-}" == --refresh-icon ]]; then
    # Only needed when editing the SVG. Normal builds use the bundled ICNS.
    mkdir -p .build/AppIcon.iconset
    for size in 16 32 128 256 512; do
        base=".build/AppIcon.iconset/icon_${size}x${size}"
        rsvg-convert -w "$size" Assets/AppIcon.svg -o "$base.png"
        rsvg-convert -w "$((size*2))" Assets/AppIcon.svg -o "$base@2x.png"
    done
    iconutil -c icns .build/AppIcon.iconset -o Assets/AppIcon.icns
fi
swift build -c release
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/SymlinkManager "$app/Contents/MacOS/SymlinkManager.new"
mv -f "$app/Contents/MacOS/SymlinkManager.new" "$app/Contents/MacOS/SymlinkManager"
cp -R Sources/SymlinkCore/Resources/*.lproj "$app/Contents/Resources/"
cp Assets/AppIcon.icns "$app/Contents/Resources/"
cp Assets/Info.plist "$app/Contents/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
touch "$app"
