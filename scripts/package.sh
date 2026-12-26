#!/bin/bash
# Export only the known files. Never archive the Games folder or the target tree.
set -euo pipefail
umask 077
unset CDPATH BASH_ENV ENV ZIPOPT UNZIP UNZIPOPT
repo="$(cd -P "$(dirname "$0")/.." && pwd)"
[[ $# == 1 && -d "$1" ]] || { echo "Usage: $0 /path/to/Games" >&2; exit 2; }
games="$(cd -P "$1" && pwd)"
train='WinMac-Plus/WinMac Plus.app'
saves='WinMac Plus Saves.app'
lib='WinMac-Plus/target/x86_64-pc-windows-gnullvm/release/wmplus-story.dll'
launcher='Play WinMac Plus.command'
one=WinMac-Plus-Trainer-v1.1.0.zip
two=WinMac-Plus-Saves-v1.1.0.zip
cd "$repo"
[[ ! -L build && ! -e dist && ! -L dist ]] || { echo "Move the previous dist first." >&2; exit 1; }
mkdir -p build
work="$(mktemp -d "$repo/build/.pack.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work"/{trainer,editor,unpacked,release}
for bundle in "$train" "$saves"; do
    codesign --verify --strict --deep "$games/$bundle"
done
cmp "$repo/$launcher" "$games/$launcher"
cmp "$repo/save-editor/Catalog.json" "$games/$saves/Contents/Resources/Catalog.json"
cmp "$games/$lib" "$games/$train/Contents/Resources/Story.bin"
copy() {
    local file="$games/$2" dest="$work/$1/$2"
    [[ -f "$file" && ! -L "$file" ]]
    mkdir -p "$(dirname "$dest")"
    install -m "$3" "$file" "$dest"
}
for kind in trainer editor; do
    if [[ $kind == trainer ]]; then
        bundle="$train"; exe=WinMacPlus
    else
        bundle="$saves"; exe=PlusSaves
    fi
    copy "$kind" "$bundle/Contents/Info.plist" 600
    copy "$kind" "$bundle/Contents/MacOS/$exe" 700
    copy "$kind" "$bundle/Contents/_CodeSignature/CodeResources" 600
    copy "$kind" "$bundle/Contents/Resources/Plus.icns" 600
done
for f in Story.bin Transport-NOTICES.md VI-Trainer-LICENSE.txt VI-Trainer-NOTICES.md \
         WinMac-LICENSE.txt WinMac-NOTICE.txt vehicle-groups.txt vehicles.inc weapons.inc; do
    copy trainer "$train/Contents/Resources/$f" 600
done
copy trainer "$lib" 700
copy trainer "$launcher" 700
copy editor "$saves/Contents/Resources/Catalog.json" 600
cd "$work"
if LC_ALL=C grep -aEril '/Users/|/private/var/folders/|/Volumes/|BEGIN [A-Z ]*PRIVATE KEY|github_pat_|gh[pousr]_[[:alnum:]]{30,}' trainer editor; then
    echo "Review the listed files for local data." >&2; exit 1
fi
(cd trainer && /usr/bin/zip -Xqr "$work/release/$one" "$launcher" WinMac-Plus)
(cd editor && /usr/bin/zip -Xqr "$work/release/$two" "$saves")
for archive in "$one" "$two"; do
    /usr/bin/unzip -tq "release/$archive"
    /usr/bin/unzip -qn "release/$archive" -d unpacked
done
codesign --verify --deep --strict "unpacked/$train" "unpacked/$saves"
diff -qr trainer/WinMac-Plus unpacked/WinMac-Plus
diff -qr "editor/$saves" "unpacked/$saves"
cmp "trainer/$launcher" "unpacked/$launcher"
test -x "unpacked/$launcher"
(cd release && /usr/bin/shasum -a 256 "$one" "$two" > SHA256SUMS.txt && /usr/bin/shasum -a 256 -c SHA256SUMS.txt)
mv release "$repo/dist"
printf 'Verified two archives: %s/dist\n' "$repo"
