#!/bin/bash
set -euo pipefail
umask 077
cd -P "$(dirname "$0")/.."
source plus/env.sh
verify_vendor
mkdir -p "$out" target/checks
"${cxx[@]}" -c plus/VI-Trainer/src/runtime.cpp -o "$out/standalone-check.o"
"${cxx[@]}" -c plus/VI-Trainer/src/selftest.cpp -o "$out/check.o"
tools/macos/gnullvm-cc.sh -static -s -municode "$out/check.o" "$out/standalone-check.o" \
  -lstdc++ -lwinpthread -luser32 -lgcc_eh -lgcc -o target/checks/trainer-check.exe
"$WINE" "$PWD/target/checks/trainer-check.exe" "$(to_wine "$(exe_path)")"
