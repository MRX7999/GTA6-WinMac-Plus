#!/bin/bash
# Single-player Plus. LaunchServices reuses the panel if it is already open.
set -euo pipefail
umask 077
unset CDPATH BASH_ENV ENV
export PATH="/opt/homebrew/opt/rustup/bin:/opt/homebrew/bin:/usr/local/bin:$HOME/.cargo/bin:/usr/bin:/bin:/usr/sbin:/sbin"
fail() { printf 'WinMac Plus: %s\n' "$*" >&2; exit 1; }
cd -P "$(dirname "$0")/WinMac-Plus" || fail 'Оставь WinMac-Plus рядом с этой командой.'
app="$PWD/WinMac Plus.app"
run="$app/Contents/MacOS/WinMacPlus"
[[ -f .winmac-root && -x "$run" && -x tools/macos/repro-native.sh ]] || fail 'Не найдена сборка WinMac Plus.'
/usr/bin/codesign --verify --deep --strict "$app" || fail 'Проверь подпись приложения.'
case "$#:$*" in
    0:) exec /usr/bin/open "$app" ;;
    1:--check) exec "$run" --check ;;
    1:--settings) exec /usr/bin/open "$app" --args --settings ;;
    *) fail 'Без параметров: игра с панелью Plus. --settings: выбрать графику до старта. --check: проверка без игры.' ;;
esac
