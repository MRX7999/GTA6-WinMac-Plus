#!/bin/bash
# Recreate the patched source only. Never edit, link or build in the donor.
set -euo pipefail
umask 077
unset CDPATH GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
repo="$(cd -P "$(dirname "$0")/.." && pwd)"
base=7f643b48d71366e11519baeffdcefd0818aacac5
[[ $# == 1 && -d "$1" ]] || { echo "Usage: $0 /path/to/local/WinMac" >&2; exit 2; }
donor="$(cd -P "$1" && pwd)"
git -C "$donor" cat-file -e "$base^{commit}" || {
    echo "The local Git checkout must contain WinMac $base." >&2; exit 1;
}
(cd "$repo/trainer/VI-Trainer" && /usr/bin/shasum -a 256 --check --quiet ../vendor.sha256)
out="$repo/build"
dest="$out/WinMac-Plus"
[[ ! -L "$out" && ! -e "$dest" && ! -L "$dest" ]] || {
    echo "Refusing to overwrite $dest. Move your previous build first." >&2; exit 1;
}
mkdir -p "$out"
stage="$(mktemp -d "$out/.prepare.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
git -C "$donor" archive --format=tar "$base" | tar -xf - -C "$stage"
cd "$stage"
test -f .winmac-root
# git apply must not find the enclosing kit's .git and skip subdirectory paths.
export GIT_CEILING_DIRECTORIES="$out"
patch_in() {
    git apply --check --whitespace=nowarn "$repo/$1"
    git apply --whitespace=nowarn "$repo/$1"
}
patch_in winmac/f4-menu.patch
patch_in winmac/plus-host.patch
install -m 600 "$repo/winmac/story.rs" apps/winmac/src/trainer/story.rs
mkdir -p plus/VI-Trainer/src
install -m 600 "$repo"/trainer/*.{swift,cpp,hpp,md,txt,plist,example.json,sha256} plus/
install -m 700 "$repo"/trainer/*.sh plus/
install -m 600 "$repo"/trainer/VI-Trainer/{LICENSE,THIRD_PARTY_NOTICES.md} plus/VI-Trainer/
install -m 600 "$repo"/trainer/VI-Trainer/src/*.{cpp,hpp,inc} plus/VI-Trainer/src/
(cd plus/VI-Trainer && /usr/bin/shasum -a 256 --check --quiet ../vendor.sha256)
fit=plus/display-fit
mkdir -p "$fit"/tools/{macos,metal}
cp -R tools/macos/{metal-bridge.sh,fsr4} "$fit/tools/macos/"
cp -R tools/metal/{bridge,fg-projection,frame-replay} "$fit/tools/metal/"
patch_in winmac/fit/bridge.patch
install -m 600 "$repo/winmac/fit/odyssey-fit.h" "$fit/tools/metal/bridge/"
install -m 600 "$repo/winmac/fit/Geometry.m" "$fit/"
grep -q 'story::frame' apps/winmac/src/trainer.rs
grep -q 'odyssey_maintain' "$fit/tools/macos/metal-bridge.sh"
cd "$out"
[[ ! -e "$dest" && ! -L "$dest" ]]
mv "$stage" "$dest"
trap - EXIT
printf 'WinMac %.12s + F4 + Plus + Fit: %s\n' "$base" "$dest"
