#!/bin/sh
set -eu
cd "$(dirname "$0")"
swift build -c release --product Odomouse
bin=$(swift build -c release --show-bin-path)
app="$PWD/Odomouse.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Odomouse.iconset
swiftc Icon.swift Sources/Odomouse/Logo.swift -o .build/MakeIcon
.build/MakeIcon .build/Odomouse.iconset
iconutil -c icns .build/Odomouse.iconset -o "$app/Contents/Resources/Odomouse.icns"
cp Info.plist "$app/Contents/Info.plist"
cp LICENSE "$app/Contents/Resources/LICENSE"
resources="$bin/Odomouse_Odomouse.bundle"
if [ -d "$resources/Contents/Resources" ]; then
    resources="$resources/Contents/Resources"
fi
version=$(cat "$resources/Version.txt")
plutil -insert CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
for localization in "$resources/"*.lproj; do
    ditto "$localization" "$app/Contents/Resources/$(basename "$localization")"
done
install -m 755 "$bin/Odomouse" "$app/Contents/MacOS/Odomouse"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
