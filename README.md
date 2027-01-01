<div align="center">

<h1><img src="docs/banner.svg" width="100%" alt="ymusic"></h1>

**Неофициальный клиент Яндекс Музыки для Windows и Linux**

[![Версия](https://img.shields.io/github/v/release/ethermawe/ymusic?style=flat-square&label=релиз&color=c4a7ff)](https://github.com/ethermawe/ymusic/releases/latest)
[![Сборка](https://img.shields.io/github/actions/workflow/status/ethermawe/ymusic/ci.yml?branch=master&style=flat-square&label=сборка)](https://github.com/ethermawe/ymusic/actions/workflows/ci.yml)
[![Лицензия](https://img.shields.io/badge/лицензия-GPL--3.0+-7965a4?style=flat-square)](LICENSE)

[**Скачать**](https://github.com/ethermawe/ymusic/releases/latest)　·　[Установка](#установка)　·　[Возможности](#возможности)　·　[Моды](docs/MODDING.md)　·　[Клавиши](#горячие-клавиши)　·　[Сборка](#сборка-из-исходников)

<img src="docs/screenshots/wave-dark-subs.png" width="100%" alt="Моя волна в ymusic. Слева очередь треков, в центре обложка с визуализатором, справа синхронный текст">

</div>

## Установка

Выберите сборку для **x86-64**. В [последнем релизе](https://github.com/ethermawe/ymusic/releases/latest) также есть архивы для ручной установки.

| Система | Скачать 0.4.0 | Как запустить |
| :--- | :--- | :--- |
| **Windows** | [Установщик][setup] · [Портативная версия][portable] | Откройте скачанный `.exe`. Портативная версия работает без установки. |
| **Linux** | [AppImage][appimage] | В свойствах файла разрешите запуск как программы и откройте его. |
| **Ubuntu 24.04** | [Пакет .deb][deb] | В папке загрузок выполните `sudo apt install ./ymusic_0.4.0_amd64.deb`. |
| **Arch Linux** | [Пакет .pkg.tar.zst][arch] | В папке загрузок выполните `sudo pacman -U ./ymusic-0.4.0-1-x86_64.pkg.tar.zst`. |

В Arch Linux также можно установить [ymusic-bin из AUR][aur] командой `yay -S ymusic-bin` или `paru -S ymusic-bin`. Версия в AUR может отставать от релиза.

При первом запуске отсканируйте QR-код и подтвердите вход в аккаунт Яндекса. Если вы уже пользуетесь ymusic, AppImage по умолчанию подхватит ваши настройки и моды.

<details>
<summary><b>Запуск AppImage из терминала и без FUSE</b></summary>

Выполните в папке со скачанным файлом

```sh
chmod +x ymusic-0.4.0-x86_64.AppImage
./ymusic-0.4.0-x86_64.AppImage
```

Если система сообщает об ошибке FUSE, запустите `./ymusic-0.4.0-x86_64.AppImage --appimage-extract-and-run`.

AppImage и пакет для Ubuntu собираются на Ubuntu 24.04 со своей копией Qt. На более старых системах может не хватить нужной версии системных библиотек.

</details>

## Возможности

### Музыка и коллекция

Запустите «Мою волну» по треку, артисту, альбому или плейлисту. В коллекции можно закрепить любимые плейлисты, скрыть отдельные треки и найти недавно прослушанные записи. SlopLess помечает музыку, созданную с помощью ИИ, и позволяет скрыть её.

| Плейлист и отметки SlopLess | «Моя волна» с очередью треков |
| :---: | :---: |
| [![Плейлист](docs/screenshots/playlist.png)](docs/screenshots/playlist.png) | [![Моя волна](docs/screenshots/wave-dark.png)](docs/screenshots/wave-dark.png) |

- **Звук.** Переключайтесь между обычным качеством, HQ и Lossless FLAC без потери позиции. Можно настроить нормализацию громкости, скорость и таймер сна.
- **Офлайн.** Сохраняйте альбомы и плейлисты в раздел «Загружено» или экспортируйте треки в MP3 и FLAC. Для временного кэша плеер использует до 1 ГБ.
- **Устройства.** Включите **Настройки → Интеграции → Устройства** и выберите компьютер в плеере на телефоне. Через Ynison можно продолжить трек на другом устройстве и управлять воспроизведением. Яндекс Станции пока не поддерживаются.

### Полноэкранный плеер

Палитра и фон меняются вместе с обложкой, а визуализатор реагирует на звук. Если для трека есть синхронный текст, плеер подсвечивает текущую строку. Для поиска текстов также используется LRCLIB.

![Полноэкранный плеер с обложкой, спектром и текстом песни](docs/screenshots/imersive-player.png)

### Оформление и интеграции

- **Theme Studio** позволяет создать светлую или тёмную тему, изменить шрифт и скругление углов, сохранить оформление в файл `.ymtheme` и поделиться им. В Linux можно использовать цвета Quickshell, Noctalia и wal.
- **Системное управление** работает через MPRIS в Linux и SMTC в Windows. В Linux поддерживаются `playerctl`, Waybar, KDE и GNOME.
- **Discord** показывает текущий трек в статусе, а **Last.fm** сохраняет историю прослушивания.
- **Моды** на QML и JavaScript меняют интерфейс без пересборки. Установите архив `.ymmod` через **Настройки → Моды**. Для разработки пригодятся [руководство](docs/MODDING.md), [примеры](examples/mods/) и [описание API](docs/ymusic.d.ts).

## Горячие клавиши

| Клавиши | Действие |
| :--- | :--- |
| <kbd>Пробел</kbd> | Воспроизведение или пауза |
| <kbd>Ctrl</kbd> + <kbd>←</kbd> / <kbd>→</kbd> | Предыдущий или следующий трек |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>←</kbd> / <kbd>→</kbd> | Перемотка, по умолчанию на 10 секунд |
| <kbd>Ctrl</kbd> + <kbd>↑</kbd> / <kbd>↓</kbd> | Громкость, по умолчанию с шагом 5% |
| <kbd>Ctrl</kbd> + <kbd>K</kbd> или <kbd>Ctrl</kbd> + <kbd>F</kbd> | Поиск музыки, а в открытых настройках — поиск параметра |
| <kbd>Ctrl</kbd> + <kbd>,</kbd> | Открыть или закрыть настройки |

<details>
<summary><b>Режимы воспроизведения, масштаб и управление модами</b></summary>

| Клавиши | Действие |
| :--- | :--- |
| `Ctrl + Alt + M` | Выключить или вернуть звук |
| `Ctrl + Alt + S` | Переключить перемешивание |
| `Ctrl + Alt + R` | Сменить режим повтора |
| <kbd>Ctrl</kbd> + <kbd>+</kbd> / <kbd>−</kbd> | Изменить масштаб интерфейса |
| `Ctrl + 0` | Вернуть исходный масштаб |
| `Ctrl + Shift + R` | Перезагрузить включённые моды |
| `Esc` | Закрыть настройки или вернуться назад |

</details>

## Сборка из исходников

[Ядро на Rust](src/) отвечает за воспроизведение, очередь, кэш и работу с API. [Интерфейс на Qt Quick](src-qt/qml/) общается с ядром через [C++](src-qt/YMusicBackend.cpp) и [Rust FFI](src/ffi.rs).

Понадобятся Rust stable, CMake 3.20+, компилятор C++20 и Qt 6 с модулями Core, Gui, Widgets, Quick, Qml, QuickControls2, Network, ShaderTools, Svg и Concurrent. В CI используется Qt 6.8. При первой конфигурации CMake загружает Google Sans Flex и Material Symbols Rounded.

<details>
<summary><b>Linux · Ninja и ALSA</b></summary>

Установите Ninja, pkg-config и заголовочные файлы ALSA. Из корня репозитория выполните

```sh
cargo build --release --locked --lib
cmake -S src-qt -B build-qt -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build-qt -j4
./build-qt/ymusic-qml
```

Для установки в систему выполните `sudo cmake --install build-qt --prefix /usr/local`. В Arch Linux пакет можно собрать и установить командой `makepkg -si`.

Сборка [AppImage и .deb](packaging/linux/bundle.sh) и [проверка в Ubuntu](packaging/linux/check-ubuntu.sh) выполняются в [GitHub Actions](.github/workflows/ci.yml).

</details>

<details>
<summary><b>Windows · MSVC x64</b></summary>

Откройте PowerShell с окружением MSVC и добавьте каталог `bin` вашей сборки Qt в `PATH`.

```powershell
cargo build --release --locked --lib
cmake -S src-qt -B build-qt -A x64
cmake --build build-qt --config Release
cmake --install build-qt --config Release --prefix dist
windeployqt --qmldir src-qt/qml --release --no-translations --no-opengl-sw dist/ymusic-qml.exe
```

Исходники [установщика Windows](packaging/windows/setup/) находятся в отдельном проекте на Rust.

</details>

<details>
<summary><b>Параметры запуска и диагностика</b></summary>

- `--safe-mode` запускает клиент без модов. Можно также удерживать Shift при запуске.
- `--graphics=vulkan` и `--graphics=opengl` переключают графический бэкенд.
- Для входа по токену можно использовать переменную окружения `YM_TOKEN`. В Linux поддерживается файл `~/.config/ymusic/token`.
- Ключи Last.fm можно указать в настройках интеграций или задать `LASTFM_API_KEY` и `LASTFM_API_SECRET` перед сборкой Rust.
- `YM_DISCORD_CLIENT_ID` переопределяет ID приложения Discord. В Vesktop и Vencord локальный предпросмотр статуса может отличаться от того, что видят другие пользователи.

</details>

## Лицензия и благодарности

ymusic распространяется по [GNU GPL 3.0 или более поздней версии](LICENSE) и использует неофициальный API Яндекс Музыки. При работе над клиентом использовались [yandex-music-api](https://github.com/MarshalX/yandex-music-api) и [SlopLess](https://slopless.art).

Часть компонентов QML, дизайн-токенов, системы тем, рендереров и шейдеров адаптирована из [Swiftify](https://github.com/swiftify-org/swiftify) (© 2026 shred0s, GPL-3.0-or-later). Библиотеки [material-color-utilities и rounded-polygon-qmljs](src-qt/third_party/) распространяются по Apache-2.0.

[setup]: https://github.com/ethermawe/ymusic/releases/download/v0.4.0/ymusic-v0.4.0-windows-x86_64-setup.exe
[portable]: https://github.com/ethermawe/ymusic/releases/download/v0.4.0/ymusic-v0.4.0-windows-x86_64.exe
[appimage]: https://github.com/ethermawe/ymusic/releases/download/v0.4.0/ymusic-0.4.0-x86_64.AppImage
[deb]: https://github.com/ethermawe/ymusic/releases/download/v0.4.0/ymusic_0.4.0_amd64.deb
[arch]: https://github.com/ethermawe/ymusic/releases/download/v0.4.0/ymusic-0.4.0-1-x86_64.pkg.tar.zst
[aur]: https://aur.archlinux.org/packages/ymusic-bin
