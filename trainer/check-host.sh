#!/bin/bash
set -euo pipefail
umask 077
cd -P "$(dirname "$0")/.."
source plus/env.sh
"${cxx[@]}" -c plus/CheckHost.cpp -o "$out/CheckHost.o"
tools/macos/gnullvm-cc.sh -static -s -municode "$out/CheckHost.o" "$out/libwmplus-story.dll.a" -lgcc_eh -lgcc -o "$out/CheckHost.exe"
cmp -s "$out/wmplus-story.dll" "target/$triple/release/wmplus-story.dll"
"$WINE" "$out/CheckHost.exe" "$(to_wine "$(exe_path)")"
