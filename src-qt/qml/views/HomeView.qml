pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Templates as T
import ymusic.ui

Flickable {
    id: root

    topMargin: width < 560 ? Appearance.sizes.topBarHeight : 0
    contentWidth: width
    contentHeight: column.y + column.implicitHeight + 32 + Appearance.sizes.playerBarClearance
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    ScrollBar.vertical: StyledScrollBar { topPadding: 4 + Appearance.sizes.topBarHeight }
    FastWheel { target: root }

    property real lastContentY: 0
    onVisibleChanged: lastContentY = contentY
    onContentYChanged: {
        const dy = contentY - lastContentY;
        lastContentY = contentY;
        if (visible && contentHeight > height + 40 && Math.abs(dy) < 400) {
            UiState.reportScroll(dy, contentY <= originY + 8);
        }
    }

    readonly property real margin: Appearance.sizes.pageMargin
    readonly property real innerWidth: Math.max(0, width - 2 * margin)
    readonly property bool narrow: innerWidth < 680
    readonly property bool wideHero: innerWidth >= 860
    readonly property int heroGap: 16
    readonly property int leftColumnWidth: wideHero
        ? Math.round((innerWidth - heroGap) * 0.64)
        : innerWidth
    readonly property int rightColumnWidth: wideHero
        ? Math.max(260, innerWidth - heroGap - leftColumnWidth)
        : innerWidth

    // M3 Expressive corner tokens scaled by user roundingScale
    readonly property int heroOuterRadius: Math.max(0, Math.round(32 * AppSettings.roundingScale))
    readonly property int cardOuterRadius: Math.max(0, Math.round(20 * AppSettings.roundingScale))

    readonly property var personalCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("personal") : []
    readonly property var newReleaseCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("new_releases") : []
    readonly property var newPlaylistCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("new_playlists") : []
    readonly property var userPlaylistCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("user_playlists") : []
    readonly property var userAlbumCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("user_albums") : []
    readonly property var uncategorizedCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("") : []

    readonly property Segment segPersonal: Segment { text: "Для вас"; symbol: "auto_awesome" }
    readonly property Segment segReleases: Segment { text: "Новые релизы"; symbol: "new_releases" }
    readonly property Segment segNewPlaylists: Segment { text: "Новые плейлисты"; symbol: "library_music" }
    readonly property Segment segAlbums: Segment { text: "Альбомы"; symbol: "album" }
    readonly property Segment segUncategorized: Segment { text: "Коллекция"; symbol: "library_music" }

    property string activeShowcaseKey: "personal"
    property int activeShowcaseTab: 0
    property var showcaseTabs: []
    property list<Segment> showcaseSegments
    readonly property var currentShowcaseTab: (activeShowcaseTab >= 0 && activeShowcaseTab < showcaseTabs.length)
        ? showcaseTabs[activeShowcaseTab] : null
    readonly property var currentShowcaseItems: currentShowcaseTab ? currentShowcaseTab.items : []
    readonly property bool hasShowcase: showcaseTabs.length > 0
    readonly property bool hasUserPlaylists: userPlaylistCards.length > 0

    property bool historyExpanded: false
    readonly property int historyColumns: innerWidth >= 780 ? 2 : 1
    readonly property int historyCollapsedLimit: historyColumns === 1 ? 4 : 6
    readonly property int historyExpandedLimit: historyColumns === 1 ? 10 : 16
    readonly property int historyVisibleLimit: historyExpanded ? historyExpandedLimit : historyCollapsedLimit

    function rebuildShowcaseTabs() {
        const tabs = [];
        if (personalCards.length > 0) {
            tabs.push({ key: "personal", segment: segPersonal, items: personalCards, showsSeeAll: false, seeAllAction: "" });
        }
        if (newReleaseCards.length > 0) {
            tabs.push({ key: "new_releases", segment: segReleases, items: newReleaseCards, showsSeeAll: false, seeAllAction: "" });
        }
        if (newPlaylistCards.length > 0) {
            tabs.push({ key: "new_playlists", segment: segNewPlaylists, items: newPlaylistCards, showsSeeAll: false, seeAllAction: "" });
        }
        if (userAlbumCards.length > 0) {
            tabs.push({ key: "user_albums", segment: segAlbums, items: userAlbumCards, showsSeeAll: true, seeAllAction: "albums" });
        }
        if (uncategorizedCards.length > 0) {
            tabs.push({ key: "uncategorized", segment: segUncategorized, items: uncategorizedCards, showsSeeAll: true, seeAllAction: "playlists" });
        }

        showcaseTabs = tabs;
        showcaseSegments = [];
        for (let i = 0; i < tabs.length; ++i) {
            showcaseSegments.push(tabs[i].segment);
        }

        let idx = -1;
        for (let i = 0; i < tabs.length; ++i) {
            if (tabs[i].key === activeShowcaseKey) {
                idx = i;
                break;
            }
        }
        if (idx >= 0) {
            activeShowcaseTab = idx;
        } else {
            activeShowcaseTab = 0;
            activeShowcaseKey = tabs.length > 0 ? tabs[0].key : "";
        }
    }

    function selectShowcaseTab(index) {
        if (index >= 0 && index < showcaseTabs.length) {
            activeShowcaseTab = index;
            activeShowcaseKey = showcaseTabs[index].key;
        }
    }

    Component.onCompleted: rebuildShowcaseTabs()

    Connections {
        target: Backend.cards
        function onRevisionChanged() {
            root.rebuildShowcaseTabs();
        }
    }

    component HomeQuickTile: T.AbstractButton {
        id: quickTile

        property string title: ""
        property string subtitle: ""
        property string symbol: "music_note"
        property string iconShape: "cookie9"
        property bool keepsShape: false
        property color badgeColor: Appearance.colors.secondaryContainer
        property color badgeIconColor: Appearance.colors.onSecondaryContainer

        implicitHeight: 68
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        scale: down ? 0.985 : 1.0

        Behavior on scale {
            enabled: !Appearance.performanceMode
            NumberAnimation {
                duration: Appearance.duration(120)
                easing.type: Easing.OutCubic
            }
        }

        background: Rectangle {
            radius: root.cardOuterRadius
            color: quickTile.hovered
                ? Appearance.colors.surfaceContainerHighest
                : Appearance.colors.surfaceContainerHigh
            border.width: quickTile.visualFocus ? 2 : 0
            border.color: Appearance.colors.primary

            Behavior on color { ElementMoveFastColor {} }
        }

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 16
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 14

            ShapeIcon {
                Layout.alignment: Qt.AlignVCenter
                size: 44
                iconSize: 22
                shape: quickTile.iconShape
                keepsShape: quickTile.keepsShape
                symbol: quickTile.symbol
                color: quickTile.badgeColor
                iconColor: quickTile.badgeIconColor
                hovered: quickTile.hovered
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: quickTile.title
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: Appearance.colors.onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: quickTile.subtitle
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: Appearance.colors.onSurfaceVariant
                }
            }

            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                text: "chevron_right"
                iconSize: 18
                color: Appearance.colors.onSurfaceVariant
                opacity: quickTile.hovered ? 1.0 : 0.6

                Behavior on opacity {
                    enabled: !Appearance.performanceMode
                    NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                }
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component HomePlaylistTile: T.AbstractButton {
        id: playlistTile

        required property var cardData
        readonly property int effectiveCardIndex: (cardData?.cardIndex !== undefined && cardData?.cardIndex !== null)
            ? Number(cardData.cardIndex) : -1
        readonly property url artworkUrl: (cardData?.hasCover ?? false) ? (cardData?.coverUrl ?? "") : ""
        readonly property string title: cardData?.title ?? ""
        readonly property string subtitle: cardData?.subtitle ?? ""
        readonly property bool isPinned: cardData?.pinned ?? false

        readonly property int pressRadius: Math.max(8, Math.round(12 * AppSettings.roundingScale))
        readonly property int currentRadius: down ? pressRadius : root.cardOuterRadius
        readonly property int artRadius: Math.max(6, root.cardOuterRadius - 8)

        implicitHeight: 68
        hoverEnabled: true
        focusPolicy: Qt.TabFocus

        onClicked: Backend.openCard(playlistTile.effectiveCardIndex)
        onReleased: {
            if (hovered) {
                UiState.launchHero(tileArt, playlistTile.artworkUrl, false);
            }
        }

        background: Rectangle {
            radius: playlistTile.currentRadius
            color: playlistTile.hovered
                ? Appearance.colors.surfaceContainerHighest
                : Appearance.colors.surfaceContainerHigh
            border.width: playlistTile.visualFocus ? 2 : 0
            border.color: Appearance.colors.primary

            Behavior on radius {
                enabled: !Appearance.performanceMode
                NumberAnimation {
                    duration: Appearance.motion(220)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }
            Behavior on color { ElementMoveFastColor {} }
        }

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 12
            scale: playlistTile.down ? 0.985 : 1.0

            Behavior on scale {
                enabled: !Appearance.performanceMode
                NumberAnimation {
                    duration: Appearance.motion(180)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            Item {
                Layout.preferredWidth: 52
                Layout.preferredHeight: 52

                ArtworkImage {
                    id: tileArt
                    anchors.fill: parent
                    radius: playlistTile.artRadius
                    source: playlistTile.artworkUrl
                    placeholderSymbol: "queue_music"
                    fallbackKey: playlistTile.title
                }

                Rectangle {
                    anchors.fill: parent
                    radius: playlistTile.artRadius
                    color: Qt.rgba(0, 0, 0, 0.38)
                    opacity: playlistTile.hovered ? 1.0 : 0.0

                    Behavior on opacity {
                        enabled: !Appearance.performanceMode
                        NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "arrow_forward"
                        iconSize: 18
                        fill: 1
                        color: "white"
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: playlistTile.title
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    color: Appearance.colors.onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: playlistTile.subtitle
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: Appearance.colors.onSurfaceVariant
                }
            }

            IconButton {
                Layout.alignment: Qt.AlignVCenter
                visible: playlistTile.hovered || playlistTile.isPinned
                variant: IconButton.Standard
                symbol: "push_pin"
                toggled: playlistTile.isPinned
                size: 32
                iconSize: 16
                tooltip: playlistTile.isPinned ? qsTr("Открепить плейлист") : qsTr("Закрепить в сайдбаре")
                onClicked: Backend.feature({action: "toggle_pin_playlist", card_index: playlistTile.effectiveCardIndex})
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: tilePinMenu.popup()
        }

        StyledMenu {
            id: tilePinMenu
            StyledMenuItem {
                symbol: "push_pin"
                text: playlistTile.isPinned ? qsTr("Открепить из сайдбара") : qsTr("Закрепить в сайдбаре")
                onTriggered: Backend.feature({action: "toggle_pin_playlist", card_index: playlistTile.effectiveCardIndex})
            }
        }
    }

    component HomeHistoryRow: T.AbstractButton {
        id: historyRow

        required property int index
        required property var model
        property int visibleCount: 0

        readonly property string trackId: model ? String(model.id || "") : ""
        readonly property string title: model ? String(model.title || "") : ""
        readonly property string artists: model ? String(model.artists || "") : ""
        readonly property string duration: model ? String(model.duration || "") : ""
        readonly property url coverUrl: (model && model.coverUrl) ? model.coverUrl : ""

        readonly property bool isCurrent: trackId.length > 0 && trackId === Backend.nowId
        readonly property bool isTop: index < root.historyColumns
        readonly property bool isBottom: index + root.historyColumns >= visibleCount
        readonly property int outerRadius: root.cardOuterRadius
        readonly property int innerRadius: Math.max(4, Math.round(6 * AppSettings.roundingScale))
        readonly property int morphRadius: Math.max(8, Math.round(16 * AppSettings.roundingScale))
        readonly property int topR: (isCurrent || down) ? morphRadius : (isTop ? outerRadius : innerRadius)
        readonly property int bottomR: (isCurrent || down) ? morphRadius : (isBottom ? outerRadius : innerRadius)
        readonly property int artRadius: Math.max(6, Math.round(10 * AppSettings.roundingScale))

        implicitHeight: 60
        hoverEnabled: true
        focusPolicy: Qt.TabFocus

        onClicked: {
            if (historyRow.isCurrent) {
                Backend.toggle();
            } else {
                Backend.feature({action: "play_history", id: historyRow.trackId});
            }
        }

        background: Rectangle {
            topLeftRadius: historyRow.topR
            topRightRadius: historyRow.topR
            bottomLeftRadius: historyRow.bottomR
            bottomRightRadius: historyRow.bottomR
            color: historyRow.isCurrent
                ? Appearance.colors.secondaryContainer
                : (historyRow.hovered
                    ? Appearance.colors.surfaceContainerHighest
                    : Appearance.colors.surfaceContainerHigh)
            border.width: historyRow.visualFocus ? 2 : 0
            border.color: Appearance.colors.primary

            Behavior on topLeftRadius {
                enabled: !Appearance.performanceMode
                NumberAnimation { duration: Appearance.motion(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.curves.expressiveFastSpatial }
            }
            Behavior on topRightRadius {
                enabled: !Appearance.performanceMode
                NumberAnimation { duration: Appearance.motion(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.curves.expressiveFastSpatial }
            }
            Behavior on bottomLeftRadius {
                enabled: !Appearance.performanceMode
                NumberAnimation { duration: Appearance.motion(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.curves.expressiveFastSpatial }
            }
            Behavior on bottomRightRadius {
                enabled: !Appearance.performanceMode
                NumberAnimation { duration: Appearance.motion(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.curves.expressiveFastSpatial }
            }
            Behavior on color { ElementMoveFastColor {} }
        }

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 12
            scale: historyRow.down ? 0.985 : 1.0

            Behavior on scale {
                enabled: !Appearance.performanceMode
                NumberAnimation {
                    duration: Appearance.motion(180)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            Item {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44

                ArtworkImage {
                    anchors.fill: parent
                    radius: historyRow.artRadius
                    source: historyRow.coverUrl
                    placeholderSymbol: "music_note"
                    fallbackKey: historyRow.title
                }

                Rectangle {
                    anchors.fill: parent
                    radius: historyRow.artRadius
                    color: Qt.rgba(0, 0, 0, 0.44)
                    opacity: (historyRow.hovered || historyRow.isCurrent) ? 1.0 : 0.0

                    Behavior on opacity {
                        enabled: !Appearance.performanceMode
                        NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: (historyRow.isCurrent && Backend.playing) ? "pause" : "play_arrow"
                        iconSize: 22
                        fill: 1
                        color: "white"
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: historyRow.title
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: historyRow.isCurrent ? Font.DemiBold : Font.Medium
                    color: historyRow.isCurrent ? Appearance.colors.onSecondaryContainer : Appearance.colors.onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: historyRow.artists
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: historyRow.isCurrent
                        ? Qt.alpha(Appearance.colors.onSecondaryContainer, 0.78)
                        : Appearance.colors.onSurfaceVariant
                }
            }

            StyledText {
                Layout.alignment: Qt.AlignVCenter
                Layout.rightMargin: 4
                visible: historyRow.duration.length > 0
                text: historyRow.duration
                tabularNumbers: true
                font.pixelSize: 12
                color: historyRow.isCurrent
                    ? Qt.alpha(Appearance.colors.onSecondaryContainer, 0.78)
                    : Appearance.colors.onSurfaceVariant
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    Stickers {
        width: root.width
        height: 240
        key: "home-view"
        count: 5
        minimumSize: 80
        maximumSize: 220
    }

    Column {
        id: column
        x: root.margin
        y: 16
        width: root.innerWidth
        spacing: 32

        TitleText {
            width: parent.width
            text: "Главная"
            font.pixelSize: Appearance.fontSize.huge + 4
            font.weight: Font.Bold
        }

        ModSlotHost {
            layoutMode: "column"
            width: parent.width
            visible: implicitHeight > 0
            slotName: "home.top"
            slotContext: ({ narrow: root.narrow })
        }

        // Hero Moment: Asymmetric Spotlight + Quick Launch Rail
        GridLayout {
            id: heroGrid
            width: parent.width
            columns: root.wideHero ? 2 : 1
            columnSpacing: root.heroGap
            rowSpacing: root.heroGap

            // Left: M3 Expressive Now Playing / Wave Hero Player
            Rectangle {
                id: spotlightCard
                readonly property int innerPad: root.narrow ? 16 : 20
                readonly property int artRadius: Math.max(8, root.heroOuterRadius - innerPad)

                Layout.fillWidth: true
                Layout.preferredWidth: root.leftColumnWidth
                Layout.fillHeight: root.wideHero
                implicitHeight: Math.max(root.wideHero ? 244 : 0, spotlightInner.implicitHeight + innerPad * 2)
                radius: root.heroOuterRadius
                color: Appearance.colors.surfaceContainerHigh
                clip: true

                Image {
                    id: spotlightSource
                    visible: false
                    source: AppSettings.coversEnabled && Backend.hasCover ? Backend.nowCover : ""
                    sourceSize: Qt.size(64, 64)
                    smooth: true
                    asynchronous: true
                }

                // Dynamic ambient artwork tint (M3 Expressive content-based color)
                ShaderEffect {
                    anchors.fill: parent
                    property variant source: spotlightSource
                    property size itemSize: Qt.size(width, height)
                    property real radius: spotlightCard.radius
                    fragmentShader: "qrc:/shaders/artwork_backdrop.frag.qsb"
                    visible: !Appearance.performanceMode && spotlightSource.status === Image.Ready
                    opacity: Appearance.colors.dark ? 0.34 : 0.22
                }

                // Tonal legibility scrim keeping text contrast crisp across any cover art
                Rectangle {
                    anchors.fill: parent
                    radius: spotlightCard.radius
                    visible: !Appearance.performanceMode && spotlightSource.status === Image.Ready
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.alpha(Appearance.colors.surfaceContainerHigh, 0.25) }
                        GradientStop { position: 0.45; color: Qt.alpha(Appearance.colors.surfaceContainerHigh, 0.58) }
                        GradientStop { position: 1.0; color: Qt.alpha(Appearance.colors.surfaceContainerHigh, 0.80) }
                    }
                }

                GridLayout {
                    id: spotlightInner
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: spotlightCard.innerPad
                    anchors.rightMargin: spotlightCard.innerPad
                    columns: root.narrow ? 1 : 2
                    columnSpacing: 24
                    rowSpacing: 16

                    Item {
                        id: spotlightArtBox
                        Layout.preferredWidth: root.narrow ? 128 : 188
                        Layout.preferredHeight: Layout.preferredWidth
                        Layout.alignment: root.narrow ? Qt.AlignLeft : Qt.AlignVCenter
                        scale: spotlightArtTap.pressed && Backend.hasTrack ? 0.97 : 1.0

                        Behavior on scale {
                            enabled: !Appearance.performanceMode
                            NumberAnimation {
                                duration: Appearance.duration(120)
                                easing.type: Easing.OutCubic
                            }
                        }

                        SoftShadow {
                            anchors.fill: parent
                            radius: spotlightCard.artRadius
                            blur: 18
                            offset: Qt.vector2d(0, 6)
                            color: Qt.rgba(0, 0, 0, Appearance.colors.dark ? 0.34 : 0.16)
                        }

                        ArtworkImage {
                            anchors.fill: parent
                            radius: spotlightCard.artRadius
                            source: Backend.hasCover ? Backend.nowCover : ""
                            crossfade: true
                            placeholderSymbol: "music_note"
                            fallbackKey: Backend.nowTitle
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: spotlightCard.artRadius
                            color: Qt.rgba(0, 0, 0, spotlightArtHover.hovered && Backend.hasTrack ? 0.32 : 0)

                            Behavior on color { ElementMoveFastColor {} }

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "open_in_full"
                                iconSize: 28
                                fill: 1
                                color: "white"
                                opacity: spotlightArtHover.hovered && Backend.hasTrack ? 1.0 : 0.0

                                Behavior on opacity {
                                    enabled: !Appearance.performanceMode
                                    NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                                }
                            }
                        }

                        HoverHandler {
                            id: spotlightArtHover
                            cursorShape: Backend.hasTrack ? Qt.PointingHandCursor : Qt.ArrowCursor
                        }
                        TapHandler {
                            id: spotlightArtTap
                            enabled: Backend.hasTrack
                            onTapped: UiState.openImmersive()
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 8

                        TitleText {
                            Layout.fillWidth: true
                            text: Backend.hasTrack ? Backend.nowTitle : "Готово к прослушиванию"
                            animateChange: true
                            changeDistanceY: 6
                            font.pixelSize: root.narrow ? 22 : 28
                            font.weight: Font.Bold
                            maximumLineCount: 1
                            elide: Text.ElideRight
                            font.underline: titleHover.hovered && Backend.hasTrack && Backend.nowHasAlbum

                            HoverHandler {
                                id: titleHover
                                cursorShape: Backend.hasTrack && Backend.nowHasAlbum ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                            TapHandler {
                                enabled: Backend.hasTrack && Backend.nowHasAlbum
                                onTapped: Backend.openNowAlbum()
                            }
                        }

                        ArtistLinks {
                            Layout.fillWidth: true
                            links: Backend.hasTrack ? Backend.nowArtistLinks : []
                            fallbackText: Backend.hasTrack ? Backend.nowArtists : "Запустите Мою волну или выберите подборку ниже"
                            clickable: Backend.hasTrack
                            fallbackClickable: Backend.nowHasArtist
                            font.pixelSize: 15
                            color: Appearance.colors.onSurfaceVariant
                        }

                        // Built-in M3 Expressive Wavy SeekBar + tabular timings
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 6
                            spacing: 2
                            visible: Backend.hasTrack

                            SeekBar {
                                id: spotlightSeek
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                restThickness: 4
                                expandedThickness: 6
                            }

                            RowLayout {
                                Layout.fillWidth: true

                                StyledText {
                                    text: Format.playbackTime(spotlightSeek.displayPositionMs)
                                    tabularNumbers: true
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Appearance.colors.onSurfaceVariant
                                }

                                Item { Layout.fillWidth: true }

                                StyledText {
                                    text: Format.playbackTime(spotlightSeek.durationMs)
                                    tabularNumbers: true
                                    font.pixelSize: 12
                                    font.weight: Font.Medium
                                    color: Appearance.colors.onSurfaceVariant
                                }
                            }
                        }

                        // M3 Expressive Media Control Group (size & tonal hierarchy)
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: Backend.hasTrack ? 4 : 12
                            spacing: 10

                            TransportButton {
                                visible: Backend.hasTrack
                                variant: IconButton.Tonal
                                symbol: "skip_previous"
                                size: 44
                                iconSize: 22
                                alwaysFilled: true
                                effect: TransportButton.NudgeLeft
                                hoverShape: "arrow"
                                hoverAngle: -90
                                tooltip: "Предыдущий трек"
                                onClicked: Backend.prev()
                            }

                            PlayButton {
                                size: 56
                                iconSize: 28
                                playing: Backend.playing
                                color: Appearance.colors.primary
                                hoverColor: Appearance.colors.primaryHover
                                iconColor: Appearance.colors.onPrimary
                                tooltip: Backend.hasTrack ? (Backend.playing ? "Пауза" : "Играть") : "Запустить Мою волну"
                                onClicked: {
                                    if (Backend.hasTrack) Backend.toggle();
                                    else Backend.startWave();
                                }
                            }

                            TransportButton {
                                visible: Backend.hasTrack
                                variant: IconButton.Tonal
                                symbol: "skip_next"
                                size: 44
                                iconSize: 22
                                alwaysFilled: true
                                effect: TransportButton.NudgeRight
                                hoverShape: "arrow"
                                hoverAngle: 90
                                tooltip: "Следующий трек"
                                onClicked: Backend.next()
                            }

                            Item {
                                visible: Backend.hasTrack
                                Layout.preferredWidth: 4
                            }

                            IconButton {
                                visible: Backend.hasTrack
                                variant: IconButton.Tonal
                                symbol: "favorite"
                                toggled: Backend.nowLiked
                                fillWhenToggled: true
                                burst: Backend.nowLiked ? "" : "hearts"
                                size: 44
                                iconSize: 20
                                tooltip: Backend.nowLiked ? "Убрать из Мне нравится" : "Мне нравится"
                                onClicked: Backend.toggleNowLike()
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // Right (or below on narrow screens): Quick Launch Tiles
            GridLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: root.rightColumnWidth
                Layout.fillHeight: root.wideHero
                columns: root.wideHero ? 1 : (root.narrow ? 1 : 3)
                columnSpacing: 12
                rowSpacing: 12

                HomeQuickTile {
                    Layout.fillWidth: true
                    Layout.fillHeight: root.wideHero
                    title: "Моя волна"
                    subtitle: "Бесконечный поток по вашему вкусу"
                    symbol: "my_wave"
                    iconShape: "cookie9"
                    badgeColor: Appearance.colors.primaryContainer
                    badgeIconColor: Appearance.colors.onPrimaryContainer
                    onClicked: Backend.startWave()
                }

                HomeQuickTile {
                    Layout.fillWidth: true
                    Layout.fillHeight: root.wideHero
                    title: "Мне нравится"
                    subtitle: "Любимые треки в одном месте"
                    symbol: "favorite"
                    iconShape: "heart"
                    keepsShape: true
                    badgeColor: Appearance.colors.tertiaryContainer
                    badgeIconColor: Appearance.colors.onTertiaryContainer
                    onClicked: Backend.loadLikes()
                }

                HomeQuickTile {
                    Layout.fillWidth: true
                    Layout.fillHeight: root.wideHero
                    title: "Чарт"
                    subtitle: "Популярные треки прямо сейчас"
                    symbol: "trending_up"
                    iconShape: "sunny"
                    badgeColor: Appearance.colors.secondaryContainer
                    badgeIconColor: Appearance.colors.onSecondaryContainer
                    onClicked: Backend.feature({action: "open_chart"})
                }
            }
        }

        // 1. User Playlists Compact Grid (M3 Expressive shape-morphing tiles)
        Column {
            width: parent.width
            visible: root.hasUserPlaylists
            spacing: 16

            SectionHeader {
                width: parent.width
                title: "Ваши плейлисты"
                symbol: "queue_music"
                iconShape: "clover4"
                showsSeeAll: true
                onSeeAll: Backend.loadPlaylists()
            }

            GridLayout {
                id: userPlaylistsGrid
                width: parent.width
                columns: root.innerWidth >= 1020 ? 4 : (root.innerWidth >= 680 ? 3 : (root.innerWidth >= 420 ? 2 : 1))
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: root.userPlaylistCards
                    delegate: HomePlaylistTile {
                        required property var modelData
                        cardData: modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: Math.floor((userPlaylistsGrid.width - (userPlaylistsGrid.columns - 1) * 12) / userPlaylistsGrid.columns)
                    }
                }
            }
        }

        // 2. Full-Width Single-Row Tabbed Showcase Carousel
        Column {
            width: parent.width
            visible: root.hasShowcase
            spacing: 14

            SectionHeader {
                width: parent.width
                title: "Подборки и новинки"
                symbol: "auto_awesome"
                iconShape: "sunny"
                showsSeeAll: root.currentShowcaseTab ? root.currentShowcaseTab.showsSeeAll : false
                onSeeAll: {
                    if (!root.currentShowcaseTab) return;
                    if (root.currentShowcaseTab.seeAllAction === "albums") {
                        Backend.loadAlbums();
                    } else if (root.currentShowcaseTab.seeAllAction === "playlists") {
                        Backend.loadPlaylists();
                    }
                }
            }

            RowLayout {
                width: parent.width
                visible: root.showcaseTabs.length > 1 || showcaseShelf.contentWidth > showcaseShelf.width + 4
                spacing: 12

                SegmentedControl {
                    visible: root.showcaseTabs.length > 1
                    wrap: true
                    maxWidth: Math.max(200, root.innerWidth - 96)
                    segments: root.showcaseSegments
                    currentIndex: root.activeShowcaseTab
                    onActivated: index => {
                        root.selectShowcaseTab(index);
                        showcaseShelf.contentX = 0;
                    }
                }

                Item { Layout.fillWidth: true }

                Row {
                    spacing: 6
                    visible: showcaseShelf.contentWidth > showcaseShelf.width + 4

                    IconButton {
                        variant: IconButton.Tonal
                        size: 36
                        iconSize: 18
                        symbol: "chevron_left"
                        enabled: !showcaseShelf.atXBeginning
                        tooltip: "Назад"
                        onClicked: showcaseShelf.scrollBy(-1)
                    }

                    IconButton {
                        variant: IconButton.Tonal
                        size: 36
                        iconSize: 18
                        symbol: "chevron_right"
                        enabled: !showcaseShelf.atXEnd
                        tooltip: "Вперёд"
                        onClicked: showcaseShelf.scrollBy(1)
                    }
                }
            }

            ListView {
                id: showcaseShelf
                readonly property real cardWidth: root.narrow ? 156 : 188
                property real maxCardHeight: cardWidth + 56

                function updateMaxCardHeight() {
                    let m = 0;
                    const kids = contentItem ? contentItem.children : [];
                    for (let i = 0; i < kids.length; ++i) {
                        const c = kids[i];
                        if (c && c.visible && c.implicitHeight > 0) {
                            m = Math.max(m, c.implicitHeight);
                        }
                    }
                    if (m > 0 && Math.abs(m - maxCardHeight) > 0.5) {
                        maxCardHeight = m;
                    }
                }

                function scrollBy(dir) {
                    const step = Math.max(cardWidth + spacing, Math.floor(width * 0.75));
                    const maxX = Math.max(0, contentWidth - width);
                    const targetX = Math.max(0, Math.min(maxX, contentX + dir * step));
                    if (Appearance.performanceMode) {
                        contentX = targetX;
                        return;
                    }
                    shelfScrollAnim.stop();
                    shelfScrollAnim.from = contentX;
                    shelfScrollAnim.to = targetX;
                    shelfScrollAnim.start();
                }

                width: parent.width
                height: Math.ceil(maxCardHeight)
                orientation: ListView.Horizontal
                spacing: 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                model: root.currentShowcaseItems
                onCountChanged: Qt.callLater(updateMaxCardHeight)
                onModelChanged: Qt.callLater(updateMaxCardHeight)
                onCardWidthChanged: Qt.callLater(updateMaxCardHeight)

                NumberAnimation {
                    id: shelfScrollAnim
                    target: showcaseShelf
                    property: "contentX"
                    duration: Appearance.motion(340)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveDefaultSpatial
                }

                delegate: CardItem {
                    required property var modelData
                    cardIndex: modelData.cardIndex
                    cardData: modelData
                    calmHover: true
                    width: showcaseShelf.cardWidth
                    onImplicitHeightChanged: Qt.callLater(showcaseShelf.updateMaxCardHeight)
                    Component.onCompleted: Qt.callLater(showcaseShelf.updateMaxCardHeight)
                }
            }
        }

        // 3. Recently Played (M3 Expressive Segmented List)
        Column {
            width: parent.width
            visible: Backend.history.count > 0
            spacing: 14

            SectionHeader {
                width: parent.width
                title: "Недавно прослушано"
                symbol: "history"
                iconShape: "cookie9"
                showsSeeAll: Backend.history.count > 0
                seeAllText: "Очистить"
                seeAllSymbol: "delete_sweep"
                onSeeAll: clearHistory.open()
            }

            GridLayout {
                id: historyGrid
                width: parent.width
                columns: root.historyColumns
                columnSpacing: 12
                rowSpacing: 4

                Repeater {
                    model: Backend.history
                    delegate: HomeHistoryRow {
                        visibleCount: Math.min(Backend.history.count, root.historyVisibleLimit)
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: Math.floor((historyGrid.width - (root.historyColumns - 1) * 12) / root.historyColumns)
                        visible: index < root.historyVisibleLimit
                    }
                }
            }

            RowLayout {
                width: parent.width
                visible: Backend.history.count > root.historyCollapsedLimit

                Item { Layout.fillWidth: true }

                TextButton {
                    variant: TextButton.Tonal
                    text: root.historyExpanded
                        ? "Свернуть"
                        : ("Показать ещё " + Math.min(root.historyExpandedLimit - root.historyCollapsedLimit, Backend.history.count - root.historyCollapsedLimit))
                    symbol: root.historyExpanded ? "expand_less" : "expand_more"
                    onClicked: root.historyExpanded = !root.historyExpanded
                }

                Item { Layout.fillWidth: true }
            }
        }

        ModSlotHost {
            layoutMode: "column"
            width: parent.width
            visible: implicitHeight > 0
            slotName: "home.sections"
            slotContext: ({ narrow: root.narrow })
        }

        EmptyState {
            width: parent.width
            height: 180
            visible: Backend.cards.count === 0
            symbol: "auto_awesome"
            title: "Подборки появятся здесь"
            description: "Музыка, плейлисты и альбомы из вашей библиотеки"
        }
    }

    StyledDialog {
        id: clearHistory
        headline: "Очистить историю?"
        symbol: "delete_sweep"
        iconShape: "clover4"
        body: "Список недавно прослушанных треков на главной странице будет очищен."
        buttons: [
            TextButton {
                text: "Отмена"
                variant: TextButton.Text
                onClicked: clearHistory.close()
            },
            TextButton {
                text: "Очистить"
                variant: TextButton.Filled
                onClicked: {
                    Backend.feature({action: "clear_history"});
                    root.historyExpanded = false;
                    clearHistory.accept();
                }
            }
        ]
    }
}
