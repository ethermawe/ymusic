pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import ymusic.ui

Item {
    id: root

    property MaterialScheme scheme: Appearance.colors
    signal immersiveRequested()

    readonly property bool twoRow: width < 560
    readonly property bool compact: width < 680
    readonly property bool tiny: width < 420
    readonly property real buttonSize: tiny ? 28 : (compact ? 30 : 32)
    readonly property real innerGap: tiny ? 6 : (compact ? 10 : 14)
    readonly property bool titleFits: twoRow || (nowPlaying.width - artwork.width - 8 >= 48)
    readonly property bool showsMeter: !compact && AppSettings.visualizersEnabled && AppSettings.playerBarVisualizer && Backend.hasTrack
    property bool progressExpanded: seek.expanded || seekTwoRow.expanded

    function openTrackMenuAt(item, lx, ly) {
        if (!Backend.hasTrack) return
        const appWindow = root.Window.window
        if (!appWindow) return
        const pt = item.mapToItem(appWindow.contentItem, lx, ly)
        Backend.requestTrackMenu(Backend.nowId, Backend.nowTitle, true, pt.x, pt.y)
    }

    implicitHeight: twoRow ? 98 : 66
    opacity: Window.active ? 1 : 0.88

    Behavior on implicitHeight {
        enabled: !Appearance.performanceMode
        ElementMoveFast {}
    }

    Behavior on opacity {
        NumberAnimation { duration: Appearance.duration(160); easing.type: Easing.OutCubic }
    }

    SoftShadow {
        anchors.fill: surface
        radius: surface.radius
        blur: 18
        offset: Qt.vector2d(0, 6)
        color: Qt.rgba(0, 0, 0, 0.22)
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: Math.round(24 * AppSettings.roundingScale)
        color: root.scheme.surfaceContainerHigh
        border.width: 1
        border.color: Qt.rgba(root.scheme.outlineVariant.r, root.scheme.outlineVariant.g, root.scheme.outlineVariant.b, 0.4)

        ModSlotHost {
            anchors.fill: parent
            z: 0
            slotName: "playerBar.overlay"
            slotContext: ({
                scheme: root.scheme,
                compact: root.compact,
                twoRow: root.twoRow
            })
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            hoverEnabled: true
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    root.openTrackMenuAt(surface, mouse.x, mouse.y)
                }
            }
            onWheel: (wheel) => {
                const step = AppSettings.volumeStep
                if (wheel.angleDelta.y > 0) {
                    Backend.setVolume(Math.min(1.0, Backend.volume + step))
                } else if (wheel.angleDelta.y < 0) {
                    Backend.setVolume(Math.max(0.0, Backend.volume - step))
                }
                wheel.accepted = true
            }
        }
    }

    // Main top bar row
    Item {
        id: topRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.twoRow ? 62 : parent.height

        Row {
            id: transport
            anchors.left: parent.left
            anchors.leftMargin: root.compact ? 8 : 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.tiny ? 0 : (root.width >= 820 ? 8 : 4)

            ModSlotHost {
                layoutMode: "row"
                spacing: 6
                height: root.buttonSize
                anchors.verticalCenter: parent.verticalCenter
                visible: entries.length > 0
                slotName: "playerBar.left"
                slotContext: ({
                    scheme: root.scheme,
                    buttonSize: root.buttonSize,
                    compact: root.compact,
                    tiny: root.tiny
                })
            }

            TransportButton {
                visible: !root.twoRow
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                effect: TransportButton.Bounce
                symbol: "shuffle"
                toggledShape: "clover4"
                size: root.buttonSize
                iconSize: 19
                toggled: Backend.shuffle
                fillWhenToggled: false
                tooltip: Backend.shuffle ? qsTr("Выключить перемешивание") : qsTr("Перемешивать")
                onClicked: Backend.toggleShuffle()
            }

            TransportButton {
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                effect: TransportButton.NudgeLeft
                symbol: "skip_previous"
                hoverShape: "arrow"
                hoverAngle: -90
                size: root.buttonSize
                iconSize: root.tiny ? 20 : 22
                fillWhenToggled: false
                alwaysFilled: true
                enabled: Backend.hasTrack
                tooltip: qsTr("Предыдущий трек")
                onClicked: Backend.prev()
            }

            PlayButton {
                anchors.verticalCenter: parent.verticalCenter
                size: root.tiny ? 36 : (root.compact ? 40 : 44)
                enabled: Backend.hasTrack
                playing: Backend.playing
                color: root.scheme.primary
                hoverColor: root.scheme.primaryHover
                iconColor: root.scheme.onPrimary
                onClicked: Backend.toggle()
            }

            TransportButton {
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                effect: TransportButton.NudgeRight
                symbol: "skip_next"
                hoverShape: "arrow"
                hoverAngle: 90
                size: root.buttonSize
                iconSize: root.tiny ? 20 : 22
                alwaysFilled: true
                enabled: Backend.hasTrack
                tooltip: qsTr("Следующий трек")
                onClicked: Backend.next()
            }

            TransportButton {
                visible: !root.twoRow
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                effect: TransportButton.Bounce
                symbol: Backend.repeatMode === 2 ? "repeat_one" : "repeat"
                toggledShape: Backend.repeatMode === 2 ? "cookie4" : "cookie6"
                size: root.buttonSize
                iconSize: 19
                toggled: Backend.repeatMode !== 0
                fillWhenToggled: false
                enabled: Backend.hasTrack
                tooltip: Backend.repeatMode === 2 ? qsTr("Повтор: трек") : (Backend.repeatMode === 1 ? qsTr("Повтор: всё") : qsTr("Повтор выкл."))
                onClicked: Backend.toggleRepeat()
            }
        }

        Item {
            id: nowPlaying
            anchors.left: transport.right
            anchors.leftMargin: root.innerGap
            anchors.right: utilities.left
            anchors.rightMargin: root.innerGap
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            Item {
                id: artwork
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: root.twoRow ? 0 : -4
                width: root.tiny ? 34 : (root.width >= 760 ? 48 : 40)
                height: width
                z: 2
                scale: artHover.hovered ? 1.12 : 1

                transform: Scale {
                    id: pop
                    origin.x: artwork.width / 2
                    origin.y: artwork.height / 2
                }

                Connections {
                    target: Backend
                    function onTrackInstanceIdChanged() {
                        if (!Appearance.performanceMode) popIn.restart()
                    }
                }
                NumberAnimation {
                    id: popIn
                    target: pop
                    properties: "xScale,yScale"
                    from: 0.7
                    to: 1
                    duration: 560
                    easing.type: Easing.OutBack
                    easing.overshoot: 2.4
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Appearance.motion(artHover.hovered ? 220 : 340)
                        easing.type: artHover.hovered ? Easing.OutBack : Easing.OutCubic
                    }
                }

                SoftShadow {
                    anchors.fill: parent
                    radius: Appearance.sizes.smallArtworkRadius
                    blur: 7
                    offset: Qt.vector2d(0, 3)
                    color: Qt.rgba(0, 0, 0, artHover.hovered ? 0.22 : 0)
                }

                ArtworkImage {
                    anchors.fill: parent
                    radius: Appearance.sizes.smallArtworkRadius
                    source: Backend.hasCover ? Backend.nowCover : ""
                    crossfade: true
                    fallbackKey: Backend.nowId.length > 0 ? Backend.nowId : Backend.nowTitle
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Appearance.sizes.smallArtworkRadius
                    color: Qt.rgba(0, 0, 0, artHover.hovered && Backend.hasTrack ? 0.28 : 0)

                    Behavior on color {
                        ColorAnimation { duration: Appearance.duration(160) }
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "open_in_full"
                        iconSize: 16
                        weight: 600
                        color: "white"
                        opacity: artHover.hovered && Backend.hasTrack ? 1 : 0

                        Behavior on opacity {
                            NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                        }
                    }
                }

                HoverHandler {
                    id: artHover
                    cursorShape: Backend.hasTrack ? Qt.PointingHandCursor : Qt.ArrowCursor
                }
                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    onTapped: if (Backend.hasTrack) root.immersiveRequested()
                }
            }

            Item {
                id: info
                visible: root.titleFits
                clip: true
                property real blurAmount: !root.twoRow && seek.expanded ? 1 : 0

                Behavior on blurAmount {
                    NumberAnimation { duration: Appearance.duration(260); easing.type: Easing.OutCubic }
                }

                anchors.left: artwork.right
                anchors.leftMargin: 8
                anchors.right: root.showsMeter ? meter.left : parent.right
                anchors.rightMargin: root.showsMeter ? 9 : 0
                anchors.top: parent.top
                anchors.topMargin: root.twoRow ? 4 : 7
                anchors.bottom: root.twoRow ? parent.bottom : seekSlot.top
                anchors.bottomMargin: root.twoRow ? 4 : 0
                layer.enabled: blurAmount > 0.001
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: info.blurAmount
                    blurMax: 40
                    saturation: -0.2 * info.blurAmount
                }

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Item {
                        width: parent.width
                        height: Math.max(nowTitleItem.implicitHeight, 18)

                        readonly property bool showAiBadge: Backend.hasTrack && Backend.showAiLabels && Backend.nowIsAi

                        TitleText {
                            id: nowTitleItem
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property real badgesWidth: (playerAiBadge.visible ? playerAiBadge.width + 6 : 0)
                                + (playerTrackBadges.visible ? playerTrackBadges.width + 6 : 0)
                            width: Math.min(implicitWidth, Math.max(0, parent.width - badgesWidth))
                            text: Backend.hasTrack ? Backend.nowTitle : qsTr("Ничего не играет")
                            elide: Text.ElideRight
                            animateChange: true
                            changeDistanceX: 6
                            changeDistanceY: 0
                            font.pixelSize: Appearance.fontSize.small
                            color: root.scheme.onSurface
                            font.underline: titleHover.hovered && Backend.nowHasAlbum

                            HoverHandler {
                                id: titleHover
                                cursorShape: Backend.nowHasAlbum ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                            TapHandler {
                                enabled: Backend.nowHasAlbum
                                onTapped: Backend.openNowAlbum()
                            }

                            ShaderEffect {
                                id: scan

                                property color color: root.scheme.primary
                                property real halfWidth: 0.22
                                property real edge: 0.18
                                property real position: -halfWidth

                                anchors.top: parent.bottom
                                anchors.topMargin: 1
                                width: parent.width
                                height: 2
                                opacity: Backend.buffering ? 1 : 0
                                visible: opacity > 0
                                fragmentShader: "qrc:/shaders/gleam.frag.qsb"

                                Behavior on opacity {
                                    NumberAnimation { duration: Appearance.duration(260); easing.type: Easing.InOutSine }
                                }

                                NumberAnimation on position {
                                    running: scan.visible && !Appearance.reduceMotion
                                    from: -scan.halfWidth
                                    to: 1 + scan.halfWidth
                                    duration: 1300
                                    loops: Animation.Infinite
                                }
                            }
                        }

                        AiBadge {
                            id: playerAiBadge
                            visible: parent.showAiBadge
                            anchors.left: nowTitleItem.right
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            scheme: root.scheme
                        }

                        Row {
                            id: playerTrackBadges
                            readonly property var modBadges: {
                                const _rev = ModManager.trackBadgesRevision;
                                const tid = Backend.hasTrack ? String(Backend.nowId || "") : "";
                                return tid.length > 0 ? ModManager.trackBadgesFor(tid) : [];
                            }
                            spacing: 4
                            height: 18
                            visible: Backend.hasTrack && modBadges.length > 0
                            anchors.left: playerAiBadge.visible ? playerAiBadge.right : nowTitleItem.right
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                                model: playerTrackBadges.modBadges
                                delegate: Rectangle {
                                    id: badgePill
                                    required property var modelData
                                    readonly property string tone: String(modelData?.tone || "")
                                    readonly property string tipText: String(modelData?.tooltip || "")
                                    readonly property color bg: tone === "primary" ? root.scheme.primaryContainer
                                        : tone === "secondary" ? root.scheme.secondaryContainer
                                        : tone === "tertiary" ? root.scheme.tertiaryContainer
                                        : tone === "error" ? root.scheme.errorContainer
                                        : root.scheme.surfaceContainerHigh
                                    readonly property color fg: tone === "primary" ? root.scheme.onPrimaryContainer
                                        : tone === "secondary" ? root.scheme.onSecondaryContainer
                                        : tone === "tertiary" ? root.scheme.onTertiaryContainer
                                        : tone === "error" ? root.scheme.onErrorContainer
                                        : root.scheme.onSurfaceVariant

                                    height: 18
                                    radius: 9
                                    implicitWidth: badgeLbl.implicitWidth + 10
                                    color: bg
                                    border.width: 1
                                    border.color: Qt.alpha(fg, 0.18)

                                    StyledText {
                                        id: badgeLbl
                                        anchors.centerIn: parent
                                        text: String(badgePill.modelData?.text || "")
                                        font.pixelSize: 10
                                        font.weight: Font.Bold
                                        font.letterSpacing: 0.4
                                        color: badgePill.fg
                                    }

                                    HoverHandler {
                                        id: badgeHover
                                        enabled: badgePill.tipText.length > 0
                                    }

                                    StyledToolTip {
                                        visible: badgeHover.hovered && badgePill.tipText.length > 0
                                        text: badgePill.tipText
                                    }
                                }
                            }
                        }
                    }

                    ArtistLinks {
                        width: parent.width
                        links: Backend.nowArtistLinks
                        fallbackText: Backend.hasTrack ? Backend.nowArtists : qsTr("Выберите трек")
                        fallbackClickable: Backend.hasTrack && Backend.nowHasArtist
                        clickable: Backend.hasTrack
                        color: root.scheme.onSurfaceVariant
                        font.pixelSize: Appearance.fontSize.smaller
                    }
                }
            }

            CompactMeter {
                id: meter
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 30
                height: 34
                Reveal.shown: root.showsMeter
                active: Backend.playing
            }

            Item {
                id: seekSlot
                visible: !root.twoRow
                anchors.left: root.titleFits ? artwork.right : parent.left
                anchors.leftMargin: root.titleFits ? 8 : 0
                anchors.right: parent.right
                anchors.rightMargin: root.showsMeter ? 39 : 0
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 2
                height: 18

                HoverHandler {
                    id: seekHover
                    cursorShape: seek.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                }

                SeekBar {
                    id: seek
                    anchors.fill: parent
                    externalHover: seekHover.hovered

                    property real lift: seek.expanded ? -5 : 0
                    Behavior on lift {
                        enabled: !Appearance.performanceMode
                        Bounce {}
                    }
                    transform: Translate { y: seek.lift }

                    scheme: root.scheme
                }
            }

            Row {
                visible: !root.twoRow && opacity > 0
                anchors.left: seekSlot.left
                anchors.right: seekSlot.right
                anchors.bottom: seekSlot.top
                anchors.bottomMargin: -2
                transform: Translate { y: seek.lift }
                opacity: seek.expanded ? 1 : 0

                Behavior on opacity {
                    NumberAnimation { duration: Appearance.duration(160) }
                }

                StyledText {
                    width: parent.width / 2
                    text: Format.playbackTime(seek.displayPositionMs)
                    tabularNumbers: true
                    font.pixelSize: Appearance.fontSize.smallest
                    font.weight: Font.Medium
                    color: root.scheme.onSurface
                }
                StyledText {
                    width: parent.width / 2
                    horizontalAlignment: Text.AlignRight
                    text: "−" + Format.playbackTime(Math.max(seek.durationMs - seek.displayPositionMs, 0))
                    tabularNumbers: true
                    font.pixelSize: Appearance.fontSize.smallest
                    font.weight: Font.Medium
                    color: root.scheme.onSurface
                }
            }
        }

        Row {
            id: utilities
            anchors.right: parent.right
            anchors.rightMargin: root.compact ? 8 : 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.tiny ? 0 : (root.width >= 820 ? 8 : 4)
            z: 3

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                symbol: "favorite"
                toggled: Backend.nowLiked
                fillWhenToggled: true
                burst: Backend.nowLiked ? "" : "hearts"
                size: root.buttonSize
                iconSize: 20
                tooltip: Backend.nowLiked ? qsTr("Убрать из «Мне нравится»") : qsTr("Добавить в «Мне нравится»")
                enabled: Backend.hasTrack
                onClicked: Backend.toggleNowLike()
            }

            IconButton {
                id: moreButton
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                symbol: "more_horiz"
                size: root.buttonSize
                iconSize: 20
                tooltip: qsTr("Действия с треком")
                enabled: Backend.hasTrack
                onClicked: root.openTrackMenuAt(moreButton, moreButton.width, 0)
            }

            IconButton {
                visible: !root.tiny
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                symbol: "lyrics"
                size: root.buttonSize
                iconSize: 20
                toggled: UiState.showingLyrics
                tooltip: qsTr("Текст трека")
                onClicked: UiState.toggleLyricsPanel()
            }

            IconButton {
                visible: !root.tiny
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                symbol: "queue_music"
                size: root.buttonSize
                iconSize: 20
                toggled: UiState.showingQueue
                tooltip: qsTr("Очередь")
                onClicked: UiState.toggleQueuePanel()
            }

            IconButton {
                id: ynisonButton
                bounce: false
                visible: !root.tiny && Backend.ynisonEnabled
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                symbol: "devices"
                size: root.buttonSize
                iconSize: 20
                toggled: ynisonPopup.visible || (!Backend.ynisonIsSelfActive && Backend.ynisonActiveDeviceId.length > 0)
                Accessible.name: qsTr("Устройства")
                tooltip: ynisonPopup.visible ? "" : qsTr("Устройства")
                onClicked: ynisonPopup.visible ? ynisonPopup.close() : ynisonPopup.open()
            }

            YnisonDevicesPopup {
                id: ynisonPopup
                parent: ynisonButton
                barItem: surface
                scheme: root.scheme
            }

            ModSlotHost {
                layoutMode: "row"
                anchors.verticalCenter: parent.verticalCenter
                height: root.buttonSize
                spacing: 4
                visible: !root.tiny && implicitWidth > 0
                slotName: "playerBar.controls"
                slotContext: ({
                    scheme: root.scheme,
                    buttonSize: root.buttonSize,
                    compact: root.compact
                })
            }

            VolumeControl {
                visible: !root.twoRow
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                scheme: root.scheme
                symbol: "open_in_full"
                size: root.buttonSize
                iconSize: 18
                tooltip: qsTr("Иммерсивный плеер")
                onClicked: root.immersiveRequested()
            }
        }
    }

    // Two-row seek strip when window is very narrow (< 560px)
    Item {
        opacity: root.twoRow ? 1 : 0
        visible: opacity > 0.01
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 6
        height: 26

        Behavior on opacity {
            NumberAnimation { duration: Appearance.duration(160); easing.type: Easing.OutCubic }
        }

        StyledText {
            id: posLabel
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: Format.playbackTime(seekTwoRow.displayPositionMs)
            tabularNumbers: true
            font.pixelSize: Appearance.fontSize.smallest
            color: root.scheme.onSurfaceVariant
        }

        SeekBar {
            id: seekTwoRow
            anchors.left: posLabel.right
            anchors.right: durLabel.left
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            height: 20
            scheme: root.scheme
        }

        StyledText {
            id: durLabel
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Format.playbackTime(seekTwoRow.durationMs)
            tabularNumbers: true
            font.pixelSize: Appearance.fontSize.smallest
            color: root.scheme.onSurfaceVariant
        }
    }
}
