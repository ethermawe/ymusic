pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import ymusic.ui

Item {
    id: root

    property bool settingsSelected: false
    readonly property int activePage: settingsSelected ? -1 : (UiState.activeModPageId.length > 0 ? -1 : Backend.page)
    property bool compact: false
    readonly property int compactWidth: 88
    readonly property int minimumExpandedWidth: 240
    readonly property int maximumExpandedWidth: 360
    property real expandedWidth: minimumExpandedWidth
    property bool resizing: false
    property bool toggleVisible: true
    readonly property bool isCompact: compact
    signal settingsRequested()
    signal navigationRequested()
    signal toggleCompactRequested()

    implicitWidth: isCompact ? compactWidth : Math.max(minimumExpandedWidth, Math.min(maximumExpandedWidth, expandedWidth))

    Behavior on implicitWidth {
        enabled: !Appearance.performanceMode && !Appearance.reduceMotion && !root.resizing
        ElementMove {}
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: root.isCompact ? 10 : 12
        spacing: 10

        Item {
            visible: root.toggleVisible
            Layout.fillWidth: true
            Layout.preferredHeight: 36

            StyledText {
                opacity: root.isCompact ? 0 : 1
                visible: opacity > 0.01
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.right: collapseToggle.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Навигация")
                elide: Text.ElideRight
                font.pixelSize: Appearance.fontSize.smaller
                font.weight: Font.DemiBold
                color: Appearance.colors.onSurfaceVariant

                Behavior on opacity {
                    NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                }
            }

            IconButton {
                id: collapseToggle
                x: root.isCompact ? Math.round((parent.width - width) / 2) : (parent.width - width)
                anchors.verticalCenter: parent.verticalCenter
                symbol: root.isCompact ? "left_panel_open" : "left_panel_close"
                size: 36
                iconSize: 22
                Accessible.name: tooltip
                tooltip: root.isCompact ? qsTr("Развернуть меню") : qsTr("Свернуть меню")
                onClicked: root.toggleCompactRequested()

                Behavior on x {
                    enabled: !Appearance.performanceMode && !Appearance.reduceMotion && !root.resizing
                    ElementMove {}
                }
            }
        }

        // User Profile Header
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            radius: Appearance.rounding.normal
            color: Appearance.colors.surfaceContainerLow
            border.width: 1
            border.color: Appearance.colors.layer0Border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: root.isCompact ? 0 : 10
                anchors.rightMargin: root.isCompact ? 0 : 8
                spacing: root.isCompact ? 0 : 10

                ArtworkImage {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    Layout.alignment: root.isCompact ? Qt.AlignHCenter | Qt.AlignVCenter : Qt.AlignVCenter
                    circular: true
                    squiggly: false
                    source: Backend.userHasAvatar ? Backend.userAvatar : ""
                    placeholderSymbol: "person"
                    borderWidth: 1
                    borderColor: Appearance.colors.layer0Border
                }

                StyledText {
                    Layout.fillWidth: true
                    opacity: root.isCompact ? 0 : 1
                    visible: opacity > 0.01
                    text: Backend.loggedIn ? Backend.userName : qsTr("Гость")
                    font.pixelSize: Appearance.fontSize.small
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight

                    Behavior on opacity {
                        NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                    }
                }

                IconButton {
                    symbol: "logout"
                    size: 28
                    iconSize: 16
                    tooltip: qsTr("Выйти из аккаунта")
                    opacity: (!root.isCompact && Backend.loggedIn) ? 1 : 0
                    visible: opacity > 0.01
                    enabled: !root.isCompact && Backend.loggedIn
                    onClicked: Backend.logout()

                    Behavior on opacity {
                        NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Flickable {
            id: navigationFlickable
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: navColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onContentHeightChanged: {
                const maxY = Math.max(0, contentHeight - height);
                if (contentY > maxY) contentY = maxY;
            }

            FastWheel { target: navigationFlickable }

            Column {
                id: navColumn
                width: parent.width
                spacing: 3

                NavigationItem {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Моя волна")
                    iconShape: "softBurst"
                    symbol: "waves"
                    selected: root.activePage === 1
                    onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.startWave(); }
                }

                NavigationItem {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Главная")
                    iconShape: "cookie9"
                    symbol: "home"
                    selected: root.activePage === 0
                    onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.loadHome(); }
                }

                SectionLabel {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Медиатека")
                }

                NavigationItem {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Мне нравится")
                    iconShape: "heart"
                    keepsShape: true
                    symbol: "favorite"
                    selected: root.activePage === 2
                    onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.loadLikes(); }
                }

                NavigationItem {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Загружено")
                    iconShape: "clamShell"
                    symbol: "download_done"
                    selected: root.activePage === 7
                    onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.loadDownloads(); }
                }

                SectionLabel {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Коллекции")
                    trailing: IconButton {
                        symbol: "add"
                        size: 30
                        iconSize: 18
                        iconColor: Appearance.colors.primary
                        tooltip: qsTr("Создать плейлист")
                        onClicked: UiState.createPlaylistRequested()
                    }
                }

                Column {
                    width: parent.width
                    spacing: 0

                    NavigationItem {
                        width: parent.width
                        compact: root.isCompact
                        text: qsTr("Плейлисты")
                        iconShape: "bun"
                        symbol: "library_music"
                        selected: root.activePage === 3
                        trailing: IconButton {
                            visible: !root.isCompact && Backend.pinnedPlaylists.length > 0
                            symbol: "expand_more"
                            iconRotation: AppSettings.pinnedPlaylistsExpanded ? 0 : -90
                            size: 26
                            iconSize: 18
                            tooltip: AppSettings.pinnedPlaylistsExpanded ? qsTr("Свернуть закреплённые") : qsTr("Развернуть закреплённые")
                            onClicked: AppSettings.pinnedPlaylistsExpanded = !AppSettings.pinnedPlaylistsExpanded
                        }
                        onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.loadPlaylists(); }
                    }

                    Item {
                        id: pinnedSection
                        readonly property bool expanded: !root.isCompact && AppSettings.pinnedPlaylistsExpanded && Backend.pinnedPlaylists.length > 0
                        width: parent.width
                        height: expanded ? pinnedColumn.implicitHeight + 3 : 0
                        visible: height > 0
                        clip: true
                        opacity: expanded ? 1 : 0
                        enabled: expanded

                        Behavior on height {
                            enabled: !Appearance.performanceMode
                            ElementMove {}
                        }
                        Behavior on opacity {
                            enabled: !Appearance.performanceMode
                            NumberAnimation { duration: Appearance.duration(180); easing.type: Easing.OutCubic }
                        }

                        Column {
                            id: pinnedColumn
                            width: parent.width
                            y: pinnedSection.expanded ? 3 : -Math.min(16, implicitHeight * 0.25)
                            spacing: 3

                            Behavior on y {
                                enabled: !Appearance.performanceMode
                                ElementMove {}
                            }

                            Repeater {
                                model: Backend.pinnedPlaylists

                                NavigationItem {
                                    id: pinnedItem
                                    required property var modelData
                                    width: parent.width
                                    compact: root.isCompact
                                    indent: 10
                                    text: modelData.title ?? ""
                                    fallbackKey: modelData.key ?? text
                                    showArtwork: true
                                    artworkUrl: (modelData.has_cover ?? false) ? (modelData.cover_url ?? "") : ""
                                    symbol: "library_music"
                                    selected: root.activePage === 6 && Backend.activePlaylistKey === (modelData.key ?? "")
                                    trailing: IconButton {
                                        symbol: "close"
                                        size: 24
                                        iconSize: 15
                                        opacity: pinnedItem.hovered ? 0.85 : 0
                                        visible: opacity > 0.01
                                        tooltip: qsTr("Открепить плейлист")

                                        Behavior on opacity {
                                            NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                                        }
                                        onClicked: Backend.feature({
                                            action: "toggle_pin_playlist",
                                            uid: pinnedItem.modelData.uid,
                                            kind: pinnedItem.modelData.kind
                                        })
                                    }
                                    onClicked: {
                                        root.navigationRequested();
                                        Backend.feature({
                                            action: "open_playlist",
                                            uid: pinnedItem.modelData.uid,
                                            kind: pinnedItem.modelData.kind,
                                            title: pinnedItem.modelData.title ?? "Плейлист"
                                        });
                                    }
                                    TapHandler {
                                        acceptedButtons: Qt.RightButton
                                        onTapped: Backend.feature({
                                            action: "toggle_pin_playlist",
                                            uid: pinnedItem.modelData.uid,
                                            kind: pinnedItem.modelData.kind
                                        })
                                    }
                                }
                            }
                        }
                    }
                }

                NavigationItem {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Альбомы")
                    iconShape: "sunny"
                    symbol: "album"
                    selected: root.activePage === 4
                    onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.loadAlbums(); }
                }

                NavigationItem {
                    width: parent.width
                    compact: root.isCompact
                    text: qsTr("Артисты")
                    iconShape: "clover4"
                    symbol: "group"
                    selected: root.activePage === 5
                    onClicked: { root.navigationRequested(); UiState.closeModPage(); Backend.loadArtists(); }
                }

                SectionLabel {
                    width: parent.width
                    compact: root.isCompact
                    visible: modPagesRepeater.count > 0
                    text: qsTr("Моды")
                }

                Repeater {
                    id: modPagesRepeater
                    model: ModManager.reloadRevision >= 0 ? ModManager.slotEntries("sidebar.page") : []

                    delegate: NavigationItem {
                        required property var modelData
                        readonly property string entryKey: modelData.entryId || modelData.modId
                        width: parent.width
                        compact: root.isCompact
                        text: modelData.title || modelData.modName || ""
                        iconShape: modelData.shape || "gem"
                        symbol: modelData.symbol || "extension"
                        selected: !root.settingsSelected && UiState.activeModPageId === entryKey
                        onClicked: { root.navigationRequested(); UiState.openModPage(entryKey); }
                    }
                }
            }
        }

        ModSlotHost {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            layoutMode: "column"
            spacing: 8
            visible: !root.isCompact && entries.length > 0
            slotName: "sidebar.footer"
            slotContext: ({ compact: root.isCompact, sidebarWidth: root.width })
        }

        NavigationItem {
            Layout.fillWidth: true
            compact: root.isCompact
            text: qsTr("Настройки")
            iconShape: "cookie12"
            symbol: "settings"
            selected: root.settingsSelected
            onClicked: root.settingsRequested()
        }
    }
}
