#!/bin/bash
set -euo pipefail
umask 077
cd -P "$(dirname "$0")/.."
source plus/env.sh
verify_vendor
mkdir -p "$out" "target/$triple/release" target/checks
# Cargo tracks the import library's mtime. An implementation-only update of
# the story DLL must not force a full relink on the next game launch.
stage="$(mktemp -d "$out/story-link.XXXXXX")"
trap 'rm -f "$stage/libwmplus-story.dll.a"; rmdir "$stage"' EXIT
"${cxx[@]}" -c plus/Story.cpp -o "$out/Story.o"
tools/macos/gnullvm-cc.sh -shared -static -s "$out/Story.o" -Wl,--gc-sections \
  -Wl,--out-implib,"$stage/libwmplus-story.dll.a" -lstdc++ -lwinpthread -luser32 -lgcc_eh -lgcc \
  -o "$out/wmplus-story.dll"
if ! cmp -s "$stage/libwmplus-story.dll.a" "$out/libwmplus-story.dll.a"; then
    mv "$stage/libwmplus-story.dll.a" "$out/libwmplus-story.dll.a"
fi
install -m 700 "$out/wmplus-story.dll" "target/$triple/release/wmplus-story.dll"
/opt/homebrew/bin/x86_64-w64-mingw32-objdump -p "$out/wmplus-story.dll" | /usr/bin/grep -E 'DLL Name:|story_open|story_frame'
