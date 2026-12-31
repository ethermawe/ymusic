/*
 * Swiftify, a spotify player for desktop
 * Copyright (C) 2026  shred0s
 * Modified for ymusic (2026).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import ymusic.ui
import "../settings"

Item {
    id: root

    property int page: 0
    property string activeModTabId: ""
    property string cacheSizeLabel: "—"
    property int themeListRev: 0
    property var fontOptions: ["По умолчанию (Google Sans Flex / система)"]

    readonly property list<string> fades: ["none", "finalSeconds", "entire"]
    readonly property list<string> qualities: ["nq", "hq", "lossless"]
    readonly property list<string> downloadFormats: ["mp3", "flac", "match"]
    readonly property list<string> aiBehaviors: ["skip_if_not_liked", "dislike_if_not_liked", "skip", "dislike", "nothing"]
    readonly property list<string> themeModes: ["auto", "light", "dark"]
    readonly property list<string> schemeVariantIds: ["tonal_spot", "expressive", "vibrant", "fidelity", "monochrome", "neutral"]
    readonly property list<string> schemeVariantLabels: ["Tonal Spot", "Expressive", "Vibrant", "Fidelity", "Monochrome", "Neutral"]
    readonly property list<string> accentQuickSwatches: ["#fc3f1d", "#ff3d8a", "#8b5cf6", "#3b82f6", "#06b6d4", "#10b981", "#f59e0b", "#ef4444"]
    readonly property list<string> backends: ["auto", "vulkan", "opengl"]
    readonly property list<string> discordDisplayModes: ["track", "artist", "app"]
    readonly property list<string> discordActivityTypes: ["listening", "playing"]
    readonly property list<string> lyricsSourceModes: ["yandex_first", "lrclib_first", "lrclib_only", "yandex_only"]
    readonly property list<string> lyricsModeLabels: ["Яндекс → LRCLIB", "LRCLIB → Яндекс", "Только LRCLIB", "Только Яндекс"]
    readonly property list<string> immersivePanels: ["artwork", "lyrics", "queue"]
    readonly property list<string> startupPages: ["home", "wave", "liked", "playlists"]
    readonly property list<real> volumeSteps: [0.02, 0.05, 0.10]
    readonly property list<int> seekSteps: [5, 10, 15, 30]
    readonly property list<real> speedPresets: [0.75, 1.0, 1.25, 1.5]
    readonly property string normalizedPreset: (AppSettings.themePreset === "" || AppSettings.themePreset === "system")
        ? "auto" : AppSettings.themePreset

    readonly property var pageAnchors: [
        [
            { id: "appearance_colors", title: "Цвета и тема" },
            { id: "appearance_type", title: "Шрифт и масштаб" },
            { id: "appearance_themes", title: "Мои темы" },
            { id: "appearance_ui", title: "Интерфейс" }
        ],
        [
            { id: "player_immersive", title: "Полноэкранный плеер" },
            { id: "player_visualizer", title: "Визуализатор" },
            { id: "player_wave", title: "Моя волна" }
        ],
        [
            { id: "audio_stream", title: "Воспроизведение" },
            { id: "audio_ai", title: "Музыка от ИИ" }
        ],
        [
            { id: "controls_motion", title: "Анимации" },
            { id: "controls_input", title: "Прокрутка и громкость" },
            { id: "controls_hotkeys", title: "Горячие клавиши" }
        ],
        [
            { id: "int_discord", title: "Discord" },
            { id: "int_lyrics", title: "Тексты песен" },
            { id: "int_lastfm", title: "Last.fm" },
            { id: "int_ynison", title: "Устройства" }
        ],
        [
            { id: "mods_system", title: "Настройки модов" },
            { id: "mods_installed", title: "Установленные моды" },
            { id: "mods_console", title: "Консоль модов" }
        ],
        [
            { id: "sys_window", title: "Запуск и окно" },
            { id: "sys_graphics", title: "Графика" },
            { id: "sys_account", title: "Аккаунт" },
            { id: "sys_cache", title: "Файлы и кэш" },
            { id: "sys_updates", title: "Обновления" },
            { id: "sys_debug", title: "Отладка" }
        ]
    ]

    readonly property var searchIndex: [
        // Page 0: Оформление
        { page: 0, category: "Оформление", sectionId: "appearance_colors", section: "Цвета и тема", title: "Режим темы", keywords: "theme dark light auto оформление палитра цвета система светлая тёмная" },
        { page: 0, category: "Оформление", sectionId: "appearance_colors", section: "Цвета и тема", title: "Палитра и акцентный цвет", keywords: "accent color matugen custom hex scheme m3 Пресет палитры Material" },
        { page: 0, category: "Оформление", sectionId: "appearance_colors", section: "Цвета и тема", title: "Стикеры на фоне", keywords: "stickers shapes декоративные стикеры фигуры фон" },
        { page: 0, category: "Оформление", sectionId: "appearance_type", section: "Шрифт и масштаб", title: "Шрифт интерфейса", keywords: "font family типографика шрифты" },
        { page: 0, category: "Оформление", sectionId: "appearance_type", section: "Шрифт и масштаб", title: "Скругление углов", keywords: "rounding radius corners острые мягкие Типографика" },
        { page: 0, category: "Оформление", sectionId: "appearance_type", section: "Шрифт и масштаб", title: "Масштаб интерфейса", keywords: "zoom scale dpi размер интерфейса Типографика" },
        { page: 0, category: "Оформление", sectionId: "appearance_themes", section: "Мои темы", title: "Сохранение, экспорт и импорт темы", keywords: "ymtheme json export import reset сброс темы Пользовательские .ymtheme" },
        { page: 0, category: "Оформление", sectionId: "appearance_ui", section: "Интерфейс", title: "Загружать обложки треков и коллекций", keywords: "covers artwork обложки картинки" },
        { page: 0, category: "Оформление", sectionId: "appearance_ui", section: "Интерфейс", title: "Скрыть декоративные фигуры", keywords: "noShapes shapes минимализм фигуры обложки без декоративных" },
        { page: 0, category: "Оформление", sectionId: "appearance_ui", section: "Интерфейс", title: "Сглаживание иконок", keywords: "antialiasing icons иконки обложки" },
        { page: 0, category: "Оформление", sectionId: "appearance_ui", section: "Интерфейс", title: "Компактная боковая панель", keywords: "sidebar collapsed панель меню обложки" },
        { page: 0, category: "Оформление", sectionId: "appearance_ui", section: "Интерфейс", title: "Скрывать нижний плеер при прокрутке", keywords: "playerbar autohide scroll скрытие плеера обложки" },

        // Page 1: Плеер и фон
        { page: 1, category: "Плеер и фон", sectionId: "player_immersive", section: "Полноэкранный плеер", title: "Боковая панель по умолчанию", keywords: "immersive lyrics queue panel полноэкранный Иммерсивный обложка текст очередь" },
        { page: 1, category: "Плеер и фон", sectionId: "player_immersive", section: "Полноэкранный плеер", title: "Круглая обложка", keywords: "round artwork circle круг Иммерсивный" },
        { page: 1, category: "Плеер и фон", sectionId: "player_immersive", section: "Полноэкранный плеер", title: "Живой фон, размытие и реакция на бас", keywords: "living backdrop blur reactivity фон размытие Иммерсивный" },
        { page: 1, category: "Плеер и фон", sectionId: "player_visualizer", section: "Визуализатор", title: "Визуализатор спектра, стиль, форма и чувствительность", keywords: "visualizer bars wave spectrum эквалайзер спектр Аудиовизуализация" },
        { page: 1, category: "Плеер и фон", sectionId: "player_wave", section: "Моя волна", title: "Подсветка и пульсация обложки", keywords: "wave aurora orb squiggle моя волна сфера аврора Экран Кольцевой визуализатор" },

        // Page 2: Звук
        { page: 2, category: "Звук", sectionId: "audio_stream", section: "Воспроизведение", title: "Качество звука", keywords: "flac lossless hq quality аудио качество поток Аудиопоток Обычное" },
        { page: 2, category: "Звук", sectionId: "audio_stream", section: "Воспроизведение", title: "Формат скачанных треков", keywords: "download mp3 flac offline скачивание загрузка Аудиопоток" },
        { page: 2, category: "Звук", sectionId: "audio_stream", section: "Воспроизведение", title: "Выравнивание громкости", keywords: "normalize loudness громкость нормализация Аудиопоток EBU R128" },
        { page: 2, category: "Звук", sectionId: "audio_stream", section: "Воспроизведение", title: "Скорость воспроизведения и пресеты", keywords: "tempo speed pitch скорость темп Аудиопоток" },
        { page: 2, category: "Звук", sectionId: "audio_stream", section: "Воспроизведение", title: "Шаг перемотки клавишами", keywords: "seek step перемотка секунды клавиши Аудиопоток 10 15 30" },
        { page: 2, category: "Звук", sectionId: "audio_stream", section: "Воспроизведение", title: "Затухание таймера сна", keywords: "sleep timer fade таймер сна Аудиопоток" },
        { page: 2, category: "Звук", sectionId: "audio_ai", section: "Музыка от ИИ", title: "Фильтр Яндекс Музыки «Меньше ИИ» и slopless.art", keywords: "ai slop slopless ии нейромузыка пропуск дизлайк треки" },

        // Page 3: Управление
        { page: 3, category: "Управление", sectionId: "controls_motion", section: "Анимации", title: "Режимы производительности", keywords: "preset fps performance motion анимации производительность отклик Пресеты Выразительный Сбалансированный Максимум" },
        { page: 3, category: "Управление", sectionId: "controls_motion", section: "Анимации", title: "Снегопад", keywords: "snowfall снег снежинки зима" },
        { page: 3, category: "Управление", sectionId: "controls_motion", section: "Анимации", title: "Эффекты при лайках и запуске", keywords: "bursts частицы лайк" },
        { page: 3, category: "Управление", sectionId: "controls_motion", section: "Анимации", title: "Анимации интерфейса и фона", keywords: "reduce motion движение фон" },
        { page: 3, category: "Управление", sectionId: "controls_motion", section: "Анимации", title: "Режим производительности", keywords: "performance fps быстродействие" },
        { page: 3, category: "Управление", sectionId: "controls_input", section: "Прокрутка и громкость", title: "Прокрутка и регулировка громкости", keywords: "scroll speed wheel volume step hover прокрутка громкость управление Скорость прокрутки колесом шаг раскрытие" },
        { page: 3, category: "Управление", sectionId: "controls_hotkeys", section: "Горячие клавиши", title: "Сочетания клавиш", keywords: "shortcuts hotkeys keyboard пробел ctrl клавиши Список всех горячих сочетаний" },

        // Page 4: Интеграции
        { page: 4, category: "Интеграции", sectionId: "int_discord", section: "Discord", title: "Discord RPC", keywords: "discord rpc status cover дискорд Rich Presence статус обложка альбом прогресс кнопка" },
        { page: 4, category: "Интеграции", sectionId: "int_lyrics", section: "Тексты песен", title: "Приоритет источников текста, караоке и URL LRCLIB", keywords: "lyrics lrclib karaoke слова тексты караоке" },
        { page: 4, category: "Интеграции", sectionId: "int_lastfm", section: "Last.fm", title: "Скробблинг Last.fm, авторизация и свои API-ключи", keywords: "lastfm scrobble love api скробблинг" },
        { page: 4, category: "Интеграции", sectionId: "int_ynison", section: "Устройства", title: "Синхронизация устройств Ynison и имя устройства", keywords: "ynison connect sync устройства синхронизация" },

        // Page 5: Моды
        { page: 5, category: "Моды", sectionId: "mods_system", section: "Настройки модов", title: "Включение модов, режим разработчика и установка .ymmod", keywords: "mods dev mode ymmod install моды плагины Система" },
        { page: 5, category: "Моды", sectionId: "mods_installed", section: "Установленные моды", title: "Управление установленными модами, порядок и права", keywords: "mod list priority permissions порядок права" },
        { page: 5, category: "Моды", sectionId: "mods_console", section: "Консоль модов", title: "Журнал модов", keywords: "console logs debug консоль логи отладочные сообщения" },

        // Page 6: Система
        { page: 6, category: "Система", sectionId: "sys_window", section: "Запуск и окно", title: "Экран при запуске", keywords: "startup screen home wave запуск старт экран Стартовый Главная Моя волна Мне нравится Плейлисты" },
        { page: 6, category: "Система", sectionId: "sys_window", section: "Запуск и окно", title: "Показывать текущий трек в заголовке окна", keywords: "window title track заголовок окна" },
        { page: 6, category: "Система", sectionId: "sys_window", section: "Запуск и окно", title: "Рамка окна, встроенные кнопки и сворачивание в трей", keywords: "window frame titlebar tray окно рамка трей" },
        { page: 6, category: "Система", sectionId: "sys_graphics", section: "Графика", title: "Выбор рендерера", keywords: "vulkan opengl backend gpu графика рендер Графический движок Авто" },
        { page: 6, category: "Система", sectionId: "sys_account", section: "Аккаунт", title: "Выход из аккаунта", keywords: "account logout yandex аккаунт выход Яндекс Состояние авторизации" },
        { page: 6, category: "Система", sectionId: "sys_cache", section: "Файлы и кэш", title: "Загрузки и кэш обложек", keywords: "cache folder offline clear кэш файлы загрузки Папка загрузок очистка кэша" },
        { page: 6, category: "Система", sectionId: "sys_updates", section: "Обновления", title: "Автообновление, проверка обновлений и версия клиента", keywords: "update github version версия обновление" },
        { page: 6, category: "Система", sectionId: "sys_debug", section: "Отладка", title: "Отладочный циферблат, логи и сброс настроек", keywords: "debug logs reset settings логи сброс отладка Обслуживание" }
    ]

    function fontComboIndex(): int {
        if (!AppSettings.customFontFamily || AppSettings.customFontFamily.length === 0) return 0;
        const idx = fontOptions.indexOf(AppSettings.customFontFamily);
        return idx >= 0 ? idx : 0;
    }

    function nearestVolumeStepIndex(): int {
        let best = 1;
        let minDiff = 999;
        for (let i = 0; i < volumeSteps.length; ++i) {
            const diff = Math.abs(volumeSteps[i] - AppSettings.volumeStep);
            if (diff < minDiff) {
                minDiff = diff;
                best = i;
            }
        }
        return best;
    }

    function nearestSeekStepIndex(): int {
        let best = 1;
        let minDiff = 999;
        for (let i = 0; i < seekSteps.length; ++i) {
            const diff = Math.abs(seekSteps[i] - AppSettings.seekStepSecs);
            if (diff < minDiff) {
                minDiff = diff;
                best = i;
            }
        }
        return best;
    }

    function currentPerformancePreset(): int {
        if (AppSettings.performanceMode) return 2;
        if (AppSettings.motionEnabled && AppSettings.burstsEnabled && AppSettings.livingBackdrop && AppSettings.visualizersEnabled) {
            return 0;
        }
        return 1;
    }

    function applyPerformancePreset(index: int) {
        if (index === 0) {
            AppSettings.performanceMode = false;
            AppSettings.motionEnabled = true;
            AppSettings.burstsEnabled = true;
            AppSettings.livingBackdrop = true;
            AppSettings.visualizersEnabled = true;
        } else if (index === 1) {
            AppSettings.performanceMode = false;
            AppSettings.motionEnabled = true;
            AppSettings.burstsEnabled = false;
            AppSettings.livingBackdrop = true;
            AppSettings.visualizersEnabled = true;
        } else {
            AppSettings.performanceMode = true;
            AppSettings.motionEnabled = false;
            AppSettings.burstsEnabled = false;
            AppSettings.livingBackdrop = false;
            AppSettings.visualizersEnabled = false;
        }
    }

    function findSection(sectionId: string): var {
        if (!sectionId || sectionId.length === 0) return null;
        const pageItems = pages.children;
        for (let i = 0; i < pageItems.length; ++i) {
            const p = pageItems[i];
            if (!p || !p.children) continue;
            for (let j = 0; j < p.children.length; ++j) {
                const c = p.children[j];
                if (c && c.sectionId !== undefined && c.sectionId === sectionId) {
                    return c;
                }
            }
        }
        return null;
    }

    function sectionY(sectionId: string): real {
        const s = findSection(sectionId);
        if (!s) return -1;
        return s.mapToItem(root, 0, 0).y;
    }

    function highlightSection(sectionId: string) {
        const s = findSection(sectionId);
        if (s && s.flashHighlight) {
            s.flashHighlight();
        }
    }

    Component.onCompleted: {
        Qt.callLater(() => {
            root.fontOptions = ["По умолчанию (Google Sans Flex / система)"].concat(Theme.availableFonts());
            if (root.page === 6) {
                root.cacheSizeLabel = AppSettings.cacheSizeText();
            }
        });
    }

    Connections {
        target: Theme
        function onSchemeChanged() { root.themeListRev += 1; }
        function onUserThemesChanged() { root.themeListRev += 1; }
    }

    onPageChanged: {
        if (page === 6) Qt.callLater(() => root.cacheSizeLabel = AppSettings.cacheSizeText());
    }

    component Page: Column {
        width: parent ? parent.width : 0
        spacing: 22
    }

    component CollapseBlock: Item {
        id: block
        property bool shown: true
        default property alias content: innerCol.data

        width: parent ? parent.width : 0
        implicitHeight: shown ? innerCol.implicitHeight : 0
        height: implicitHeight
        visible: implicitHeight > 0.5
        clip: true

        Behavior on implicitHeight {
            enabled: !Appearance.performanceMode && !Appearance.reduceMotion
            NumberAnimation {
                duration: Appearance.motion(240)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curves.expressiveFastSpatial
            }
        }

        Column {
            id: innerCol
            width: parent.width
            spacing: 2
            enabled: block.shown
            opacity: block.shown ? 1.0 : 0.0

            Behavior on opacity {
                enabled: !Appearance.performanceMode && !Appearance.reduceMotion
                NumberAnimation {
                    duration: Appearance.duration(160)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    component StatusRow: Item {
        id: status
        property string label
        property string value
        property bool good: false

        width: parent ? parent.width : 0
        height: 40

        StyledText {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: status.label
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 8
                height: 8
                radius: 4
                color: status.good ? Appearance.colors.primary : Appearance.colors.error
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: status.value
                color: Appearance.colors.onSurfaceVariant
            }
        }
    }

    component KeyRow: Item {
        id: krow
        property string label
        property string shortcut

        width: parent ? parent.width : 0
        height: 36

        StyledText {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            text: krow.label
        }
        Rectangle {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 24
            width: keyText.implicitWidth + 16
            radius: 6
            color: Appearance.colors.surfaceContainerHighest
            border.width: 1
            border.color: Appearance.colors.outlineVariant

            StyledText {
                id: keyText
                anchors.centerIn: parent
                text: krow.shortcut
                font.pixelSize: Appearance.fontSize.smaller
                font.weight: Font.Medium
                color: Appearance.colors.onSurface
            }
        }
    }

    implicitHeight: pages.implicitHeight

    Column {
        id: pages
        width: parent.width

        // 0: Оформление
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 0

            // Живое мини-превью темы
            Rectangle {
                width: parent.width
                implicitHeight: previewRow.implicitHeight + 32
                radius: Appearance.rounding.large
                color: Appearance.colors.surfaceContainerHigh

                RowLayout {
                    id: previewRow
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 16

                    ArtworkImage {
                        Layout.preferredWidth: 68
                        Layout.preferredHeight: 68
                        radius: Appearance.sizes.artworkRadius
                        source: Backend.hasCover ? Backend.nowCover : ""
                        placeholderSymbol: "music_note"
                        fallbackKey: Backend.nowTitle || "ymusic"
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 6

                        TitleText {
                            Layout.fillWidth: true
                            text: {
                                const themes = themeChoices.model
                                for (let i = 0; i < themes.length; ++i) {
                                    if (themes[i].id === root.normalizedPreset)
                                        return themes[i].name
                                }
                                return "Текущая тема"
                            }
                            font.pixelSize: Appearance.fontSize.title
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: (Theme.supportsInterfaceFont(AppSettings.customFontFamily) ? AppSettings.customFontFamily : "Системный шрифт")
                                + "  ·  Скругление " + Math.round(AppSettings.roundingScale * 100) + "%"
                                + "  ·  Масштаб " + Math.round(AppSettings.zoom * 100) + "%"
                            font.pixelSize: Appearance.fontSize.smaller
                            color: Appearance.colors.onSurfaceVariant
                            elide: Text.ElideRight
                        }
                    }

                    Row {
                        visible: previewRow.width >= 520
                        Layout.alignment: Qt.AlignVCenter
                        spacing: -6

                        Repeater {
                            model: [Appearance.colors.primary, Appearance.colors.secondary, Appearance.colors.tertiary]
                            delegate: Rectangle {
                                required property color modelData
                                width: 40
                                height: 40
                                radius: 20
                                border.width: 3
                                border.color: Appearance.colors.surfaceContainerHigh
                                color: modelData
                            }
                        }
                    }
                }
            }

            ContentSection {
                sectionId: "appearance_colors"
                title: "Цвета и тема"
                symbol: "palette"

                ConfigSelection {
                    text: "Режим темы"
                    currentIndex: Math.max(0, root.themeModes.indexOf(AppSettings.themeMode === "system" ? "auto" : AppSettings.themeMode))
                    segments: [
                        Segment { text: "Система"; symbol: "brightness_auto" },
                        Segment { text: "Светлая"; symbol: "light_mode" },
                        Segment { text: "Тёмная"; symbol: "dark_mode" }
                    ]
                    onActivated: (index) => AppSettings.themeMode = root.themeModes[index]
                }

                Flow {
                    id: themeGrid
                    x: 8
                    width: parent.width - 16
                    spacing: 12
                    topPadding: 8
                    bottomPadding: 12
                    readonly property int columns: Math.max(1, Math.floor((width + spacing) / (124 + spacing)))

                    Repeater {
                        id: themeChoices
                        model: root.themeListRev >= 0 ? Theme.themeOptions(Theme.dark) : []

                        delegate: ThemeSwatch {
                            required property var modelData
                            width: Math.floor((themeGrid.width + themeGrid.spacing) / themeGrid.columns) - themeGrid.spacing
                            option: modelData
                            selected: modelData.id === root.normalizedPreset
                            onClicked: Theme.selectPreset(modelData.id)
                            onDeleteRequested: {
                                const removedName = modelData.name;
                                if (Theme.deleteUserTheme(modelData.id)) {
                                    UiState.showToast("Тема «" + removedName + "» удалена");
                                }
                            }
                        }
                    }
                }

                Column {
                    x: 8
                    width: parent.width - 16
                    spacing: 10
                    topPadding: 4
                    bottomPadding: 8
                    visible: root.normalizedPreset === "custom"

                    StyledText {
                        text: "Акцентный цвет и стиль Material 3"
                        font.pixelSize: Appearance.fontSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.onSurfaceVariant
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: root.accentQuickSwatches
                            delegate: RippleButton {
                                id: swatchBtn
                                required property string modelData
                                readonly property bool isCurrent: AppSettings.customAccentColor.toLowerCase() === modelData.toLowerCase()
                                width: 36
                                height: 36
                                padding: 0
                                buttonRadius: Appearance.rounding.small
                                buttonRadiusPressed: Appearance.rounding.verySmall
                                colBackground: modelData
                                colBackgroundHover: modelData
                                backgroundItem.border.width: isCurrent ? 2 : 1
                                backgroundItem.border.color: isCurrent
                                    ? Appearance.colors.onSurface
                                    : Appearance.colors.outlineVariant
                                tooltip: modelData
                                onClicked: AppSettings.customAccentColor = modelData

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: swatchBtn.isCurrent
                                    text: "check"
                                    iconSize: 16
                                    color: Appearance.colors.onPrimary
                                }
                            }
                        }

                        OutlinedTextField {
                            id: customHexField
                            width: 126
                            placeholder: "#FC3F1D"
                            text: AppSettings.customAccentColor
                            onAccepted: AppSettings.customAccentColor = text
                        }
                        Connections {
                            target: customHexField.inputItem
                            function onActiveFocusChanged() {
                                if (!customHexField.inputItem.activeFocus) {
                                    AppSettings.customAccentColor = customHexField.text;
                                }
                            }
                        }

                        TextButton {
                            variant: TextButton.Tonal
                            symbol: "colorize"
                            text: "Выбрать цвет…"
                            onClicked: {
                                accentColorDialog.selectedColor = AppSettings.customAccentColor;
                                accentColorDialog.open();
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        Repeater {
                            model: root.schemeVariantIds.length
                            delegate: TextButton {
                                required property int index
                                readonly property string variantId: root.schemeVariantIds[index]
                                text: root.schemeVariantLabels[index]
                                variant: AppSettings.customSchemeVariant === variantId ? TextButton.Filled : TextButton.Outlined
                                onClicked: AppSettings.customSchemeVariant = variantId
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: path.implicitHeight + automatic.implicitHeight + 24
                    visible: root.normalizedPreset === "auto"

                    OutlinedTextField {
                        id: path
                        x: 8
                        y: 8
                        width: parent.width - 16
                        placeholder: "Путь к JSON-файлу Matugen (необязательно)"
                        text: AppSettings.matugenColorsPath
                        onAccepted: AppSettings.matugenColorsPath = text
                    }
                    TextButton {
                        id: automatic
                        x: 8
                        y: path.y + path.height + 8
                        variant: TextButton.Tonal
                        symbol: "refresh"
                        text: "Найти автоматически"
                        onClicked: {
                            path.text = "";
                            AppSettings.matugenColorsPath = "";
                            Theme.refreshSystemScheme();
                        }
                    }
                    Connections {
                        target: path.inputItem
                        function onActiveFocusChanged() {
                            if (!path.inputItem.activeFocus) {
                                AppSettings.matugenColorsPath = path.text;
                            }
                        }
                    }
                }

                ConfigSwitch {
                    text: "Стикеры на фоне"
                    enabled: !AppSettings.noShapes
                    checked: AppSettings.stickersEnabled
                    onToggledTo: (checked) => AppSettings.stickersEnabled = checked
                }

                NoteText {
                    text: root.normalizedPreset === "custom"
                        ? ("Своя палитра Material 3 (" + AppSettings.customAccentColor + ", " + AppSettings.customSchemeVariant + ").")
                        : (root.normalizedPreset.startsWith("user:")
                            ? "Сохранённая тема"
                            : (root.normalizedPreset !== "auto"
                                ? "Встроенная тема"
                                : (Theme.usingSystemScheme
                                    ? ("Системная схема: " + Theme.systemSchemePath + " (обновляется автоматически)")
                                    : (AppSettings.matugenColorsPath.length > 0
                                        ? ("Файл схемы не найден по пути: " + AppSettings.matugenColorsPath)
                                        : "Цвета зависят от обоев или акцентного цвета системы"))))
                }
            }

            ContentSection {
                sectionId: "appearance_type"
                title: "Шрифт и масштаб"
                symbol: "text_fields"

                RowLayout {
                    x: 8
                    width: parent.width - 16
                    spacing: 12

                    StyledText {
                        Layout.fillWidth: true
                        text: "Шрифт интерфейса"
                        elide: Text.ElideRight
                    }

                    StyledComboBox {
                        id: fontCombo
                        Layout.preferredWidth: 280
                        model: root.fontOptions
                        currentIndex: root.fontComboIndex()
                        onActivated: (index) => {
                            AppSettings.customFontFamily = index <= 0 ? "" : root.fontOptions[index];
                        }
                    }

                    IconButton {
                        visible: AppSettings.customFontFamily.length > 0
                        symbol: "restart_alt"
                        tooltip: "Вернуть стандартный шрифт"
                        onClicked: AppSettings.customFontFamily = ""
                    }
                }

                ConfigSlider {
                    text: "Скругление углов"
                    from: 0.0
                    to: 1.6
                    stepSize: 0.05
                    value: AppSettings.roundingScale
                    valueText: Math.round(AppSettings.roundingScale * 100) + "%"
                    onMoved: (value) => AppSettings.roundingScale = Number(value.toFixed(2))
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8

                    TextButton {
                        variant: Math.abs(AppSettings.roundingScale - 0.25) < 0.03 ? TextButton.Filled : TextButton.Outlined
                        text: "Острые (25%)"
                        onClicked: AppSettings.roundingScale = 0.25
                    }
                    TextButton {
                        variant: Math.abs(AppSettings.roundingScale - 1.0) < 0.03 ? TextButton.Filled : TextButton.Outlined
                        text: "Стандарт (100%)"
                        onClicked: AppSettings.roundingScale = 1.0
                    }
                    TextButton {
                        variant: Math.abs(AppSettings.roundingScale - 1.4) < 0.03 ? TextButton.Filled : TextButton.Outlined
                        text: "Мягкие (140%)"
                        onClicked: AppSettings.roundingScale = 1.4
                    }
                }

                ConfigSlider {
                    text: "Масштаб интерфейса"
                    from: 0.8
                    to: 1.3
                    stepSize: 0.05
                    value: AppSettings.zoom
                    valueText: Math.round(AppSettings.zoom * 100) + "%"
                    onMoved: (value) => AppSettings.zoom = Number(value.toFixed(2))
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    visible: Math.abs(AppSettings.zoom - 1.0) > 0.01

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "restart_alt"
                        text: "Сбросить масштаб (100%)"
                        onClicked: AppSettings.zoom = 1.0
                    }
                }
            }

            ContentSection {
                sectionId: "appearance_themes"
                title: "Мои темы"
                symbol: "save"

                RowLayout {
                    x: 8
                    width: parent.width - 16
                    spacing: 8

                    OutlinedTextField {
                        id: saveThemeNameField
                        Layout.fillWidth: true
                        placeholder: "Название темы (например, Неоновый вечер)"
                    }

                    TextButton {
                        variant: TextButton.Filled
                        symbol: "add"
                        text: "Сохранить в коллекцию"
                        onClicked: {
                            const res = Theme.saveUserTheme(saveThemeNameField.text);
                            if (res.ok) {
                                saveThemeNameField.text = "";
                                UiState.showToast("Тема «" + res.name + "» сохранена");
                            } else {
                                UiState.showToast(res.error || "Не удалось сохранить тему");
                            }
                        }
                    }
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "upload_file"
                        text: "Экспорт (.ymtheme)…"
                        onClicked: exportThemeDialog.open()
                    }
                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "download"
                        text: "Импорт (.ymtheme / .json)…"
                        onClicked: importThemeDialog.open()
                    }
                    TextButton {
                        variant: TextButton.Outlined
                        symbol: "restart_alt"
                        text: "Сбросить тему"
                        onClicked: {
                            Theme.resetThemeDefaults();
                            UiState.showToast("Оформление сброшено к стандартному");
                        }
                    }
                }

                NoteText {
                    text: "В файле .ymtheme сохраняются палитра, стиль Material 3, шрифт и скругление углов."
                }
            }

            ContentSection {
                sectionId: "appearance_ui"
                title: "Интерфейс"
                symbol: "image"

                ConfigSwitch {
                    text: "Загружать обложки треков и коллекций"
                    checked: AppSettings.coversEnabled
                    onToggledTo: (checked) => AppSettings.coversEnabled = checked
                }
                ConfigSwitch {
                    text: "Компактная боковая панель по умолчанию"
                    checked: AppSettings.sidebarCollapsed
                    onToggledTo: (checked) => AppSettings.sidebarCollapsed = checked
                }
                ConfigSwitch {
                    text: "Скрывать нижний плеер при прокрутке"
                    checked: AppSettings.autoHidePlayerBar
                    onToggledTo: (checked) => AppSettings.autoHidePlayerBar = checked
                }
                ConfigSwitch {
                    text: "Минимализм (без декоративных фигур и стикеров)"
                    checked: AppSettings.noShapes
                    onToggledTo: (checked) => AppSettings.noShapes = checked
                }
                ConfigSwitch {
                    text: "Сглаживание иконок"
                    checked: AppSettings.iconAntialiasing
                    onToggledTo: (checked) => AppSettings.iconAntialiasing = checked
                }
            }

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                visible: implicitHeight > 0
                slotName: "settings.section.appearance"
            }
        }

        // 1: Плеер и фон
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 1

            ContentSection {
                sectionId: "player_immersive"
                title: "Полноэкранный плеер"
                symbol: "open_in_full"

                ConfigSelection {
                    text: "Боковая панель по умолчанию"
                    currentIndex: Math.max(0, root.immersivePanels.indexOf(AppSettings.immersivePlayerPanel))
                    segments: [
                        Segment { text: "Обложка" },
                        Segment { text: "Текст" },
                        Segment { text: "Очередь" }
                    ]
                    onActivated: (index) => AppSettings.immersivePlayerPanel = root.immersivePanels[index]
                }
                ConfigSwitch {
                    text: "Круглая обложка"
                    enabled: !AppSettings.visualizersEnabled || !AppSettings.immersiveVisualizer
                    checked: AppSettings.roundArtwork || (AppSettings.visualizersEnabled && AppSettings.immersiveVisualizer && AppSettings.circularVisualizer)
                    onToggledTo: (checked) => AppSettings.roundArtwork = checked
                }
                ConfigSwitch {
                    text: "Анимированный фон в цветах обложки"
                    checked: AppSettings.livingBackdrop
                    onToggledTo: (checked) => AppSettings.livingBackdrop = checked
                }
                CollapseBlock {
                    shown: AppSettings.livingBackdrop

                    ConfigSlider {
                        text: "Размытие фона"
                        from: 0
                        to: 60
                        stepSize: 1
                        value: AppSettings.backdropBlur
                        onMoved: (value) => AppSettings.backdropBlur = Math.round(value)
                    }
                    ConfigSlider {
                        text: "Реакция фона на бас"
                        from: 0
                        to: 3
                        stepSize: 0.1
                        value: AppSettings.backdropReactivity
                        valueText: Math.round(AppSettings.backdropReactivity * 100) + "%"
                        onMoved: (value) => AppSettings.backdropReactivity = Number(value.toFixed(1))
                    }
                }
            }

            ContentSection {
                sectionId: "player_visualizer"
                title: "Визуализатор"
                symbol: "graphic_eq"
                statusText: AppSettings.visualizersEnabled ? "Включено" : "Выкл"
                statusActive: AppSettings.visualizersEnabled

                ConfigSwitch {
                    text: "Показывать визуализатор"
                    checked: AppSettings.visualizersEnabled
                    onToggledTo: (checked) => AppSettings.visualizersEnabled = checked
                }
                CollapseBlock {
                    shown: AppSettings.visualizersEnabled

                    ConfigSwitch {
                        text: "Индикатор ритма в нижнем плеере и списке"
                        checked: AppSettings.playerBarVisualizer
                        onToggledTo: (checked) => AppSettings.playerBarVisualizer = checked
                    }
                    ConfigSwitch {
                        text: "Визуализатор в полноэкранном плеере"
                        checked: AppSettings.immersiveVisualizer
                        onToggledTo: (checked) => AppSettings.immersiveVisualizer = checked
                    }
                    CollapseBlock {
                        shown: AppSettings.immersiveVisualizer

                        ConfigSelection {
                            text: "Стиль"
                            currentIndex: AppSettings.circularVisualizer ? 1 : 0
                            segments: [
                                Segment { text: "Полоса" },
                                Segment { text: "Кольцо" }
                            ]
                            onActivated: (index) => AppSettings.circularVisualizer = index === 1
                        }
                        CollapseBlock {
                            shown: !AppSettings.circularVisualizer

                            ConfigSelection {
                                text: "Симметрия полосы"
                                currentIndex: AppSettings.continuousVisualizer ? 1 : 0
                                segments: [
                                    Segment { text: "Зеркало" },
                                    Segment { text: "Сплошной" }
                                ]
                                onActivated: (index) => AppSettings.continuousVisualizer = index === 1
                            }
                        }
                        ConfigSelection {
                            text: "Форма"
                            currentIndex: AppSettings.visualizerShape === "wave" ? 1 : 0
                            segments: [
                                Segment { text: "Столбцы" },
                                Segment { text: "Волна" }
                            ]
                            onActivated: (index) => AppSettings.visualizerShape = index === 1 ? "wave" : "bars"
                        }
                    }
                    ConfigSlider {
                        text: "Чувствительность"
                        enabled: AppSettings.playerBarVisualizer || AppSettings.immersiveVisualizer
                        from: 0.6
                        to: 1.8
                        stepSize: 0.05
                        value: AppSettings.visualizerSensitivity
                        valueText: Math.round(AppSettings.visualizerSensitivity * 100) + "%"
                        onMoved: (value) => AppSettings.visualizerSensitivity = Number(value.toFixed(2))
                    }
                }
                NoteText {
                    text: "Чтобы снизить нагрузку на видеокарту, отключите визуализатор."
                }
            }

            ContentSection {
                sectionId: "player_wave"
                title: "Моя волна"
                symbol: "my_wave"

                ConfigSwitch {
                    text: "Кольцевой визуализатор"
                    enabled: AppSettings.visualizersEnabled
                    checked: AppSettings.waveVisualizer
                    onToggledTo: (checked) => AppSettings.waveVisualizer = checked
                }
                CollapseBlock {
                    shown: AppSettings.visualizersEnabled && AppSettings.waveVisualizer

                    ConfigSelection {
                        text: "Форма визуализатора"
                        currentIndex: AppSettings.waveVisualizerShape === "wave" ? 1 : 0
                        segments: [
                            Segment { text: "Столбцы" },
                            Segment { text: "Волна" }
                        ]
                        onActivated: (index) => AppSettings.waveVisualizerShape = index === 1 ? "wave" : "bars"
                    }
                    ConfigSlider {
                        text: "Чувствительность"
                        from: 0.6
                        to: 1.8
                        stepSize: 0.05
                        value: AppSettings.waveVisualizerSensitivity
                        valueText: Math.round(AppSettings.waveVisualizerSensitivity * 100) + "%"
                        onMoved: (value) => AppSettings.waveVisualizerSensitivity = Number(value.toFixed(2))
                    }
                }
                ConfigSwitch {
                    text: "Подсветка «Аврора»"
                    enabled: !AppSettings.performanceMode
                    checked: AppSettings.waveAurora
                    onToggledTo: (checked) => AppSettings.waveAurora = checked
                }
                ConfigSwitch {
                    text: "Обложка трека внутри сферы"
                    checked: AppSettings.waveOrbArtwork
                    onToggledTo: (checked) => AppSettings.waveOrbArtwork = checked
                }
                ConfigSwitch {
                    text: "Волнистый контур сферы"
                    enabled: !AppSettings.noShapes
                    checked: AppSettings.waveOrbSquiggle
                    onToggledTo: (checked) => AppSettings.waveOrbSquiggle = checked
                }
                ConfigSlider {
                    text: "Пульсация в такт басу"
                    enabled: AppSettings.motionEnabled && !AppSettings.performanceMode
                    from: 0
                    to: 3
                    stepSize: 0.1
                    value: AppSettings.waveReactivity
                    valueText: Math.round(AppSettings.waveReactivity * 100) + "%"
                    onMoved: (value) => AppSettings.waveReactivity = Number(value.toFixed(1))
                }
            }

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                visible: implicitHeight > 0
                slotName: "settings.section.player"
            }
        }

        // 2: Звук и Анти-ИИ
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 2

            ContentSection {
                sectionId: "audio_stream"
                title: "Воспроизведение"
                symbol: "play_circle"

                ConfigSelection {
                    text: "Качество звука"
                    currentIndex: Math.max(0, root.qualities.indexOf(Backend.audioQuality))
                    segments: [
                        Segment { text: "Обычное" },
                        Segment { text: "Высокое (HQ)" },
                        Segment { text: "Lossless (FLAC)" }
                    ]
                    onActivated: (index) => Backend.feature({action: "set_audio_quality", quality: root.qualities[index]})
                }
                ConfigSelection {
                    text: "Формат скачанных треков"
                    currentIndex: Math.max(0, root.downloadFormats.indexOf(Backend.downloadQuality))
                    segments: [
                        Segment { text: "MP3 (320 kbps)" },
                        Segment { text: "FLAC (Lossless)" },
                        Segment { text: "Как в плеере" }
                    ]
                    onActivated: (index) => Backend.feature({action: "set_download_quality", quality: root.downloadFormats[index]})
                }
                ConfigSwitch {
                    text: "Выравнивание громкости (EBU R128)"
                    checked: Backend.normalizeVolume
                    onToggledTo: (checked) => Backend.feature({action: "set_normalize_volume", enabled: checked})
                }
                ConfigSlider {
                    text: "Скорость воспроизведения"
                    from: 0.5
                    to: 2.0
                    stepSize: 0.05
                    value: Backend.tempo
                    valueText: Backend.tempo.toFixed(2) + "×"
                    onMoved: (value) => {
                        const rounded = Number(value.toFixed(2));
                        Backend.setTempo(rounded);
                        AppSettings.playbackSpeed = rounded;
                    }
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    bottomPadding: 4

                    Repeater {
                        model: root.speedPresets
                        delegate: TextButton {
                            required property real modelData
                            variant: Math.abs(Backend.tempo - modelData) < 0.02 ? TextButton.Filled : TextButton.Outlined
                            compactSize: 32
                            text: modelData.toFixed(2) + "×"
                            onClicked: {
                                Backend.setTempo(modelData);
                                AppSettings.playbackSpeed = modelData;
                            }
                        }
                    }
                }

                ConfigSelection {
                    text: "Шаг перемотки клавишами"
                    currentIndex: root.nearestSeekStepIndex()
                    segments: [
                        Segment { text: "5 сек" },
                        Segment { text: "10 сек" },
                        Segment { text: "15 сек" },
                        Segment { text: "30 сек" }
                    ]
                    onActivated: (index) => AppSettings.seekStepSecs = root.seekSteps[index]
                }

                ConfigSelection {
                    text: "Затухание таймера сна"
                    currentIndex: Math.max(0, root.fades.indexOf(AppSettings.sleepTimerFade))
                    segments: [
                        Segment { text: "Нет" },
                        Segment { text: "10 сек" },
                        Segment { text: "Весь таймер" }
                    ]
                    onActivated: (index) => AppSettings.sleepTimerFade = root.fades[index]
                }
            }

            ContentSection {
                sectionId: "audio_ai"
                title: "Музыка от ИИ"
                symbol: "smart_toy"
                statusText: (Backend.yandexAiReduction || Backend.sloplessEnabled) ? "Активно" : "Выкл"
                statusActive: Backend.yandexAiReduction || Backend.sloplessEnabled

                Component.onCompleted: {
                    if (Backend.loggedIn) Backend.feature({action: "load_account_settings"});
                }

                ConfigSwitch {
                    text: "Фильтр «Меньше ИИ» в Яндекс Музыке"
                    enabled: Backend.loggedIn
                    checked: Backend.yandexAiReduction
                    onToggledTo: (checked) => Backend.feature({action: "set_yandex_ai_reduction", enabled: checked})
                }
                ConfigSwitch {
                    text: "Фильтр slopless.art"
                    checked: Backend.sloplessEnabled
                    onToggledTo: (checked) => Backend.feature({action: "set_slopless_enabled", enabled: checked})
                }
                CollapseBlock {
                    shown: Backend.sloplessEnabled

                    ConfigSelection {
                        text: "Действие при ИИ-треке (slopless.art)"
                        currentIndex: Math.max(0, root.aiBehaviors.indexOf(Backend.aiMusicBehavior))
                        segments: [
                            Segment { text: "Пропуск (кроме ♥)" },
                            Segment { text: "Дизлайк (кроме ♥)" },
                            Segment { text: "Всегда пропуск" },
                            Segment { text: "Всегда дизлайк" },
                            Segment { text: "Только метка" }
                        ]
                        onActivated: (index) => Backend.feature({action: "set_ai_music_behavior", behavior: root.aiBehaviors[index]})
                    }
                    ConfigSwitch {
                        text: "Показывать метку AI рядом с треком"
                        checked: Backend.showAiLabels
                        onToggledTo: (checked) => Backend.feature({action: "set_show_ai_labels", enabled: checked})
                    }
                    ConfigSwitch {
                        text: "Проверять каждый трек отдельно"
                        checked: Backend.aiStrictTracks
                        onToggledTo: (checked) => Backend.feature({action: "set_ai_strict_tracks", enabled: checked})
                    }
                }
                NoteText {
                    text: "Фильтры Яндекс Музыки и slopless.art можно использовать вместе или по отдельности."
                }
            }

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                visible: implicitHeight > 0
                slotName: "settings.section.audio"
            }
        }

        // 3: Управление и анимации
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 3

            ContentSection {
                sectionId: "controls_motion"
                title: "Анимации"
                symbol: "animation"

                ConfigSelection {
                    text: "Профиль графики и анимаций"
                    currentIndex: root.currentPerformancePreset()
                    segments: [
                        Segment { text: "Выразительный" },
                        Segment { text: "Сбалансированный" },
                        Segment { text: "Максимум FPS" }
                    ]
                    onActivated: (index) => root.applyPerformancePreset(index)
                }

                ConfigSwitch {
                    text: "Анимации интерфейса"
                    checked: AppSettings.motionEnabled
                    onToggledTo: (checked) => AppSettings.motionEnabled = checked
                }
                ConfigSwitch {
                    text: "Быстрее открывать полноэкранный плеер"
                    enabled: AppSettings.motionEnabled && !AppSettings.performanceMode
                    checked: AppSettings.fastImmersiveTransition
                    onToggledTo: (checked) => AppSettings.fastImmersiveTransition = checked
                }
                ConfigSwitch {
                    text: "Эффекты частиц при лайках и запуске"
                    enabled: !AppSettings.performanceMode
                    checked: AppSettings.burstsEnabled
                    onToggledTo: (checked) => AppSettings.burstsEnabled = checked
                }
                ConfigSwitch {
                    text: "Снегопад"
                    enabled: AppSettings.motionEnabled && !AppSettings.performanceMode
                    checked: AppSettings.snowfallEnabled
                    onToggledTo: (checked) => AppSettings.snowfallEnabled = checked
                }
                ConfigSwitch {
                    text: "Меньше движения на фоне"
                    checked: AppSettings.reduceMotion || AppSettings.performanceMode
                    enabled: !AppSettings.performanceMode
                    onToggledTo: (checked) => AppSettings.reduceMotion = checked
                }
                ConfigSwitch {
                    text: "Режим производительности"
                    checked: AppSettings.performanceMode
                    onToggledTo: (checked) => AppSettings.performanceMode = checked
                }
                NoteText {
                    text: "Если уменьшить движение фона, кнопки по-прежнему будут плавно реагировать на нажатия. Режим производительности отключает все анимации."
                }
            }

            ContentSection {
                sectionId: "controls_input"
                title: "Прокрутка и громкость"
                symbol: "mouse"

                ConfigSlider {
                    text: "Скорость прокрутки колесом"
                    from: 0.5
                    to: 6.0
                    stepSize: 0.25
                    value: AppSettings.scrollSpeed
                    valueText: AppSettings.scrollSpeed.toFixed(2) + "×"
                    onMoved: (value) => AppSettings.scrollSpeed = Number(value.toFixed(2))
                }
                ConfigSelection {
                    text: "Шаг громкости колесом и клавишами"
                    currentIndex: root.nearestVolumeStepIndex()
                    segments: [
                        Segment { text: "2%" },
                        Segment { text: "5%" },
                        Segment { text: "10%" }
                    ]
                    onActivated: (index) => AppSettings.volumeStep = root.volumeSteps[index]
                }
                ConfigSelection {
                    text: "Когда показывать регулятор громкости"
                    currentIndex: AppSettings.volumeExpandOnHover ? 0 : 1
                    segments: [
                        Segment { text: "При наведении" },
                        Segment { text: "По клику" }
                    ]
                    onActivated: (index) => AppSettings.volumeExpandOnHover = (index === 0)
                }
            }

            ContentSection {
                sectionId: "controls_hotkeys"
                title: "Горячие клавиши"
                symbol: "keyboard"
                collapsible: true
                expanded: false
                statusText: "11 сочетаний"

                KeyRow { label: "Воспроизведение и пауза"; shortcut: "Пробел" }
                KeyRow { label: "Следующий / Предыдущий трек"; shortcut: "Ctrl + → / ←" }
                KeyRow { label: "Перемотка ±" + AppSettings.seekStepSecs + " секунд"; shortcut: "Ctrl + Alt + → / ←" }
                KeyRow { label: "Громкость"; shortcut: "Ctrl + ↑ / ↓" }
                KeyRow { label: "Без звука"; shortcut: "Ctrl + Alt + M" }
                KeyRow { label: "Перемешать / Повтор"; shortcut: "Ctrl + Alt + S / R" }
                KeyRow { label: "Поиск музыки / настроек"; shortcut: "Ctrl + K  /  Ctrl + F" }
                KeyRow { label: "Масштаб интерфейса"; shortcut: "Ctrl + + / - / 0" }
                KeyRow { label: "Перезагрузить моды"; shortcut: "Ctrl + Shift + R" }
                KeyRow { label: "Открыть / закрыть настройки"; shortcut: "Ctrl + ," }
                KeyRow { label: "Назад / Закрыть настройки"; shortcut: "Esc" }
            }

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                visible: implicitHeight > 0
                slotName: "settings.section.animations"
            }
        }

        // 4: Интеграции
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 4

            ContentSection {
                sectionId: "int_discord"
                title: "Discord"
                symbol: "extension"
                collapsible: true
                hasToggle: true
                toggleChecked: AppSettings.discordRpcEnabled
                expanded: AppSettings.discordRpcEnabled
                statusText: AppSettings.discordRpcEnabled
                    ? (Backend.discordConnected ? "Подключено" : "Включено")
                    : "Выкл"
                statusActive: AppSettings.discordRpcEnabled && Backend.discordConnected
                onToggleChanged: (checked) => {
                    AppSettings.discordRpcEnabled = checked;
                    expanded = checked;
                }

                StatusRow {
                    label: "Статус Discord RPC"
                    value: AppSettings.discordRpcEnabled
                        ? (Backend.discordStatus.length > 0 ? Backend.discordStatus : "Ожидание трека")
                        : "Отключено"
                    good: !AppSettings.discordRpcEnabled || Backend.discordConnected
                }
                ConfigSelection {
                    text: "Режим активности"
                    enabled: AppSettings.discordRpcEnabled
                    currentIndex: Math.max(0, root.discordActivityTypes.indexOf(AppSettings.discordRpcType))
                    segments: [
                        Segment { text: "Слушает" },
                        Segment { text: "Играет в" }
                    ]
                    onActivated: (index) => AppSettings.discordRpcType = root.discordActivityTypes[index]
                }
                ConfigSelection {
                    text: "В строке статуса"
                    enabled: AppSettings.discordRpcEnabled && AppSettings.discordRpcType === "listening"
                    currentIndex: Math.max(0, root.discordDisplayModes.indexOf(AppSettings.discordRpcDisplay))
                    segments: [
                        Segment { text: "Трек" },
                        Segment { text: "Исполнитель" },
                        Segment { text: "Приложение" }
                    ]
                    onActivated: (index) => AppSettings.discordRpcDisplay = root.discordDisplayModes[index]
                }
                ConfigSwitch {
                    text: "Показывать трек на паузе"
                    enabled: AppSettings.discordRpcEnabled
                    checked: AppSettings.discordRpcShowPaused
                    onToggledTo: (checked) => AppSettings.discordRpcShowPaused = checked
                }
                ConfigSwitch {
                    text: "Показывать обложку трека"
                    enabled: AppSettings.discordRpcEnabled
                    checked: AppSettings.discordRpcShowCover
                    onToggledTo: (checked) => AppSettings.discordRpcShowCover = checked
                }
                ConfigSwitch {
                    text: "Название альбома на обложке"
                    enabled: AppSettings.discordRpcEnabled && AppSettings.discordRpcShowCover
                    checked: AppSettings.discordRpcShowAlbum
                    onToggledTo: (checked) => AppSettings.discordRpcShowAlbum = checked
                }
                ConfigSwitch {
                    text: "Показывать прогресс трека"
                    enabled: AppSettings.discordRpcEnabled
                    checked: AppSettings.discordRpcShowTimestamps
                    onToggledTo: (checked) => AppSettings.discordRpcShowTimestamps = checked
                }
                ConfigSwitch {
                    text: "Кнопка «Открыть трек»"
                    enabled: AppSettings.discordRpcEnabled
                    checked: AppSettings.discordRpcShowButton
                    onToggledTo: (checked) => AppSettings.discordRpcShowButton = checked
                }
                NoteText {
                    text: "В списке друзей рядом с вашим именем появится название трека, имя исполнителя или «Яндекс Музыка»."
                }
            }

            ContentSection {
                sectionId: "int_lyrics"
                title: "Тексты песен"
                symbol: "lyrics"
                collapsible: true
                expanded: false
                statusText: root.lyricsModeLabels[Math.max(0, root.lyricsSourceModes.indexOf(AppSettings.lyricsSourceMode))]
                statusActive: true

                StatusRow {
                    label: "Текущий текст"
                    value: {
                        if (UiState.lyricsLoading) return "Загрузка…";
                        if (!UiState.lyricsLines || UiState.lyricsLines.length === 0) return "Не загружен";
                        const src = UiState.lyricsSource === "lrclib" ? "LRCLIB" : "Яндекс Музыка";
                        if (!UiState.lyricsSynced) return src + " (без синхронизации)";
                        return src + (UiState.lyricsWordSynced ? " (пословно)" : " (построчно)");
                    }
                    good: UiState.lyricsLines && UiState.lyricsLines.length > 0
                }
                ConfigSelection {
                    text: "Приоритет источников"
                    currentIndex: Math.max(0, root.lyricsSourceModes.indexOf(AppSettings.lyricsSourceMode))
                    segments: [
                        Segment { text: "Яндекс → LRCLIB" },
                        Segment { text: "LRCLIB → Яндекс" },
                        Segment { text: "Только LRCLIB" },
                        Segment { text: "Только Яндекс" }
                    ]
                    onActivated: (index) => AppSettings.lyricsSourceMode = root.lyricsSourceModes[index]
                }
                ConfigSwitch {
                    text: "Подсвечивать слова по времени из LRCLIB"
                    enabled: AppSettings.lyricsSourceMode === "yandex_first"
                    checked: AppSettings.lrclibPreferWordSync
                    onToggledTo: (checked) => AppSettings.lrclibPreferWordSync = checked
                }
                ConfigSwitch {
                    text: "Караоке по словам при наличии таймингов"
                    checked: AppSettings.lyricsWordKaraoke
                    onToggledTo: (checked) => AppSettings.lyricsWordKaraoke = checked
                }

                Item {
                    width: parent.width
                    height: lrclibUrlField.implicitHeight + (lrclibResetBtn.visible ? lrclibResetBtn.implicitHeight + 8 : 0) + 16
                    visible: AppSettings.lyricsSourceMode !== "yandex_only"

                    OutlinedTextField {
                        id: lrclibUrlField
                        x: 8
                        y: 6
                        width: parent.width - 16
                        placeholder: "Сервер LRCLIB (по умолчанию https://lrclib.net)"
                        text: AppSettings.lrclibBaseUrl
                        onAccepted: AppSettings.lrclibBaseUrl = text
                    }
                    TextButton {
                        id: lrclibResetBtn
                        x: 8
                        y: lrclibUrlField.y + lrclibUrlField.height + 8
                        visible: AppSettings.lrclibBaseUrl !== "https://lrclib.net"
                        variant: TextButton.Tonal
                        symbol: "restart_alt"
                        text: "Сбросить на https://lrclib.net"
                        onClicked: {
                            AppSettings.lrclibBaseUrl = "https://lrclib.net";
                            lrclibUrlField.text = AppSettings.lrclibBaseUrl;
                        }
                    }
                    Connections {
                        target: lrclibUrlField.inputItem
                        function onActiveFocusChanged() {
                            if (!lrclibUrlField.inputItem.activeFocus) {
                                AppSettings.lrclibBaseUrl = lrclibUrlField.text;
                            }
                        }
                    }
                }

                NoteText {
                    text: "В режиме «LRCLIB → Яндекс» плеер сначала ищет текст в LRCLIB. Если время указано для каждого слова, слова подсвечиваются по очереди. Иначе подсвечивается вся строка."
                }
            }

            ContentSection {
                id: lastfmSection
                sectionId: "int_lastfm"
                title: "Last.fm"
                symbol: "radio"
                collapsible: true
                expanded: Backend.lastfmConnected
                statusText: Backend.lastfmConnected
                    ? (Backend.lastfmUsername.length > 0 ? ("@" + Backend.lastfmUsername) : "Подключено")
                    : "Выкл"
                statusActive: Backend.lastfmConnected
                property bool showCustomKeys: false

                StatusRow {
                    label: Backend.lastfmConnected && Backend.lastfmUsername.length > 0
                        ? ("Аккаунт: " + Backend.lastfmUsername)
                        : "Статус Last.fm"
                    value: Backend.lastfmStatus
                    good: Backend.lastfmConnected && !Backend.lastfmIsError
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4
                    bottomPadding: 4

                    TextButton {
                        visible: !Backend.lastfmConnected && !Backend.lastfmAuthorizing
                        variant: TextButton.Filled
                        symbol: "login"
                        text: "Войти через браузер"
                        enabled: Backend.lastfmConfigured
                        onClicked: Backend.feature({action: "lastfm_auth_start"})
                    }
                    TextButton {
                        visible: Backend.lastfmAuthorizing
                        variant: TextButton.Outlined
                        symbol: "close"
                        text: "Отменить вход"
                        onClicked: Backend.feature({action: "lastfm_auth_cancel"})
                    }
                    TextButton {
                        visible: Backend.lastfmConnected
                        variant: TextButton.Outlined
                        symbol: "logout"
                        text: "Отключить Last.fm"
                        onClicked: Backend.feature({action: "lastfm_disconnect"})
                    }
                    TextButton {
                        variant: TextButton.Text
                        symbol: "key"
                        text: lastfmSection.showCustomKeys ? "Скрыть свои ключи" : "Свои API-ключи"
                        visible: Backend.lastfmHasBuiltinKeys
                        onClicked: lastfmSection.showCustomKeys = !lastfmSection.showCustomKeys
                    }
                }

                Column {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4
                    bottomPadding: 4
                    visible: !Backend.lastfmHasBuiltinKeys || lastfmSection.showCustomKeys || Backend.lastfmCustomApiKey.length > 0

                    OutlinedTextField {
                        id: lastfmApiKeyField
                        width: parent.width
                        placeholder: "Last.fm API Key"
                        text: Backend.lastfmCustomApiKey
                    }
                    OutlinedTextField {
                        id: lastfmApiSecretField
                        width: parent.width
                        placeholder: Backend.lastfmHasCustomSecret
                            ? "Last.fm Shared Secret (сохранён; введите новый для замены)"
                            : "Last.fm Shared Secret"
                        text: ""
                    }
                    Flow {
                        width: parent.width
                        spacing: 8

                        TextButton {
                            variant: TextButton.Tonal
                            symbol: "check"
                            text: "Сохранить ключи"
                            enabled: lastfmApiKeyField.text.trim().length > 0
                                && (lastfmApiSecretField.text.trim().length > 0 || Backend.lastfmHasCustomSecret)
                            onClicked: {
                                Backend.feature({
                                    action: "set_lastfm_config",
                                    customApiKey: lastfmApiKeyField.text.trim(),
                                    customApiSecret: lastfmApiSecretField.text.trim()
                                });
                                lastfmApiSecretField.text = "";
                                UiState.showToast("Ключи Last.fm сохранены");
                            }
                        }
                        TextButton {
                            visible: Backend.lastfmCustomApiKey.length > 0 || Backend.lastfmHasCustomSecret
                            variant: TextButton.Outlined
                            symbol: "restart_alt"
                            text: "Сбросить ключи"
                            onClicked: {
                                lastfmApiKeyField.text = "";
                                lastfmApiSecretField.text = "";
                                Backend.feature({action: "lastfm_clear_custom_keys"});
                            }
                        }
                    }
                }

                ConfigSwitch {
                    text: "Включить скробблинг Last.fm"
                    enabled: Backend.lastfmConnected
                    checked: Backend.lastfmEnabled
                    onToggledTo: (checked) => Backend.feature({action: "set_lastfm_config", enabled: checked})
                }
                ConfigSwitch {
                    text: "Отправлять статус «Сейчас играет»"
                    enabled: Backend.lastfmConnected && Backend.lastfmEnabled
                    checked: Backend.lastfmNowPlaying
                    onToggledTo: (checked) => Backend.feature({action: "set_lastfm_config", nowPlaying: checked})
                }
                ConfigSwitch {
                    text: "Отмечать любимые треки в Last.fm"
                    enabled: Backend.lastfmConnected && Backend.lastfmEnabled
                    checked: Backend.lastfmLoveOnLike
                    onToggledTo: (checked) => Backend.feature({action: "set_lastfm_config", loveOnLike: checked})
                }
                ConfigSwitch {
                    text: "Не отправлять в Last.fm треки, созданные ИИ (Slopless)"
                    enabled: Backend.lastfmConnected && Backend.lastfmEnabled
                    checked: Backend.lastfmSkipAi
                    onToggledTo: (checked) => Backend.feature({action: "set_lastfm_config", skipAi: checked})
                }
                NoteText {
                    text: Backend.lastfmHasBuiltinKeys
                        ? "Плеер отправляет трек в Last.fm, когда вы прослушали половину, но не раньше чем через 30 секунд и не позже чем через 4 минуты. Без интернета плеер сохраняет записи до подключения."
                        : "В этой сборке нет ключей Last.fm. Получите их на last.fm/api/account/create или установите готовую сборку из GitHub Actions."
                }
            }

            ContentSection {
                id: ynisonSection
                sectionId: "int_ynison"
                title: "Устройства"
                symbol: "devices"
                collapsible: true
                hasToggle: true
                toggleChecked: Backend.ynisonEnabled
                expanded: Backend.ynisonEnabled
                statusText: Backend.ynisonConnected
                    ? "Подключено"
                    : (Backend.ynisonEnabled ? "Включено" : "Выкл")
                statusActive: Backend.ynisonConnected
                onToggleChanged: (checked) => {
                    Backend.setYnisonConfig(checked, ynisonDeviceNameField.text.trim().length > 0 ? ynisonDeviceNameField.text.trim() : Backend.ynisonDeviceName);
                    expanded = checked;
                }

                StatusRow {
                    label: Backend.ynisonConnected
                        ? ("Устройство: " + Backend.ynisonDeviceName)
                        : "Статус Ynison"
                    value: Backend.ynisonStatus
                    good: !Backend.ynisonEnabled || (Backend.ynisonConnected && !Backend.ynisonIsError)
                }

                Column {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4
                    bottomPadding: 4

                    OutlinedTextField {
                        id: ynisonDeviceNameField
                        width: parent.width
                        placeholder: "Имя устройства в Ynison"
                        text: Backend.ynisonDeviceName
                    }

                    Flow {
                        width: parent.width
                        spacing: 8

                        TextButton {
                            variant: TextButton.Tonal
                            symbol: "check"
                            text: "Сохранить имя"
                            enabled: ynisonDeviceNameField.text.trim().length > 0
                                && ynisonDeviceNameField.text.trim() !== Backend.ynisonDeviceName
                            onClicked: {
                                Backend.setYnisonConfig(Backend.ynisonEnabled, ynisonDeviceNameField.text.trim());
                                UiState.showToast("Имя устройства сохранено");
                            }
                        }

                        TextButton {
                            variant: TextButton.Outlined
                            symbol: "refresh"
                            text: "Переподключить"
                            enabled: Backend.ynisonEnabled
                            onClicked: Backend.ynisonReconnect()
                        }
                    }
                }

                NoteText {
                    text: "Через Ynison можно управлять музыкой с компьютера, телефона и из веб-плеера. Яндекс Станции не поддерживаются."
                }
            }

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                visible: implicitHeight > 0
                slotName: "settings.section.integrations"
            }
        }

        // 5: Моды и расширения
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 5

            ContentSection {
                sectionId: "mods_system"
                title: "Настройки модов"
                symbol: "widgets"
                statusText: ModManager.safeMode
                    ? "Безопасный режим"
                    : (ModManager.activeModCount > 0 ? ("Активно: " + ModManager.activeModCount) : (AppSettings.modsEnabled ? "Включено" : "Выкл"))
                statusActive: !ModManager.safeMode && AppSettings.modsEnabled && ModManager.activeModCount > 0

                Rectangle {
                    visible: ModManager.safeMode
                    x: 8
                    width: parent.width - 16
                    implicitHeight: safeText.implicitHeight + 20
                    radius: Appearance.rounding.small
                    color: Appearance.colors.errorContainer

                    StyledText {
                        id: safeText
                        anchors.fill: parent
                        anchors.margins: 10
                        wrapMode: Text.WordWrap
                        color: Appearance.colors.onErrorContainer
                        font.pixelSize: Appearance.fontSize.smaller
                        text: "В безопасном режиме все моды и замены интерфейса временно отключены."
                    }
                }

                Rectangle {
                    visible: ModManager.overridesNeedRestart
                    x: 8
                    width: parent.width - 16
                    implicitHeight: restartText.implicitHeight + 20
                    radius: Appearance.rounding.small
                    color: Appearance.colors.tertiaryContainer

                    StyledText {
                        id: restartText
                        anchors.fill: parent
                        anchors.margins: 10
                        wrapMode: Text.WordWrap
                        color: Appearance.colors.onTertiaryContainer
                        font.pixelSize: Appearance.fontSize.smaller
                        text: "Перезапустите приложение, чтобы применить изменения модов, которые заменяют экраны (ui:override)."
                    }
                }

                ConfigSwitch {
                    text: "Включить моды"
                    enabled: !ModManager.safeMode
                    checked: AppSettings.modsEnabled
                    onToggledTo: (checked) => AppSettings.modsEnabled = checked
                }

                ConfigSwitch {
                    text: "Режим разработчика (автоперезагрузка при изменении файлов)"
                    enabled: ModManager.modsEnabled
                    checked: AppSettings.modDevMode
                    onToggledTo: (checked) => AppSettings.modDevMode = checked
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "folder_open"
                        text: "Папка модов"
                        onClicked: {
                            if (!ModManager.openModsFolder()) {
                                UiState.showToast("Не удалось открыть папку модов");
                            }
                        }
                    }
                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "archive"
                        text: "Установить .ymmod…"
                        onClicked: installModArchiveDialog.open()
                    }
                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "add"
                        text: "Установить папку мода…"
                        onClicked: installModFolderDialog.open()
                    }
                    TextButton {
                        variant: TextButton.Outlined
                        symbol: "refresh"
                        text: "Перезагрузить моды"
                        enabled: ModManager.modsEnabled
                        onClicked: {
                            ModManager.reloadMods();
                            UiState.showToast("Моды перезагружены");
                        }
                    }
                }

                NoteText {
                    text: "Активных модов: " + ModManager.activeModCount
                        + (ModManager.activeOverrideCount > 0 ? (" • UI-оверрайдов: " + ModManager.activeOverrideCount) : "")
                        + ". Безопасный запуск без модов: ymusic-qml --safe-mode или удержание Shift при старте."
                }
                NoteText {
                    text: "Моды выполняются на движке QML внутри интерфейса клиента. Устанавливайте моды только из надёжных источников."
                }
            }

            ContentSection {
                sectionId: "mods_installed"
                title: "Установленные моды"
                symbol: "layers"

                NoteText {
                    visible: ModManager.mods.length === 0
                    text: "Установленных модов пока нет. Скопируйте папку мода с manifest.json в каталог модов (или нажмите «Установить папку мода…»)."
                }

                Repeater {
                    model: ModManager.mods

                    delegate: Rectangle {
                        id: modCard
                        required property int index
                        required property var modelData
                        x: 8
                        width: parent ? parent.width - 16 : 0
                        implicitHeight: modCardCol.implicitHeight + 24
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.surfaceContainerHigh
                        border.width: 1
                        border.color: !modelData.valid
                            ? Appearance.colors.error
                            : (modelData.enabled ? Appearance.colors.primary : Appearance.colors.outlineVariant)

                        Column {
                            id: modCardCol
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 8

                            RowLayout {
                                width: parent.width
                                spacing: 8

                                Column {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Row {
                                        spacing: 8
                                        StyledText {
                                            text: modCard.modelData.name || modCard.modelData.id
                                            font.weight: Font.DemiBold
                                        }
                                        StyledText {
                                            text: "v" + (modCard.modelData.version || "1.0.0")
                                            font.pixelSize: Appearance.fontSize.smaller
                                            color: Appearance.colors.onSurfaceVariant
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        StyledText {
                                            visible: (modCard.modelData.author || "").length > 0
                                            text: "• " + (modCard.modelData.author || "")
                                            font.pixelSize: Appearance.fontSize.smaller
                                            color: Appearance.colors.onSurfaceVariant
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    StyledText {
                                        width: parent.width
                                        visible: (modCard.modelData.description || "").length > 0
                                        text: modCard.modelData.description || ""
                                        wrapMode: Text.WordWrap
                                        font.pixelSize: Appearance.fontSize.smaller
                                        color: Appearance.colors.onSurfaceVariant
                                    }
                                }

                                IconButton {
                                    visible: ModManager.mods.length > 1
                                    enabled: modCard.index > 0
                                    symbol: "arrow_upward"
                                    size: 30
                                    iconSize: 17
                                    tooltip: "Выше приоритет загрузки"
                                    onClicked: ModManager.moveMod(modCard.modelData.id, -1)
                                }

                                IconButton {
                                    visible: ModManager.mods.length > 1
                                    enabled: modCard.index < ModManager.mods.length - 1
                                    symbol: "arrow_downward"
                                    size: 30
                                    iconSize: 17
                                    tooltip: "Ниже приоритет загрузки"
                                    onClicked: ModManager.moveMod(modCard.modelData.id, 1)
                                }

                                IconButton {
                                    visible: Boolean(modCard.modelData.enabled && modCard.modelData.hasSettings)
                                    symbol: "settings"
                                    tooltip: "Настройки мода"
                                    onClicked: {
                                        modSettingsDialog.modTitle = modCard.modelData.name || modCard.modelData.id;
                                        modSettingsDialog.modId = modCard.modelData.id;
                                        modSettingsDialog.settingsUrl = modCard.modelData.settingsUrl;
                                        modSettingsDialog.open();
                                    }
                                }

                                IconButton {
                                    symbol: "delete"
                                    tooltip: "Удалить мод"
                                    onClicked: {
                                        const name = modCard.modelData.name || modCard.modelData.id;
                                        if (ModManager.uninstallMod(modCard.modelData.id)) {
                                            UiState.showToast("Мод «" + name + "» удалён");
                                        } else {
                                            UiState.showToast("Не удалось удалить мод");
                                        }
                                    }
                                }

                                StyledSwitch {
                                    enabled: Boolean(modCard.modelData.valid) && ModManager.modsEnabled
                                    checked: Boolean(modCard.modelData.enabled)
                                    onToggled: ModManager.setModEnabled(modCard.modelData.id, checked)
                                }
                            }

                            StyledText {
                                width: parent.width
                                visible: !modCard.modelData.valid
                                text: "Ошибка манифеста: " + (modCard.modelData.error || "")
                                wrapMode: Text.WordWrap
                                font.pixelSize: Appearance.fontSize.smaller
                                color: Appearance.colors.error
                            }

                            StyledText {
                                width: parent.width
                                visible: (modCard.modelData.warnings || []).length > 0
                                text: "Предупреждение: " + (modCard.modelData.warnings || []).join(" • ")
                                wrapMode: Text.WordWrap
                                font.pixelSize: Appearance.fontSize.smaller
                                color: Appearance.colors.tertiary
                            }

                            StyledText {
                                width: parent.width
                                visible: (modCard.modelData.overrideTargets || []).length > 0
                                text: "Подмена UI (полный доступ): " + (modCard.modelData.overrideTargets || []).join(", ")
                                wrapMode: Text.WordWrap
                                font.pixelSize: Appearance.fontSize.smaller
                                color: Appearance.colors.tertiary
                            }

                            StyledText {
                                width: parent.width
                                visible: (modCard.modelData.conflicts || []).length > 0
                                text: "Конфликты оверрайдов: " + (modCard.modelData.conflicts || []).join(", ")
                                wrapMode: Text.WordWrap
                                font.pixelSize: Appearance.fontSize.smaller
                                color: Appearance.colors.error
                            }

                            Flow {
                                width: parent.width
                                spacing: 6
                                visible: (modCard.modelData.permissions || []).length > 0

                                Repeater {
                                    model: modCard.modelData.permissions || []
                                    delegate: Rectangle {
                                        required property string modelData
                                        readonly property bool elevated: modelData === "ui:override" || modelData.startsWith("network:")
                                        width: permLabel.implicitWidth + 14
                                        height: 22
                                        radius: Appearance.rounding.verySmall
                                        color: elevated ? Appearance.colors.tertiaryContainer : Appearance.colors.surfaceContainerHigh

                                        StyledText {
                                            id: permLabel
                                            anchors.centerIn: parent
                                            text: parent.modelData
                                            font.pixelSize: Appearance.fontSize.smallest
                                            color: parent.elevated ? Appearance.colors.onTertiaryContainer : Appearance.colors.onSurfaceVariant
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ContentSection {
                sectionId: "mods_console"
                title: "Консоль модов"
                symbol: "terminal"
                collapsible: true
                expanded: false
                statusText: ModManager.logs.length > 0 ? (ModManager.logs.length + " зап.") : "Пусто"

                NoteText {
                    visible: ModManager.logs.length === 0
                    text: "Сообщений и ошибок от модов пока нет."
                }

                Rectangle {
                    visible: ModManager.logs.length > 0
                    x: 8
                    width: parent.width - 16
                    implicitHeight: Math.min(220, logsCol.implicitHeight + 20)
                    radius: Appearance.rounding.small
                    color: Appearance.colors.surfaceContainerLowest
                    border.width: 1
                    border.color: Appearance.colors.outlineVariant
                    clip: true

                    Flickable {
                        anchors.fill: parent
                        anchors.margins: 10
                        contentHeight: logsCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        Column {
                            id: logsCol
                            width: parent.width
                            spacing: 4

                            Repeater {
                                model: ModManager.logs
                                delegate: StyledText {
                                    required property var modelData
                                    width: parent ? parent.width : 0
                                    wrapMode: Text.WrapAnywhere
                                    font.family: Appearance.monoFontFamily
                                    font.pixelSize: Appearance.fontSize.smaller
                                    color: modelData.level === "error"
                                        ? Appearance.colors.error
                                        : (modelData.level === "warn" ? Appearance.colors.tertiary : Appearance.colors.onSurfaceVariant)
                                    text: "[" + modelData.time + "] [" + modelData.modId + "] " + modelData.message
                                }
                            }
                        }
                    }
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    visible: ModManager.logs.length > 0

                    TextButton {
                        variant: TextButton.Outlined
                        symbol: "delete"
                        text: "Очистить консоль"
                        onClicked: ModManager.clearLogs()
                    }
                }
            }
        }

        // 6: Система, окно и аккаунт
        Page {
            visible: root.activeModTabId.length === 0 && root.page === 6

            ContentSection {
                sectionId: "sys_window"
                title: "Запуск и окно"
                symbol: "web_asset"

                ConfigSelection {
                    text: "Стартовый экран"
                    currentIndex: Math.max(0, root.startupPages.indexOf(AppSettings.startupPage))
                    segments: [
                        Segment { text: "Главная" },
                        Segment { text: "Моя волна" },
                        Segment { text: "Мне нравится" },
                        Segment { text: "Плейлисты" }
                    ]
                    onActivated: (index) => AppSettings.startupPage = root.startupPages[index]
                }

                ConfigSwitch {
                    text: "Показывать текущий трек в заголовке окна"
                    checked: AppSettings.showTrackInTitle
                    onToggledTo: (checked) => AppSettings.showTrackInTitle = checked
                }

                ConfigSelection {
                    visible: Qt.platform.os !== "osx"
                    text: "Рамка окна"
                    currentIndex: AppSettings.nativeTitleBar ? 0 : 1
                    segments: [
                        Segment { text: "Системная панель" },
                        Segment { text: "Встроенные кнопки" }
                    ]
                    onActivated: (index) => AppSettings.nativeTitleBar = index === 0
                }
                ConfigSwitch {
                    visible: Qt.platform.os !== "osx" && Qt.platform.os !== "windows" && !AppSettings.nativeTitleBar
                    text: "Кнопки свернуть / развернуть / закрыть"
                    checked: AppSettings.showWindowControls
                    onToggledTo: (checked) => AppSettings.showWindowControls = checked
                }
                ConfigSwitch {
                    visible: Qt.platform.os !== "osx"
                    text: "Кнопки управления справа"
                    enabled: !AppSettings.nativeTitleBar && (Qt.platform.os === "windows" || AppSettings.showWindowControls)
                    checked: AppSettings.windowControlsOnRight
                    onToggledTo: (checked) => AppSettings.windowControlsOnRight = checked
                }
                ConfigSwitch {
                    visible: WindowController.trayAvailable
                    text: "Сворачивать в трей при закрытии окна"
                    checked: AppSettings.minimizeToTray
                    onToggledTo: (checked) => AppSettings.minimizeToTray = checked
                }
            }

            ContentSection {
                sectionId: "sys_graphics"
                title: "Графика"
                symbol: "memory"
                collapsible: true
                expanded: false
                statusText: AppSettings.graphicsBackend === "auto" ? "АВТО" : AppSettings.graphicsBackend.toUpperCase()

                ConfigSelection {
                    text: "Рендерер (после перезапуска)"
                    currentIndex: Math.max(0, root.backends.indexOf(AppSettings.graphicsBackend))
                    segments: [
                        Segment { text: "Авто" },
                        Segment { text: "Vulkan" },
                        Segment { text: "OpenGL" }
                    ]
                    onActivated: (index) => AppSettings.graphicsBackend = root.backends[index]
                }
            }

            ContentSection {
                sectionId: "sys_account"
                title: "Аккаунт"
                symbol: "account_circle"
                statusText: Backend.loggedIn ? "Подключён" : "Гость"
                statusActive: Backend.loggedIn

                StatusRow {
                    label: Backend.loggedIn ? (Backend.userName || "Пользователь") : "Не выполнен вход"
                    value: Backend.loggedIn ? "Подключён" : "Нет авторизации"
                    good: Backend.loggedIn
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4
                    visible: Backend.loggedIn

                    TextButton {
                        symbol: "logout"
                        text: "Выйти из аккаунта"
                        colBackground: Appearance.colors.error
                        colBackgroundHover: Appearance.colors.errorHover
                        labelColor: Appearance.colors.onError
                        onClicked: logoutDialog.open()
                    }
                }

                StyledDialog {
                    id: logoutDialog
                    headline: "Выйти из аккаунта?"
                    symbol: "logout"
                    iconShape: "ghostish"
                    body: "При выходе с этого устройства удалится токен входа. Скачанные треки останутся на диске."
                    buttons: [
                        TextButton {
                            text: "Отмена"
                            variant: TextButton.Text
                            onClicked: logoutDialog.close()
                        },
                        TextButton {
                            text: "Выйти"
                            colBackground: Appearance.colors.error
                            colBackgroundHover: Appearance.colors.errorHover
                            labelColor: Appearance.colors.onError
                            onClicked: {
                                Backend.logout();
                                logoutDialog.accept();
                            }
                        }
                    ]
                }
            }

            ContentSection {
                sectionId: "sys_cache"
                title: "Файлы и кэш"
                symbol: "folder_open"
                statusText: root.cacheSizeLabel

                StatusRow {
                    label: "Кэш обложек и изображений"
                    value: root.cacheSizeLabel
                    good: true
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "folder_open"
                        text: "Папка загрузок"
                        onClicked: {
                            if (!AppSettings.openOfflineFolder()) {
                                UiState.showToast("Не удалось открыть папку загрузок.");
                            }
                        }
                    }
                    TextButton {
                        variant: TextButton.Outlined
                        symbol: "cleaning_services"
                        text: "Очистить кэш"
                        onClicked: {
                            if (AppSettings.clearCoverCache()) {
                                root.cacheSizeLabel = AppSettings.cacheSizeText();
                                UiState.showToast("Кэш обложек очищен");
                            } else {
                                UiState.showToast("Не все файлы кэша удалось удалить");
                            }
                        }
                    }
                }
            }

            ContentSection {
                sectionId: "sys_updates"
                title: "Обновления"
                symbol: "system_update"
                statusText: "v" + Updater.currentVersion

                StatusRow {
                    label: "Версия v" + Updater.currentVersion
                    value: Updater.supported ? Updater.statusText : "Автообновление активно только на Windows"
                    good: !Updater.supported || !Updater.hasError
                }

                ConfigSwitch {
                    visible: Updater.supported
                    text: "Автоматически проверять и скачивать обновления"
                    checked: AppSettings.autoUpdateEnabled
                    onToggledTo: (checked) => AppSettings.autoUpdateEnabled = checked
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4

                    TextButton {
                        visible: Updater.supported && Updater.readyToInstall
                        variant: TextButton.Filled
                        symbol: "restart_alt"
                        text: "Перезапустить и обновить" + (Updater.latestVersion.length > 0 ? (" (v" + Updater.latestVersion + ")") : "")
                        onClicked: Updater.installAndRestart()
                    }
                    TextButton {
                        visible: Updater.supported && Updater.portableUpdateAvailable
                        variant: TextButton.Filled
                        symbol: "open_in_new"
                        text: "Открыть релиз v" + Updater.latestVersion
                        onClicked: Updater.openReleasePage()
                    }
                    TextButton {
                        visible: Updater.supported && !Updater.readyToInstall
                        variant: TextButton.Tonal
                        symbol: "refresh"
                        text: Updater.busy ? "Обновление…" : "Проверить обновления"
                        enabled: !Updater.busy
                        onClicked: Updater.checkForUpdates(true)
                    }
                    TextButton {
                        variant: TextButton.Text
                        symbol: "open_in_new"
                        text: "Релизы на GitHub"
                        onClicked: Updater.openReleasePage()
                    }
                }
            }

            ContentSection {
                sectionId: "sys_debug"
                title: "Отладка"
                symbol: "bug_report"
                collapsible: true
                expanded: false

                ConfigSwitch {
                    text: "Отладочный циферблат (секунды в таймере сна)"
                    checked: AppSettings.debuggingEnabled
                    onToggledTo: (checked) => AppSettings.debuggingEnabled = checked
                }

                Flow {
                    x: 8
                    width: parent.width - 16
                    spacing: 8
                    topPadding: 4

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "description"
                        text: "Папка логов"
                        onClicked: {
                            if (!AppSettings.openLogsFolder()) {
                                UiState.showToast("Не удалось открыть папку логов.");
                            }
                        }
                    }
                    TextButton {
                        variant: TextButton.Outlined
                        symbol: "restart_alt"
                        text: "Сбросить настройки интерфейса"
                        onClicked: resetUiDialog.open()
                    }
                }

                StyledDialog {
                    id: resetUiDialog
                    headline: "Сбросить настройки интерфейса?"
                    symbol: "restart_alt"
                    iconShape: "clover4"
                    body: "Оформление, визуализаторы, анимации и настройки окна вернутся к исходным значениям. Вы останетесь в аккаунте. Скачанные треки сохранятся."
                    buttons: [
                        TextButton {
                            text: "Отмена"
                            variant: TextButton.Text
                            onClicked: resetUiDialog.close()
                        },
                        TextButton {
                            text: "Сбросить"
                            variant: TextButton.Filled
                            onClicked: {
                                AppSettings.resetUiSettings();
                                resetUiDialog.accept();
                                UiState.showToast("Настройки интерфейса сброшены");
                            }
                        }
                    ]
                }
            }

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                visible: implicitHeight > 0
                slotName: "settings.section.system"
            }
        }

        // Динамическая глава настроек, добавленная модом (slot: "settings.tab")
        Page {
            visible: root.activeModTabId.length > 0

            ModSlotHost {
                layoutMode: "column"
                width: parent.width
                slotName: "settings.tab"
                filterEntryId: root.activeModTabId
            }
        }
    }

    ColorDialog {
        id: accentColorDialog
        title: "Выбор акцентного цвета"
        onAccepted: AppSettings.customAccentColor = String(selectedColor)
    }

    FileDialog {
        id: exportThemeDialog
        title: "Экспортировать тему (.ymtheme)"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "ymtheme"
        nameFilters: ["Тема Yandex Music (*.ymtheme)", "JSON (*.json)"]
        onAccepted: {
            const res = Theme.exportThemeFile(selectedFile);
            UiState.showToast(res.ok ? "Тема экспортирована" : (res.error || "Ошибка экспорта"));
        }
    }

    FileDialog {
        id: importThemeDialog
        title: "Импортировать тему (.ymtheme / .json)"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Темы (*.ymtheme *.json)"]
        onAccepted: {
            const res = Theme.importThemeFile(selectedFile, true);
            UiState.showToast(res.ok ? ("Тема «" + res.name + "» применена") : (res.error || "Ошибка импорта"));
        }
    }

    FileDialog {
        id: installModArchiveDialog
        title: "Выберите архив мода (.ymmod / .zip)"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Архивы модов (*.ymmod *.zip)"]
        onAccepted: {
            const res = ModManager.installModFromArchive(selectedFile);
            UiState.showToast(res.ok ? ("Мод «" + res.name + "» установлен. Включите его в списке.") : (res.error || "Ошибка установки архива"));
            if (res.ok && res.hasOverrides) {
                overrideInstallWarningDialog.modName = res.name || res.id || "";
                overrideInstallWarningDialog.overrideTargets = res.overrideTargets || [];
                overrideInstallWarningDialog.open();
            }
        }
    }

    FolderDialog {
        id: installModFolderDialog
        title: "Выберите папку мода с файлом manifest.json"
        onAccepted: {
            const res = ModManager.installModFromFolder(selectedFolder);
            UiState.showToast(res.ok ? ("Мод «" + res.name + "» установлен. Включите его в списке.") : (res.error || "Ошибка установки мода"));
            if (res.ok && res.hasOverrides) {
                overrideInstallWarningDialog.modName = res.name || res.id || "";
                overrideInstallWarningDialog.overrideTargets = res.overrideTargets || [];
                overrideInstallWarningDialog.open();
            }
        }
    }

    StyledDialog {
        id: overrideInstallWarningDialog
        property string modName: ""
        property var overrideTargets: []
        headline: "Мод получает полный доступ"
        symbol: "warning"
        iconShape: "cookie9"
        preferredWidth: 460

        StyledText {
            width: parent ? parent.width : 400
            wrapMode: Text.WordWrap
            color: Appearance.colors.onSurfaceVariant
            text: "Мод «" + overrideInstallWarningDialog.modName
                + "» использует механизм overrides и подменяет файлы интерфейса приложения целиком ("
                + (overrideInstallWarningDialog.overrideTargets || []).join(", ")
                + "). Такой мод получает полный доступ к приложению вне песочницы. Включайте его только если доверяете автору."
        }

        buttons: [
            TextButton {
                text: "Понятно"
                variant: TextButton.Filled
                onClicked: overrideInstallWarningDialog.close()
            }
        ]
    }

    StyledDialog {
        id: modSettingsDialog
        property string modTitle: ""
        property string modId: ""
        property url settingsUrl: ""
        headline: modTitle.length > 0 ? ("Настройки: " + modTitle) : "Настройки мода"
        symbol: "settings"
        iconShape: "cookie9"
        preferredWidth: 480

        ModSlotItem {
            id: modSettingsHost
            width: parent ? parent.width : 420
            height: implicitHeight
            modId: modSettingsDialog.modId
            slotName: "settings"
            sourceUrl: modSettingsDialog.settingsUrl
            reloadRevision: ModManager.reloadRevision
            fillContent: false
            fitWidth: true
            active: modSettingsDialog.opened && String(modSettingsDialog.settingsUrl).length > 0
        }

        buttons: [
            TextButton {
                text: "Готово"
                variant: TextButton.Filled
                onClicked: modSettingsDialog.close()
            }
        ]
    }
}
