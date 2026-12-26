#!/bin/bash
# Local macOS front end. Compile in a staging directory, verify the full
# signed bundle and only then replace an existing (not running) Plus build.
set -euo pipefail
umask 077
unset CDPATH BASH_ENV ENV
cd -P "$(dirname "$0")/.."
source plus/env.sh
export SDKROOT="$PATH_SDK"
test -d "$SDKROOT"
case "$#:$*" in
    0:|1:--bundle-only) ;;
    *) echo "usage: $0 [--bundle-only]" >&2; exit 2 ;;
esac
verify_vendor
cmp "$out/wmplus-story.dll" "target/$triple/release/wmplus-story.dll"
if (( $# == 0 )); then
    imports=$(/opt/homebrew/bin/x86_64-w64-mingw32-objdump -p "target/$triple/release/winmac.exe" | /usr/bin/grep -E 'wmplus-story.dll|story_frame|story_open')
    [[ "$imports" == *wmplus-story.dll* && "$imports" == *story_frame* && "$imports" == *story_open* ]] || exit 1
    if /usr/bin/pgrep -x WinMacPlus >/dev/null; then
        echo "Сначала закрой WinMac Plus." >&2; exit 1
    fi
fi
work="$(mktemp -d "$out/panel-build.XXXXXX")"
bundle="$work/WinMac Plus.app"
contents="$bundle/Contents"
res="$contents/Resources"
bin="$contents/MacOS/WinMacPlus"
app="$PWD/WinMac Plus.app"
mkdir -p "$contents/MacOS" "$res" "$work/Plus.iconset"
install -m 600 plus/Info.plist "$contents/Info.plist"
plutil -lint "$contents/Info.plist"
install -m 600 "$out/wmplus-story.dll" "$res/Story.bin"
install -m 600 plus/VI-Trainer/src/weapons.inc "$res/weapons.inc"
install -m 600 plus/VI-Trainer/src/vehicles.inc "$res/vehicles.inc"
install -m 600 plus/vehicle-groups.txt "$res/vehicle-groups.txt"
install -m 600 plus/Transport-NOTICES.md "$res/Transport-NOTICES.md"
install -m 600 plus/VI-Trainer/LICENSE "$res/VI-Trainer-LICENSE.txt"
install -m 600 plus/VI-Trainer/THIRD_PARTY_NOTICES.md "$res/VI-Trainer-NOTICES.md"
install -m 600 LICENSE "$res/WinMac-LICENSE.txt"
install -m 600 NOTICE "$res/WinMac-NOTICE.txt"
swift=(/usr/bin/swiftc -target arm64-apple-macosx15.0 -sdk "$SDKROOT")
"${swift[@]}" tools/macos/launcher/Icon.swift -o "$work/icon"
"$work/icon" "$work/Plus.iconset"
iconutil -c icns -o "$res/Plus.icns" "$work/Plus.iconset"
"${swift[@]}" -parse-as-library -O -whole-module-optimization \
    tools/macos/launcher/{Launch,CommunityModel}.swift \
    plus/{DisplayMode,LaunchPlus,PanelModel,Panel,PanelChecks,PlusApp}.swift -o "$bin"
chmod 700 "$bin"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
if [[ "${1:-}" == --bundle-only ]]; then
    mkdir -p "$work/target/checks"
    "$bin" --ui-test
    printf 'Staged only: %s\n' "$bundle"
    exit 0
fi
if [[ -e "$app" ]]; then
    test ! -L "$app"
    test "$(/usr/bin/plutil -extract CFBundleIdentifier raw -o - "$app/Contents/Info.plist")" = local.winmac.odyssey.plus
    mv "$app" "$work/Previous.app"
fi
mv "$bundle" "$app"
if ! "$app/Contents/MacOS/WinMacPlus" --check; then
    mv "$app" "$work/Failed.app"
    if [[ -e "$work/Previous.app" ]]; then mv "$work/Previous.app" "$app"; fi
    exit 1
fi
printf "Installed: %s\n" "$app"
