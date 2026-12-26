<p align="center">
  <img src="docs/visuals/banner.svg" alt="WinMac Plus · GTA VI story mode · Trainer and save editor for Apple Silicon" width="100%">
</p>

<p align="center">
  <a href="https://github.com/MRX7999/GTA6-WinMac-Plus/releases/tag/v1.1.0"><img src="docs/visuals/release.svg" alt="Release v1.1.0"></a>
  <img src="docs/visuals/platform.svg" alt="macOS · Apple Silicon">
  <img src="docs/visuals/ui.svg" alt="SwiftUI · native">
  <img src="docs/visuals/graphics.svg" alt="MetalFX · FG">
  <a href="LICENSE"><img src="docs/visuals/license.svg" alt="License: GPL-3.0-or-later"></a>
</p>

<p align="center">
  <b>A story-mode trainer and a separate save slot editor for GTA VI on Mac.</b><br>
  English · <a href="README.ru.md">Русский</a> · <a href="#downloads">Downloads</a> · <a href="#panel">Trainer</a> · <a href="#library">Saves</a> · <a href="docs/BUILD.md">Build</a>
</p>

## Downloads

| File | Contents |
| :--- | :--- |
| [**Trainer · ZIP**](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/download/v1.1.0/WinMac-Plus-Trainer-v1.1.0.zip) | WinMac Plus 1.1, launcher and matching `wmplus-story.dll`. |
| [**Save editor · ZIP**](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/download/v1.1.0/WinMac-Plus-Saves-v1.1.0.zip) | WinMac Plus Saves 1.0 with a searchable catalog. No save payloads. |
| [**Checksums · SHA-256**](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/download/v1.1.0/SHA256SUMS.txt) | Both archives from the [private v1.1.0 release](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/tag/v1.1.0). |

These are replacement components for an **existing WinMac-Plus installation**, not a game installer. Sign in to GitHub with access to this repository to download them. If your setup works, there is nothing to reinstall.

## Launch

```bash
"$HOME/Games/Play WinMac Plus.command"
```

Append `--settings` to choose a display preset before launch. **1440p · Баланс** uses 1920×1080 game output, a 2560×1440 Metal target, FSR 4.1.1 RG and MetalFX frame generation. The 16:9 window fits an ultrawide display without stretching or forcing fullscreen. This is not DLSS or a guaranteed frame rate.

<a name="panel"></a>
## Trainer

<p align="center">
  <img width="32%" src="docs/images/money.png" alt="Money">
  <img width="32%" src="docs/images/weapons.png" alt="Weapons and ammunition">
  <img width="32%" src="docs/images/vehicles.png" alt="Vehicle selection and access">
</p>

<details>
<summary>Show Skills and Mods</summary>
<p align="center">
  <img width="46%" src="docs/images/skills.png" alt="Skills">
  <img width="46%" src="docs/images/mods.png" alt="Mods">
</p>
</details>

Press `⌥ Esc` to release the cursor, then focus the panel. Wait for «На связи» before sending an action. The screenshots use simulated values, not personal game data.

| Key | Page | What it does |
| :--- | :--- | :--- |
| `⌘1` | Деньги · Money | Add an amount to the current balance. |
| `⌘2` | Навыки · Skills | Set four character attributes or the relationship level. |
| `⌘3` | Оружие · Weapons | Search 106 items and choose ammunition. |
| `⌘4` | Моды · Mods | Health, armor, wanted level, stamina, outfits and character controls. |
| `⌘5` | Транспорт · Vehicles | Search 329 models in 25 categories by name or model code. |
| `F4` or `Fn + F4` | In-game menu | Open the built-in menu while the game has focus. |

The story-mode «Без ключа» action targets the current car or the nearest unoccupied driver's seat within 5 m. It does not grant the Key Cloner story item. Some vehicle classes do not support seating or access actions.

<a name="library"></a>
## Save library

```bash
open "$HOME/Games/WinMac Plus Saves.app"
```

<p align="center"><img src="docs/images/saves.png" width="94%" alt="WinMac Plus Saves preview with the 34% checkpoint selected"></p>

[**30 featured checkpoints, including 34%**](docs/SAVES.md) · [133 catalog entries](save-editor/Catalog.json) · [20 original archive references](save-editor/Sources.json)

1. Quit the game and Plus panel. Search the editor by percentage, chapter or mission.
2. Review the proposed slot and confirm. The app makes and verifies a backup before changing the profile.
3. Choose «Запустить Plus», then **Pause → Game → Load** and select the slot.

The editor manages whole save slots. It does not rewrite arbitrary fields or touch autosaves and the first five manual slots. It selects a free slot from 6 to 15 and only reuses its own last copy if it is still byte-identical. In-game edits cause the slot to be left alone.

Plus uses `~/Library/Application Support/WinMac/Odyssey/Plus/`. The active profile is in `Saves`, offline payloads in `SaveLibrary/Items`, and snapshots in `Backups`. Keep these separate from WinMac, WinMac-F4 and VODKA. You can [rebuild the library offline](docs/BUILD.md#offline) from the original ZIPs.

## Restore components

Run this from the cloned repository with GitHub CLI signed in to an account that has access:

```bash
./scripts/fetch-release.sh
```

It downloads both ZIPs, checks the [pinned SHA-256 values](docs/releases/v1.1.0.sha256), verifies local signatures and extracts to `build/v1.1.0/`. Already downloaded both files? Use `./scripts/fetch-release.sh "$HOME/Downloads"` instead. Neither command installs anything.

With the game closed, back up the previous components to a separate directory. Copy only the files and apps shown here to their corresponding locations. **Do not replace the whole WinMac-Plus or target folder.** Keep the trainer app and story DLL from the same archive together.

```text
~/Games/
├── Play WinMac Plus.command
├── WinMac-Plus/
│   ├── WinMac Plus.app
│   └── target/x86_64-pc-windows-gnullvm/release/wmplus-story.dll
└── WinMac Plus Saves.app
```

Verify without launching the game:

```bash
"$HOME/Games/Play WinMac Plus.command" --check
"$HOME/Games/WinMac Plus Saves.app/Contents/MacOS/PlusSaves" --check
```

If a check fails, restore the previous components. This kit targets game build 1.0.2.1 and the WinMac 0.1.16 host patched for F4 and Plus. Frame generation requires a supported GPU and macOS 26 or later. Both apps are ad hoc signed, not notarized by Apple.

## Source map

- [**Trainer**](trainer/): SwiftUI panel, [story module](trainer/Story.cpp), [vehicle controls](trainer/Transport.hpp) and [display presets](trainer/DisplayMode.swift).
- [**Save editor**](save-editor/): [interface](save-editor/Chooser.swift), [slot safety and backups](save-editor/Store.swift) and [isolated tests](save-editor/Tests.swift).
- [**WinMac integration**](winmac/): F4 and Plus patches, Fit window correction and [build instructions](docs/BUILD.md).

No game files, Wine, GPTK, FSR weights, personal settings, logs, saves or backups are included. Unofficial, single-player only. [GPL-3.0-or-later](LICENSE) · [WinMac](NOTICE) · [VI Trainer](trainer/VI-Trainer/LICENSE) · [Credits and licenses](docs/BUILD.md#credits).
