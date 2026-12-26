# Сборка и проверка / Build and test

[Русский](../README.ru.md) · [English](../README.md) · [Закреплённые суммы / Pinned checksums](releases/v1.1.0.sha256)

Скрипты запускаются из корня **этого** репозитория и используют отдельный каталог `build/`. Они не устанавливают игру, не заменяют работающую сборку и не начинают игровой сеанс. Для простого восстановления приложений используй [готовый релиз](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/tag/v1.1.0).

Run the commands from the root of this repository. They stage files under `build/`, outside the live installation. For a second build, move the previous output aside first. Do not use the WinMac, WinMac-F4 or VODKA save directories as a substitute for the Plus profile.

## Что потребуется / Requirements

| Компонент / Component | Требования / Requirements |
| :--- | :--- |
| SwiftUI | Apple Silicon, Apple command line tools with Swift, AppKit, iconutil and codesign. Deployment target: macOS 15. |
| MetalFX FG | macOS 26 or newer and a GPU supporting MetalFX frame interpolation. The panel performs a capability check. |
| Trainer DLL | Homebrew LLVM, LLD and MinGW-w64 under `/opt/homebrew`. The bridge and DLL target x86-64 Wine, not ARM64EC. |
| WinMac | Local Git checkout containing [0.1.16 at 7f643b48](https://github.com/sahib453/WinMac/tree/7f643b48d71366e11519baeffdcefd0818aacac5). Host rebuilds use Rust 1.98.1 with `x86_64-pc-windows-gnullvm` and a populated offline Cargo cache. |
| Save library | Python 3.9+ standard library for optional offline ZIP verification. No Python is needed to open the SwiftUI app. |

## Редактор / Save editor

```bash
./scripts/build-saves.sh --test
./scripts/build-saves.sh
```

Тест создаёт искусственные данные в новой папке `build/save-build.*` и удаляет их после проверки. Остаются две картинки интерфейса. Обычная сборка создаёт `build/WinMac Plus Saves.app` с каталогом, но без файлов сохранений.

The QA build checks search, the five protected slots, insertion, swapping, backup round trips, and rejection of busy, stale, full, changed or corrupt entries. It uses synthetic buffers and a simulated session marker. Production builds keep the real process checks. Both modes leave the installed app alone.

## Панель и игровой модуль / Trainer and story module

```bash
./scripts/prepare.sh "$HOME/Games/WinMac"
(
  cd build/WinMac-Plus
  ./plus/build-engine.sh
  ./plus/build-panel.sh --bundle-only
)
```

Передай путь к локальному Git-клону WinMac. Скрипт берёт файлы из закреплённого коммита, не копирует рабочие изменения, конфигурацию, пользовательские папки или старые сборки. Новый каталог не должен существовать. Порядок наложения: F4, Plus, отдельная копия моста Fit.

The donor is read via `git archive`, not checked out or modified. The output is source code, not a ready-to-play Wine installation. The DLL is placed under `target/x86_64-pc-windows-gnullvm/release/` inside the new tree. Its matching application is staged under `target/plus/panel-build.*/`. The bundle-only mode validates its signature and renders seven offscreen previews. It never replaces a running app. Do not mix a rebuilt DLL with another panel: the panel checks its embedded copy.

### Fit 16:9

```bash
/usr/bin/clang -fobjc-arc -fblocks -framework AppKit -framework Foundation \
  build/WinMac-Plus/plus/display-fit/Geometry.m -o build/geometry
./build/geometry
```

Проверяется коррекция размеров после позднего сброса Wine и размещение окна на ультрашироком экране. Тест не выводит игру на экран. The geometry test checks 1080p and 1440p targets and leaves the actual display mode unchanged.

### Хост и локальная конфигурация / Host integration

Для запуска нужна своя настроенная среда WinMac: локальные игра 1.0.2.1, Wine x86-64 с D3DMetal, отдельный префикс, закрытый профиль Plus, DXC, базовый Metal и дополнительные компоненты выбранного режима. В архиве нет `winmac.exe`, нативного хоста или среды Wine. Не заменяй хост обычной сборкой без поддержки Plus.

For a host rebuild, first prepare the separate tree, toolchain and runtime dependencies from the [WinMac source](https://github.com/sahib453/WinMac/tree/7f643b48d71366e11519baeffdcefd0818aacac5). Run the engine build before the host so the import library is available. The following commands are for that prepared source tree, not a stock installation:

```bash
(
  cd build/WinMac-Plus
  source plus/env.sh
  cargo build --offline --locked --release -p winmac --target "$triple"
  cargo build --offline --locked --release -p winmac
)
```

With a separately prepared FSR 4.7 runtime, the standard FSR bridge records its absolute path in `target/metal-fsr4/fsr4-root`. The Fit build uses the same runtime. In the prepared tree only:

```bash
(
  set -eu
  cd build/WinMac-Plus
  source plus/env.sh
  runtime="$(cat target/metal-fsr4/fsr4-root)"
  test -d "$runtime/build"
  test ! -e target/metal-odyssey-fit
  WINMAC_FSR4_ROOT="$runtime" WINMAC_BUILD_FSR4=1 \
    sh plus/display-fit/tools/macos/metal-bridge.sh "$PWD/target/metal-odyssey-fit" \
    /opt/homebrew/bin/x86_64-w64-mingw32-gcc
  cp target/metal-fsr4/fsr4-root target/metal-odyssey-fit/fsr4-root
)
```

Используй [graphics.example.json](../trainer/graphics.example.json) как шаблон для локального `plus/graphics.json`. Заполни `exe` и `folder` абсолютными путями на своём Mac. Не отправляй заполненный файл в Git. В шаблоне указано базовое разрешение, оно меняется выбранным режимом в [DisplayMode.swift](../trainer/DisplayMode.swift). Выбери «1440p · Баланс» через `--settings` при первом запуске на новом Mac.

A working environment also needs a real, separate Plus save provider and controls, the matching bridge paths, a writable `bench-logs/` folder and a dedicated `target/wineprefix-play`. The exact launch checks are in [LaunchPlus.swift](../trainer/LaunchPlus.swift). No test directory is a substitute for that profile. Use the two `--check` commands in the [restore guide](../README.md#restore-components) after installing the components.

<a name="offline"></a>
## Офлайн-библиотека / Offline library

```bash
python3 scripts/restore-library.py --check "$HOME/Games/downloads"
python3 scripts/restore-library.py "$HOME/Games/downloads"
```

Первая команда только проверяет. Вторая создаёт **новый** каталог `build/SaveLibrary/Items` при наличии всех 20 исходных ZIP из [списка](../save-editor/Sources.json). Можно указать другую папку. Скрипт не скачивает файлы и не пишет в действующий профиль. При несовпадении суммы ищи исходный архив по номеру страницы, не меняй ожидаемый хеш.

Если библиотека потеряна, закрой игру, панель и редактор. Сделай отдельную копию оставшихся данных Plus. Перенеси только восстановленную папку `Items` в `~/Library/Application Support/WinMac/Odyssey/Plus/SaveLibrary/`, только если там нет другой `Items`. Ничего не помещай напрямую в `Saves`. Проверь редактор с `--check`.

The script verifies every archive and the data/header hashes of all 133 entries before publishing a new local folder. It never extracts arbitrary ZIP paths or writes into the live profile. Restoring the library does not restore a personal playthrough. The [index](SAVES.md) links each featured checkpoint to its original page.

## Архивы / Packaging

```bash
./scripts/package.sh "$HOME/Games"
```

Используй только с полностью проверенной установкой. Команда читает конкретные файлы приложений и парную DLL, проверяет подписи и записывает две копии и `SHA256SUMS.txt` в новый `dist/`. Она не публикует релиз. Пересобранные бинарники и ZIP могут иметь другие даты и контрольные суммы.

The package script uses an explicit file list, not a recursive copy of the installation. It unpacks and compares the result. The [pinned manifest](releases/v1.1.0.sha256) applies to the exact released archives, not a new packaging run.

<a name="credits"></a>
## Авторы и лицензии / Credits and licenses

- **WinMac**: [base v0.1.16](https://github.com/sahib453/WinMac/tree/7f643b48d71366e11519baeffdcefd0818aacac5) and [F4 menu contribution #588](https://github.com/sahib453/WinMac/pull/588). The integration is distributed under [GPL-3.0-or-later](../LICENSE). See the upstream [NOTICE](../NOTICE).
- **VI Trainer**: selected sources based on [IkBrian/VI-Trainer at 22a11a54](https://github.com/IkBrian/VI-Trainer/tree/22a11a543230636cfa323a118f5f0f5cbc6f9540). The local `WM_PLUS_HOST` paths in `features.cpp` and `runtime.cpp` are adaptations, not a pristine upstream checkout. [File hashes](../trainer/vendor.sha256) · [MIT](../trainer/VI-Trainer/LICENSE) · [Third-party credits](../trainer/VI-Trainer/THIRD_PARTY_NOTICES.md).
- **Vehicles**: [gta6master](https://github.com/oakboat/gta6master/blob/c003f0b8ef4bc71f987f0e8abea27a083e6603df/src/vehicle_catalog.inc), Kerosene and other contributors are credited in [Transport-NOTICES.md](../trainer/Transport-NOTICES.md).
- **Catalog**: [VGTimes community save pages](https://vgtimes.ru/games/gta-6/files/cheats/game-saves/). Source links and checksums are included for lookup. The archive contents are not redistributed.
