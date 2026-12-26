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
  <b>Панель читов для сюжетного режима и отдельный редактор слотов сохранений.</b><br>
  <a href="README.md">English</a> · Русский · <a href="#downloads">Скачать</a> · <a href="#panel">Панель</a> · <a href="#library">Сохранения</a> · <a href="docs/BUILD.md">Сборка</a>
</p>

<a name="downloads"></a>
## Скачать

| Файл | Что внутри |
| :--- | :--- |
| [**Панель читов · ZIP**](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/download/v1.1.0/WinMac-Plus-Trainer-v1.1.0.zip) | WinMac Plus 1.1, команда запуска и парная библиотека `wmplus-story.dll`. |
| [**Редактор сохранений · ZIP**](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/download/v1.1.0/WinMac-Plus-Saves-v1.1.0.zip) | WinMac Plus Saves 1.0 с поиском и каталогом. Самих сохранений в архиве нет. |
| [**Проверить файлы · SHA-256**](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/download/v1.1.0/SHA256SUMS.txt) | Контрольные суммы обоих архивов из [приватного релиза v1.1.0](https://github.com/MRX7999/GTA6-WinMac-Plus/releases/tag/v1.1.0). |

Это комплект для **уже настроенной WinMac-Plus**, не установщик игры. Для скачивания войди в GitHub под аккаунтом с доступом к репозиторию. Если Plus уже работает, переустанавливать ничего не нужно.

## Запуск на Mac

```bash
"$HOME/Games/Play WinMac Plus.command"
```

Чтобы выбрать графику до запуска, добавь `--settings`. Для ультраширокого монитора выбери **1440p · Баланс**: вывод игры 1920×1080, окно Metal до 2560×1440, FSR 4.1.1 RG и генерация кадров MetalFX. Окно сохраняет пропорции 16:9 и не принуждает к полноэкранному режиму. Это не DLSS и не обещание фиксированной частоты кадров.

<a name="panel"></a>
## Панель читов

<p align="center">
  <img width="32%" src="docs/images/money.png" alt="Деньги">
  <img width="32%" src="docs/images/weapons.png" alt="Оружие и патроны">
  <img width="32%" src="docs/images/vehicles.png" alt="Транспорт и доступ к машине">
</p>

<details>
<summary>Показать вкладки «Навыки» и «Моды»</summary>
<p align="center">
  <img width="46%" src="docs/images/skills.png" alt="Навыки">
  <img width="46%" src="docs/images/mods.png" alt="Моды">
</p>
</details>

В игре нажми `⌥ Esc`, затем выбери окно панели. Дождись статуса «На связи»: действия выполняются только после нажатия. На снимках показан интерфейс с тестовыми значениями, а не данные прохождения.

| Клавиши | Раздел | Действия |
| :--- | :--- | :--- |
| `⌘1` | Деньги | Добавить выбранную сумму к текущему балансу. |
| `⌘2` | Навыки | Выбрать персонажа, выставить четыре навыка или уровень отношений. |
| `⌘3` | Оружие | Найти один из 106 предметов, выдать оружие и патроны. |
| `⌘4` | Моды | Здоровье, броня, розыск, выносливость, одежда и персонаж. |
| `⌘5` | Транспорт | Найти модель по названию или коду. В каталоге 329 моделей и 25 категорий. |
| `F4` или `Fn + F4` | Меню в игре | Открыть встроенное меню, не переключаясь на панель. |

«Без ключа» действует на текущую машину или ближайшую машину без водителя в пределах 5 м. Это функция сюжетного режима, не выдача предмета Key Cloner. Для отдельных типов транспорта посадка и доступ недоступны.

<a name="library"></a>
## Сохранения

```bash
open "$HOME/Games/WinMac Plus Saves.app"
```

<p align="center"><img src="docs/images/saves.png" width="94%" alt="Тестовый каталог WinMac Plus Saves, выбрана точка 34% «Перерыв на кофе»"></p>

[**30 этапов, включая 34% «Перерыв на кофе»**](docs/SAVES.md) · [Все 133 версии](save-editor/Catalog.json) · [20 исходных архивов](save-editor/Sources.json)

1. Закрой игру и панель Plus. В редакторе найди этап по проценту, главе или названию миссии.
2. Проверь предложенный слот и подтверди выбор. Приложение сначала создаёт и сверяет резервную копию.
3. Нажми «Запустить Plus». В игре открой **Пауза → Игра → Загрузить** и выбери нужный слот.

Редактор управляет слотами, а не меняет поля внутри сейва. Он оставляет в покое автосохранение и первые пять ручных слотов. Для новой точки использует слот 6–15. Повторная замена возможна, только пока установленная редактором копия не изменилась. Если игра записала новый прогресс, редактор ищет другое место.

Данные Plus находятся в `~/Library/Application Support/WinMac/Odyssey/Plus/`: `Saves` содержит профиль, `SaveLibrary/Items` хранит библиотеку, `Backups` хранит копии. Не объединяй эти каталоги с WinMac, WinMac-F4 или VODKA. Если сохранились исходные ZIP, библиотеку можно [собрать заново без интернета](docs/BUILD.md#offline).

## Восстановление компонентов

Из корня клона запусти одну команду. Нужен настроенный GitHub CLI с доступом к этой приватной репе.

```bash
./scripts/fetch-release.sh
```

Скрипт скачает оба ZIP, сверит их с [закреплёнными SHA-256](docs/releases/v1.1.0.sha256), проверит подписи и распакует в `build/v1.1.0/`. Если оба ZIP уже лежат в «Загрузках», используй `./scripts/fetch-release.sh "$HOME/Downloads"`. Скрипт ничего не устанавливает.

После выхода из игры сохрани старые версии нужных компонентов в отдельную папку. Переноси только указанные файлы и приложения в соответствующие места существующей сборки. **Не заменяй целиком папки WinMac-Plus и target**. Панель и DLL должны быть из одного архива.

```text
~/Games/
├── Play WinMac Plus.command
├── WinMac-Plus/
│   ├── WinMac Plus.app
│   └── target/x86_64-pc-windows-gnullvm/release/wmplus-story.dll
└── WinMac Plus Saves.app
```

Проверка без запуска игры:

```bash
"$HOME/Games/Play WinMac Plus.command" --check
"$HOME/Games/WinMac Plus Saves.app/Contents/MacOS/PlusSaves" --check
```

Если проверка не прошла, верни прежние компоненты из своей копии. Сборка рассчитана на версию игры 1.0.2.1 и модифицированный хост WinMac 0.1.16 с F4 и Plus. Для генерации кадров нужен совместимый GPU и macOS 26 или новее. Приложения подписаны локально, без нотариального заверения Apple.

## Исходники

- [**Панель и читы**](trainer/): SwiftUI, [игровой модуль](trainer/Story.cpp), [транспорт](trainer/Transport.hpp) и [пресеты изображения](trainer/DisplayMode.swift).
- [**Редактор**](save-editor/): [интерфейс](save-editor/Chooser.swift), [логика слотов и копий](save-editor/Store.swift), [изолированные тесты](save-editor/Tests.swift).
- [**Интеграция с WinMac**](winmac/): патчи F4, подключение Plus, коррекция окна Fit и [инструкция по сборке](docs/BUILD.md).

Игра, Wine, GPTK, веса FSR, персональные настройки, логи, сохранения и резервные копии не входят в комплект. Неофициальный проект для одиночного режима. [GPL-3.0-or-later](LICENSE) · [WinMac](NOTICE) · [VI Trainer](trainer/VI-Trainer/LICENSE) · [Благодарности и лицензии](docs/BUILD.md#credits).
