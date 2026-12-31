pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import ymusic.ui

T.Popup {
    id: root

    property MaterialScheme scheme: Appearance.colors
    required property Item barItem

    function deviceIcon(deviceType) {
        const t = String(deviceType || "").toUpperCase()
        if (t === "ANDROID" || t === "IOS" || t === "ANDROID_WEAR") return "smartphone"
        if (t === "TV" || t === "ANDROID_TV" || t === "APPLE_TV" || t === "WEB_TV") return "tv"
        if (t === "SMART_SPEAKER") return "speaker"
        if (t === "WEB" || t === "WEB_DESKTOP") return "computer"
        return "devices"
    }

    // Координаты отсчитываются от кнопки, чтобы повторный клик обрабатывала она сама.
    x: parent ? parent.width - width : 0
    // Кнопка по центру панели. Нижний край меню остаётся на 10 px выше неё.
    y: parent && barItem ? -height - 10 - (barItem.height - parent.height) / 2 : 0
    margins: 12
    width: 340
    implicitHeight: Math.min(460, contentCol.implicitHeight + topPadding + bottomPadding)
    padding: 16
    focus: true
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Appearance.duration(150); easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: Appearance.duration(110); easing.type: Easing.InCubic }
    }

    background: Item {
        SoftShadow {
            anchors.fill: bgRect
            radius: bgRect.radius
            blur: 22
            offset: Qt.vector2d(0, 8)
            color: Qt.rgba(0, 0, 0, 0.28)
        }
        Rectangle {
            id: bgRect
            anchors.fill: parent
            radius: 20
            color: root.scheme.surfaceContainerHigh
            border.width: 1
            border.color: Qt.rgba(root.scheme.outlineVariant.r, root.scheme.outlineVariant.g, root.scheme.outlineVariant.b, 0.45)
        }
    }

    contentItem: ColumnLayout {
        id: contentCol
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            MaterialSymbol {
                text: "devices"
                iconSize: 20
                color: Backend.ynisonConnected ? root.scheme.primary : root.scheme.onSurfaceVariant
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    text: qsTr("Устройства")
                    font.pixelSize: Appearance.fontSize.normal
                    font.weight: Font.DemiBold
                    color: root.scheme.onSurface
                }

                StyledText {
                    text: Backend.ynisonStatus
                    font.pixelSize: Appearance.fontSize.smaller
                    color: Backend.ynisonIsError ? root.scheme.error : root.scheme.onSurfaceVariant
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            IconButton {
                visible: Backend.ynisonEnabled && (!Backend.ynisonConnected || Backend.ynisonIsError)
                size: 32
                iconSize: 18
                scheme: root.scheme
                symbol: "refresh"
                tooltip: qsTr("Переподключить")
                onClicked: Backend.ynisonReconnect()
            }
        }

        // Пульт удалённого воспроизведения, если активно другое устройство
        Rectangle {
            readonly property bool remoteActive: Backend.ynisonConnected
                && !Backend.ynisonIsSelfActive
                && Backend.ynisonActiveDeviceId.length > 0
                && Boolean(Backend.ynisonRemoteTrack.has_track)

            Layout.fillWidth: true
            implicitHeight: remoteActive ? (remoteCol.implicitHeight + 20) : 0
            opacity: remoteActive ? 1 : 0
            visible: implicitHeight > 0 || opacity > 0.01
            clip: true
            radius: 14
            color: root.scheme.surfaceContainerHighest

            Behavior on implicitHeight {
                enabled: root.opened && !Appearance.performanceMode && !Appearance.reduceMotion
                ElementMoveFast {}
            }
            Behavior on opacity {
                NumberAnimation { duration: Appearance.duration(160); easing.type: Easing.OutCubic }
            }

            ColumnLayout {
                id: remoteCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    MediaArtwork {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        radius: 8
                        source: Backend.ynisonRemoteTrack.cover_url ? String(Backend.ynisonRemoteTrack.cover_url) : ""
                        placeholderSymbol: "music_note"
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        StyledText {
                            Layout.fillWidth: true
                            text: Backend.ynisonRemoteTrack.title ? String(Backend.ynisonRemoteTrack.title) : ""
                            font.pixelSize: Appearance.fontSize.small
                            font.weight: Font.DemiBold
                            color: root.scheme.onSurface
                            elide: Text.ElideRight
                        }

                        StyledText {
                            text: Boolean(Backend.ynisonRemoteTrack.paused) ? qsTr("На паузе на другом устройстве") : qsTr("Играет на другом устройстве")
                            font.pixelSize: Appearance.fontSize.smaller
                            color: root.scheme.onSurfaceVariant
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    IconButton {
                        size: 32
                        iconSize: 18
                        scheme: root.scheme
                        symbol: "skip_previous"
                        tooltip: qsTr("Предыдущий трек")
                        onClicked: Backend.ynisonRemotePrev()
                    }
                    IconButton {
                        size: 34
                        iconSize: 20
                        variant: IconButton.Filled
                        scheme: root.scheme
                        symbol: Boolean(Backend.ynisonRemoteTrack.paused) ? "play_arrow" : "pause"
                        alwaysFilled: true
                        tooltip: Boolean(Backend.ynisonRemoteTrack.paused) ? qsTr("Воспроизвести") : qsTr("Пауза")
                        onClicked: Backend.ynisonRemoteToggle()
                    }
                    IconButton {
                        size: 32
                        iconSize: 18
                        scheme: root.scheme
                        symbol: "skip_next"
                        tooltip: qsTr("Следующий трек")
                        onClicked: Backend.ynisonRemoteNext()
                    }

                    Item { Layout.fillWidth: true }

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "play_circle"
                        text: qsTr("Слушать здесь")
                        enabled: Backend.ynisonDeviceId.length > 0
                        onClicked: Backend.ynisonSelectDevice(Backend.ynisonDeviceId)
                    }
                }
            }
        }

        // Список устройств
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            visible: Backend.ynisonConnected && Backend.ynisonDevices.length > 0

            Repeater {
                model: Backend.ynisonDevices

                delegate: Rectangle {
                    id: devCard
                    required property var modelData
                    readonly property string devId: String(modelData.id || "")
                    readonly property string devTitle: String(modelData.title || "Устройство")
                    readonly property string devType: String(modelData.type || "")
                    readonly property bool isSelf: Boolean(modelData.is_self)
                    readonly property bool isActive: Boolean(modelData.is_active)
                    readonly property bool canBePlayer: Boolean(modelData.can_be_player)
                    readonly property int volGranularity: Number(modelData.volume_granularity || 0)
                    readonly property real devVolume: Number(modelData.volume !== undefined ? modelData.volume : 0.7)

                    Layout.fillWidth: true
                    implicitHeight: devCol.implicitHeight + 14
                    radius: 12
                    color: isActive
                        ? Qt.alpha(root.scheme.primaryContainer, 0.55)
                        : (devMouse.containsMouse && canBePlayer ? root.scheme.layer1Hover : "transparent")
                    border.width: isActive ? 1 : 0
                    border.color: Qt.alpha(root.scheme.primary, 0.45)

                    Behavior on color { ElementMoveFastColor {} }
                    Behavior on border.color { ElementMoveFastColor {} }
                    Behavior on implicitHeight {
                        enabled: root.opened && !Appearance.performanceMode && !Appearance.reduceMotion
                        ElementMoveFast {}
                    }

                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: devCard.canBePlayer && devCard.devId.length > 0
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: Backend.ynisonSelectDevice(devCard.devId)
                    }

                    ColumnLayout {
                        id: devCol
                        anchors.fill: parent
                        anchors.margins: 7
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            MaterialSymbol {
                                text: root.deviceIcon(devCard.devType)
                                iconSize: 20
                                color: devCard.isActive ? root.scheme.primary : root.scheme.onSurfaceVariant
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                StyledText {
                                    Layout.fillWidth: true
                                    text: devCard.isSelf ? (devCard.devTitle + qsTr(" (это устройство)")) : devCard.devTitle
                                    font.pixelSize: Appearance.fontSize.small
                                    font.weight: devCard.isActive ? Font.DemiBold : Font.Normal
                                    color: devCard.isActive ? root.scheme.primary : root.scheme.onSurface
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    visible: devCard.isActive || !devCard.canBePlayer
                                    text: devCard.isActive ? qsTr("Активно") : qsTr("Только пульт")
                                    font.pixelSize: Appearance.fontSize.smaller
                                    color: devCard.isActive ? root.scheme.primary : root.scheme.onSurfaceVariant
                                }
                            }

                            Item {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                visible: devCard.isActive

                                readonly property bool playing: devCard.isSelf ? Backend.playing
                                    : Boolean(Backend.ynisonRemoteTrack.has_track) && !Backend.ynisonRemoteTrack.paused
                                readonly property bool showMeter: devCard.isSelf && playing
                                    && AppSettings.visualizersEnabled && !Appearance.reduceMotion && !Appearance.performanceMode

                                CompactMeter {
                                    anchors.fill: parent
                                    visible: parent.showMeter
                                    active: root.visible && visible
                                }

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: !parent.showMeter
                                    text: parent.playing ? "play_arrow" : "pause"
                                    iconSize: 20
                                    color: root.scheme.primary
                                }
                            }
                        }

                        RowLayout {
                            readonly property bool volVisible: !devCard.isSelf && devCard.isActive && devCard.volGranularity > 0

                            Layout.fillWidth: true
                            Layout.preferredHeight: volVisible ? Math.max(24, volSlider.implicitHeight) : 0
                            opacity: volVisible ? 1 : 0
                            visible: Layout.preferredHeight > 0 || opacity > 0.01
                            clip: true
                            spacing: 8

                            Behavior on Layout.preferredHeight {
                                enabled: root.opened && !Appearance.performanceMode && !Appearance.reduceMotion
                                ElementMoveFast {}
                            }
                            Behavior on opacity {
                                NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                            }

                            MaterialSymbol {
                                text: "volume_up"
                                iconSize: 16
                                color: root.scheme.onSurfaceVariant
                            }

                            StyledSlider {
                                id: volSlider
                                Layout.fillWidth: true
                                scheme: root.scheme
                                trackThickness: 6
                                handleLength: 16
                                showStopIndicator: false
                                value: devCard.devVolume
                                onMoved: Backend.ynisonRemoteVolume(devCard.devId, value)
                            }
                        }
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: Backend.ynisonConnected && Backend.ynisonDevices.length === 0
            text: qsTr("Активные устройства не найдены")
            font.pixelSize: Appearance.fontSize.smaller
            color: root.scheme.onSurfaceVariant
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
