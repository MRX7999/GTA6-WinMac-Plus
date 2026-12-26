#!/bin/bash
# Download privately via gh, or pass a directory with the two original ZIPs.
# Only extract bytes that match the manifest recorded in this checkout.
set -euo pipefail
umask 077
unset CDPATH BASH_ENV ENV UNZIP UNZIPOPT
[[ $# -le 1 ]] || { echo "Usage: $0 [download-directory]" >&2; exit 2; }
repo="$(cd -P "$(dirname "$0")/.." && pwd)"
tag=v1.1.0
kit=MRX7999/GTA6-WinMac-Plus
dest="$repo/build/$tag"
[[ ! -L "$repo/build" && ! -e "$dest" && ! -L "$dest" ]] || {
    echo "Move the previous build/$tag first." >&2; exit 1
}
mkdir -p "$repo/build"
work="$(mktemp -d "$repo/build/.download.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir "$work/files" "$work/ready"
if [[ $# -eq 1 ]]; then
    cp "$1/WinMac-Plus-Trainer-$tag.zip" "$1/WinMac-Plus-Saves-$tag.zip" "$work/files/"
else
    gh release download "$tag" --repo "$kit" --dir "$work/files" \
        --pattern "WinMac-Plus-Trainer-$tag.zip" --pattern "WinMac-Plus-Saves-$tag.zip" --pattern SHA256SUMS.txt
    cmp "$work/files/SHA256SUMS.txt" "$repo/docs/releases/$tag.sha256"
fi
cd "$work/files"
/usr/bin/shasum -a 256 --check "$repo/docs/releases/$tag.sha256"
for archive in "WinMac-Plus-Trainer-$tag.zip" "WinMac-Plus-Saves-$tag.zip"; do
    /usr/bin/unzip -qn "$archive" -d "$work/ready"
done
cd "$work/ready"
codesign --verify --deep --strict 'WinMac-Plus/WinMac Plus.app' 'WinMac Plus Saves.app'
cmp 'WinMac-Plus/WinMac Plus.app/Contents/Resources/Story.bin' \
    WinMac-Plus/target/x86_64-pc-windows-gnullvm/release/wmplus-story.dll
test -x 'Play WinMac Plus.command'
cd "$repo"
mv "$work/ready" "$dest"
printf 'Verified components: %s\nNothing installed. See README.ru.md or README.md.\n' "$dest"
