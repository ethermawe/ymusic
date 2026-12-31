pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ymusic.ui

StyledDialog {
    id: root

    property string version: Updater.currentVersion

    // Короткий список изменений по существу для каждой версии (4–6 пунктов).
    readonly property var notesByVersion: ({
        "0.4.0": [
            "Через меню «Устройства» можно продолжить на компьютере трек, который играет на другом устройстве",
            "На странице артиста треки подгружаются по мере прокрутки",
            "Обновили главную страницу, поиск и «Мою волну»",
            "В настройках появился поиск по названию и ключевым словам",
            "Исправили подсчёт времени прослушивания в истории Яндекс Музыки",
            "Прокрутка на тачпаде стала плавнее"
        ],
        "0.3.1": [
            "Переработали систему модов: стала безопаснее, а .ymmod можно просто закинуть в папку модов",
            "История поиска теперь сохраняется после перезапуска, можно удалять отдельные запросы",
            "Громкость в плеере раскрывается при наведении (старый режим по клику остался в настройках)",
            "Улучшение визуальной и аудио составляющей",
            "Исправили сброс статуса в Discord и баги в «Моей волне»"
        ],
        "0.3.0": [
            "Переключение качества звука (HQ / Lossless FLAC) на лету без потери позиции",
            "Выбор формата экспорта треков на ПК (MP3 / FLAC)",
            "Theme Studio, светлая тема «Моей волны» и вход по QR-коду",
            "Волны по альбомам и плейлистам, скрытые треки и Last.fm",
            "Система модов v2 (.ymmod, 28 слотов) и оптимизация CPU/RAM"
        ]
    })

    readonly property var items: {
        const list = notesByVersion[root.version];
        return Array.isArray(list) ? list : [];
    }

    preferredWidth: 420
    headline: "Обновление v" + root.version
    symbol: "new_releases"
    iconShape: "cookie9"

    onClosed: {
        if (root.version.length > 0 && AppSettings.lastSeenVersion !== root.version) {
            AppSettings.lastSeenVersion = root.version;
        }
    }

    Column {
        width: parent.width
        spacing: 8

        Repeater {
            model: root.items

            delegate: RowLayout {
                required property string modelData
                width: parent ? parent.width : 0
                spacing: 10

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 7
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    radius: 3
                    color: Appearance.colors.primary
                }

                StyledText {
                    Layout.fillWidth: true
                    text: modelData
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.fontSize.small
                    color: Appearance.colors.onSurface
                }
            }
        }
    }

    buttons: [
        TextButton {
            text: "Понятно"
            variant: TextButton.Filled
            onClicked: root.accept()
        },
        TextButton {
            text: "Подробнее"
            variant: TextButton.Text
            onClicked: {
                Qt.openUrlExternally("https://github.com/ethermawe/ymusic/releases/tag/v" + root.version);
                root.accept();
            }
        }
    ]
}
