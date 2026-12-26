#!/bin/bash
# Neither mode installs an app or writes into Application Support.
set -euo pipefail
umask 077
unset CDPATH BASH_ENV ENV
cd -P "$(dirname "$0")/.."
case "$#:$*" in
    0:|1:--test) ;;
    *) echo "Usage: $0 [--test]" >&2; exit 2 ;;
esac
[[ ! -L build ]] || exit 1
mkdir -p build
src="$PWD/save-editor"
dst="$PWD/build/WinMac Plus Saves.app"
if [[ $# == 0 && ( -e "$dst" || -L "$dst" ) ]]; then
    echo "Move the previous build before rebuilding: $dst" >&2; exit 1
fi
work="$(mktemp -d "$PWD/build/save-build.XXXXXX")"
sdk="${PATH_SDK:-$(/usr/bin/xcrun --sdk macosx --show-sdk-path)}"
swift=(/usr/bin/swiftc -target arm64-apple-macosx15.0 -sdk "$sdk")
if [[ "${1:-}" == --test ]]; then
    "${swift[@]}" -D QA -parse-as-library "$src"/{Store,Chooser,Tests}.swift -o "$work/TestLibrary"
    cd "$work"
    ./TestLibrary --fixture "$src/Catalog.json"
    printf 'UI previews: %s\n' "$work"
    exit 0
fi
trap 'rm -rf "$work"' EXIT
app="$work/WinMac Plus Saves.app"
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS" "$work/Plus.iconset"
install -m 600 "$src/Info.plist" "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
install -m 600 "$src/Catalog.json" "$res/"
"${swift[@]}" "$src/Icon.swift" -o "$work/icon"
"$work/icon" "$work/Plus.iconset"
iconutil -c icns -o "$res/Plus.icns" "$work/Plus.iconset"
"${swift[@]}" -parse-as-library -whole-module-optimization -O "$src"/{Store,Chooser}.swift \
    -o "$app/Contents/MacOS/PlusSaves"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
mv "$app" "$dst"
printf 'Built without installing: %s\n' "$dst"
