#!/bin/bash
# Local toolchain for both halves of WinMac Plus. This file is sourced in the repository root.
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export RUSTUP_TOOLCHAIN=1.98.1 CARGO_NET_OFFLINE=true CARGO_BUILD_JOBS=3
export CARGO_TARGET_DIR="$PWD/target"
export WINMAC_HELPER_DXC="$PWD/target/dxc-d3dmetal"
export DXC_LIB="$PWD/target/wine-cx/bin/../lib/external/D3DMetal.framework/Versions/A/Resources/libdxcompiler.dylib"
export WINMAC_DXC_JOBS=3
export WINE="$PWD/target/wine-cx/bin/wine" WINEPREFIX="$PWD/target/wineprefix-play"
export WINEDEBUG=-all WINEDLLOVERRIDES='mscoree,mshtml=;winedbg.exe=d;d3d12,d3d12core,dxgi=b'
export PATH_SDK="${PATH_SDK:-/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk}"
if [[ ! -d "$PATH_SDK" ]]; then PATH_SDK="$(/usr/bin/xcrun --sdk macosx --show-sdk-path)"; fi
verify_vendor() {
    (cd plus/VI-Trainer && /usr/bin/shasum -a 256 --check --quiet ../vendor.sha256)
}
triple=x86_64-pc-windows-gnullvm
out="$PWD/target/plus"
tool=/opt/homebrew/opt/mingw-w64/toolchain-x86_64
sys="$tool/x86_64-w64-mingw32"
cxxver="$(/opt/homebrew/bin/x86_64-w64-mingw32-g++ -dumpfullversion)"
cpp="$sys/include/c++/$cxxver"
cxx=(/opt/homebrew/opt/llvm/bin/clang++ --target=x86_64-w64-windows-gnu --sysroot="$sys"
     -include share.h -nostdinc++ -isystem "$cpp" -isystem "$cpp/x86_64-w64-mingw32"
     -isystem "$cpp/backward" -fms-extensions -std=c++20 -fexceptions -fseh-exceptions
     -Wno-nonportable-include-path -DNOMINMAX -DUNICODE -D_UNICODE -D_WIN32_WINNT=0x0A00
     -O2 -ffunction-sections -fdata-sections -Iplus/VI-Trainer/src)
link=(/opt/homebrew/bin/x86_64-w64-mingw32-g++ -static -Wl,--gc-sections)
exe_path() {
    /usr/bin/plutil -extract exe raw -o - plus/graphics.json
}
to_wine() {
    printf 'Z:%s' "$(printf '%s' "$1" | tr '/' '\\')"
}
