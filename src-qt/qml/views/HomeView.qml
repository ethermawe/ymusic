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
    readonly property int heroLeftWidth: wideHero
        ? Math.round((innerWidth - heroGap) * 0.58)
        : innerWidth
    readonly property int heroRightWidth: wideHero
        ? Math.max(300, innerWidth - heroGap - heroLeftWidth)
        : innerWidth

    // M3 Expressive corner tokens scaled by user roundingScale
    readonly property int heroOuterRadius: Math.max(0, Math.round(32 * AppSettings.roundingScale))
    readonly property int bentoRadius: Math.max(0, Math.round(24 * AppSettings.roundingScale))
    readonly property int cardOuterRadius: Math.max(0, Math.round(20 * AppSettings.roundingScale))

    readonly property var personalCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("personal") : []
    readonly property var newReleaseCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("new_releases") : []
    readonly property var newPlaylistCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("new_playlists") : []
    readonly property var userPlaylistCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("user_playlists") : []
    readonly property var userAlbumCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("user_albums") : []
    readonly property var uncategorizedCards: Backend.cards.revision >= 0 ? Backend.cards.cardsForSection("") : []

    readonly property Segment segReleases: Segment { text: "Новые релизы"; symbol: "new_releases" }
    readonly property Segment segNewPlaylists: Segment { text: "Новые плейлисты"; symbol: "library_music" }
    readonly property Segment segAlbums: Segment { text: "Альбомы"; symbol: "album" }
    readonly property Segment segUncategorized: Segment { text: "Коллекция"; symbol: "library_music" }

    property string activeShowcaseKey: "new_releases"
    property int activeShowcaseTab: 0
    property var showcaseTabs: []
    property list<Segment> showcaseSegments
    readonly property var currentShowcaseTab: (activeShowcaseTab >= 0 && activeShowcaseTab < showcaseTabs.length)
        ? showcaseTabs[activeShowcaseTab] : null
    readonly property var currentShowcaseItems: currentShowcaseTab ? currentShowcaseTab.items : []
    readonly property bool hasPersonal: personalCards.length > 0
    readonly property bool hasShowcase: showcaseTabs.length > 0
    readonly property bool hasUserPlaylists: userPlaylistCards.length > 0

    property bool historyExpanded: false
    readonly property int historyColumns: innerWidth >= 780 ? 2 : 1
    readonly property int historyCollapsedLimit: historyColumns === 1 ? 4 : 6
    readonly property int historyExpandedLimit: historyColumns === 1 ? 10 : 16
    readonly property int historyVisibleLimit: historyExpanded ? historyExpandedLimit : historyCollapsedLimit

    function rebuildShowcaseTabs() {
        const tabs = [];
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

    component HomeBentoTile: T.AbstractButton {
        id: bentoTile

        property string title: ""
        property string symbol: "music_note"
        property string iconShape: "cookie9"
        property bool keepsShape: false
        property color tileColor: Appearance.colors.secondaryContainer
        property color contentColor: Appearance.colors.onSecondaryContainer

        readonly property int pressRadius: Math.max(10, Math.round(14 * AppSettings.roundingScale))
        readonly property int currentRadius: down ? pressRadius : root.bentoRadius

        implicitHeight: 124
        hoverEnabled: true
        focusPolicy: Qt.TabFocus

        background: Rectangle {
            radius: bentoTile.currentRadius
            color: bentoTile.tileColor
            border.width: bentoTile.visualFocus ? 2 : 0
            border.color: Appearance.colors.primary
            clip: true

            Behavior on radius {
                enabled: !Appearance.performanceMode
                NumberAnimation {
                    duration: Appearance.motion(220)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Qt.alpha(bentoTile.contentColor, bentoTile.hovered ? 0.08 : 0)

                Behavior on color { ElementMoveFastColor {} }
            }
        }

        contentItem: ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: 6
            scale: bentoTile.down ? 0.985 : 1.0

            Behavior on scale {
                enabled: !Appearance.performanceMode
                NumberAnimation {
                    duration: Appearance.motion(180)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            RowLayout {
                Layout.fillWidth: true

                ShapeIcon {
                    size: 44
                    iconSize: 22
                    shape: bentoTile.iconShape
                    keepsShape: bentoTile.keepsShape
                    symbol: bentoTile.symbol
                    color: Appearance.colors.secondaryContainer
                    iconColor: Appearance.colors.onSecondaryContainer
                    hovered: bentoTile.hovered
                }

                Item { Layout.fillWidth: true }

                MaterialSymbol {
                    text: "arrow_forward"
                    iconSize: 18
                    color: bentoTile.contentColor
                    opacity: bentoTile.hovered ? 1.0 : 0.55

                    Behavior on opacity {
                        enabled: !Appearance.performanceMode
                        NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            StyledText {
                Layout.fillWidth: true
                text: bentoTile.title
                elide: Text.ElideRight
                font.pixelSize: bentoTile.width < 172 ? 15 : 18
                font.weight: Font.DemiBold
                color: bentoTile.contentColor
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    component HomeMixCard: T.AbstractButton {
        id: mixCard

        required property var cardData
        readonly property int effectiveCardIndex: (cardData?.cardIndex !== undefined && cardData?.cardIndex !== null)
            ? Number(cardData.cardIndex) : -1
        readonly property url artworkUrl: (cardData?.hasCover ?? false) ? (cardData?.coverUrl ?? "") : ""
        readonly property string title: cardData?.title ?? ""
        readonly property string subtitle: cardData?.subtitle ?? ""
        readonly property bool isPlaylist: (cardData?.kind ?? "") === "playlist"
        readonly property bool isPinned: cardData?.pinned ?? false

        readonly property int restRadius: Math.max(10, Math.round(22 * AppSettings.roundingScale))
        readonly property int pressRadius: Math.max(10, Math.round(14 * AppSettings.roundingScale))
        readonly property int artRadius: Math.max(6, restRadius - 10)

        implicitHeight: 104
        hoverEnabled: true
        focusPolicy: Qt.TabFocus

        onClicked: Backend.openCard(mixCard.effectiveCardIndex)
        onReleased: {
            if (hovered) {
                UiState.launchHero(mixArt, mixCard.artworkUrl, false);
            }
        }

        background: Rectangle {
            radius: mixCard.down ? mixCard.pressRadius : mixCard.restRadius
            color: mixCard.hovered
                ? Appearance.colors.surfaceContainerHighest
                : Appearance.colors.surfaceContainerHigh
            border.width: mixCard.visualFocus ? 2 : 0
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
            anchors.margins: 10
            spacing: 14
            scale: mixCard.down ? 0.985 : 1.0

            Behavior on scale {
                enabled: !Appearance.performanceMode
                NumberAnimation {
                    duration: Appearance.motion(180)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            Item {
                Layout.preferredWidth: 84
                Layout.preferredHeight: 84

                SoftShadow {
                    anchors.fill: parent
                    radius: mixCard.artRadius
                    blur: 10
                    offset: Qt.vector2d(0, 3)
                    color: Qt.rgba(0, 0, 0, Appearance.colors.dark ? 0.24 : 0.12)
                }

                ArtworkImage {
                    id: mixArt
                    anchors.fill: parent
                    radius: mixCard.artRadius
                    source: mixCard.artworkUrl
                    placeholderSymbol: "auto_awesome"
                    fallbackKey: mixCard.title
                }

                Rectangle {
                    anchors.fill: parent
                    radius: mixCard.artRadius
                    color: Qt.rgba(0, 0, 0, 0.38)
                    opacity: mixCard.hovered ? 1.0 : 0.0

                    Behavior on opacity {
                        enabled: !Appearance.performanceMode
                        NumberAnimation { duration: Appearance.duration(150); easing.type: Easing.OutCubic }
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "play_arrow"
                        iconSize: 24
                        fill: 1
                        color: "white"
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                StyledText {
                    Layout.fillWidth: true
                    text: mixCard.title
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: Appearance.colors.onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: mixCard.subtitle
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: Appearance.colors.onSurfaceVariant
                }
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                visible: mixCard.isPlaylist && (mixCard.hovered || mixCard.isPinned)
                variant: IconButton.Standard
                symbol: "push_pin"
                toggled: mixCard.isPinned
                size: 32
                iconSize: 16
                tooltip: mixCard.isPinned ? qsTr("Открепить плейлист") : qsTr("Закрепить в сайдбаре")
                onClicked: Backend.feature({action: "toggle_pin_playlist", card_index: mixCard.effectiveCardIndex})
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: if (mixCard.isPlaylist) mixPinMenu.popup()
        }

        StyledMenu {
            id: mixPinMenu
            StyledMenuItem {
                symbol: "push_pin"
                text: mixCard.isPinned ? qsTr("Открепить из сайдбара") : qsTr("Закрепить в сайдбаре")
                onTriggered: Backend.feature({action: "toggle_pin_playlist", card_index: mixCard.effectiveCardIndex})
            }
        }
    }

    component HomeCardShelf: Item {
        id: shelfRoot

        property var items: []
        property real gap: 16
        property real bleed: 10
        property real minCardWidth: root.narrow ? 148 : 196
        property real maxCardWidth: root.narrow ? 196 : 236

        readonly property int itemCount: items ? items.length : 0
        readonly property int visibleCols: Math.max(2, Math.min(Math.max(2, itemCount), Math.floor((width + gap) / (minCardWidth + gap))))
        readonly property real cardWidth: Math.min(maxCardWidth, Math.max(132, Math.floor((width - (visibleCols - 1) * gap) / visibleCols)))
        readonly property bool canScroll: shelfList.contentWidth > shelfList.width + 4
        readonly property bool atBeginning: shelfList.atXBeginning
        readonly property bool atEnd: shelfList.atXEnd

        property real maxCardHeight: cardWidth + 56

        implicitHeight: shelfList.height
        onCardWidthChanged: Qt.callLater(shelfList.updateMaxCardHeight)

        function resetScroll() {
            shelfScrollAnim.stop();
            shelfList.contentX = shelfList.originX;
        }

        function scrollBy(dir) {
            const step = Math.max(shelfRoot.cardWidth + shelfRoot.gap, Math.floor(shelfRoot.width * 0.75));
            const minX = shelfList.originX;
            const maxX = Math.max(minX, minX + shelfList.contentWidth - shelfList.width);
            const targetX = Math.max(minX, Math.min(maxX, shelfList.contentX + dir * step));
            if (Appearance.performanceMode) {
                shelfList.contentX = targetX;
                return;
            }
            shelfScrollAnim.stop();
            shelfScrollAnim.from = shelfList.contentX;
            shelfScrollAnim.to = targetX;
            shelfScrollAnim.start();
        }

        function playArrive() {
            if (!Appearance.performanceMode) {
                shelfArriveAnim.restart();
            }
        }

        ParallelAnimation {
            id: shelfArriveAnim

            NumberAnimation {
                target: shelfList
                property: "opacity"
                from: 0.45
                to: 1.0
                duration: Appearance.duration(180)
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: shelfList
                property: "y"
                from: (Appearance.performanceMode || Appearance.reduceMotion) ? 0 : 8
                to: 0
                duration: Appearance.motion(260)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curves.expressiveFastSpatial
            }
        }

        ListView {
            id: shelfList

            function updateMaxCardHeight() {
                let m = 0;
                const kids = contentItem ? contentItem.children : [];
                for (let i = 0; i < kids.length; ++i) {
                    const c = kids[i];
                    const card = (c && c.children && c.children.length > 0) ? c.children[0] : c;
                    if (card && card.visible && card.implicitHeight > 0) {
                        m = Math.max(m, card.implicitHeight);
                    }
                }
                if (m > 0 && Math.abs(m - shelfRoot.maxCardHeight) > 0.5) {
                    shelfRoot.maxCardHeight = m;
                }
            }

            x: -shelfRoot.bleed
            width: shelfRoot.width + shelfRoot.bleed * 2
            height: Math.ceil(shelfRoot.maxCardHeight) + 24
            leftMargin: shelfRoot.bleed
            rightMargin: shelfRoot.bleed
            orientation: ListView.Horizontal
            spacing: shelfRoot.gap
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: true
            model: shelfRoot.items

            onCountChanged: Qt.callLater(updateMaxCardHeight)
            onModelChanged: Qt.callLater(updateMaxCardHeight)
            onWidthChanged: Qt.callLater(updateMaxCardHeight)

            NumberAnimation {
                id: shelfScrollAnim
                target: shelfList
                property: "contentX"
                duration: Appearance.motion(340)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.curves.expressiveDefaultSpatial
            }

            delegate: Item {
                id: shelfSlot
                required property var modelData
                width: shelfRoot.cardWidth
                height: shelfList.height

                CardItem {
                    y: 12
                    width: shelfSlot.width
                    cardIndex: shelfSlot.modelData.cardIndex
                    cardData: shelfSlot.modelData
                    onImplicitHeightChanged: Qt.callLater(shelfList.updateMaxCardHeight)
                    Component.onCompleted: Qt.callLater(shelfList.updateMaxCardHeight)
                }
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

        // Band 1: Asymmetric Hero Bento (Spotlight Player + Expressive Wave & Tonal Tiles)
        GridLayout {
            id: heroGrid
            width: parent.width
            columns: root.wideHero ? 2 : 1
            columnSpacing: root.heroGap
            rowSpacing: root.heroGap

            // Left: M3 Expressive Now Playing Hero Player
            Rectangle {
                id: spotlightCard
                readonly property int innerPad: root.narrow ? 16 : 24
                readonly property int artRadius: Math.round(16 * AppSettings.roundingScale)
                readonly property bool showRecord: Backend.hasTrack && !AppSettings.noShapes
                    && !Appearance.performanceMode && root.heroLeftWidth >= 640 && !root.narrow

                Layout.fillWidth: true
                Layout.preferredWidth: root.heroLeftWidth
                Layout.fillHeight: root.wideHero
                implicitHeight: Math.max(root.wideHero ? 268 : 0, spotlightInner.implicitHeight + innerPad * 2)
                radius: root.heroOuterRadius
                color: Appearance.colors.surfaceContainerHigh
                clip: true

                Image {
                    id: spotlightSource
                    width: 32
                    height: 32
                    source: AppSettings.coversEnabled && Backend.hasCover ? Backend.nowCover : ""
                    sourceSize: Qt.size(32, 32)
                    smooth: true
                    asynchronous: true
                }

                ShaderEffectSource {
                    id: spotlightTex
                    width: 32
                    height: 32
                    sourceItem: spotlightSource
                    hideSource: true
                    visible: false
                    smooth: true
                    live: !Appearance.performanceMode && root.visible && spotlightSource.status === Image.Ready
                }

                // Horizontal blur pass so artwork_backdrop's vertical blur does not leave vertical stripes
                ShaderEffect {
                    id: spotlightHoriz
                    width: 32
                    height: 32
                    visible: !Appearance.performanceMode && spotlightSource.status === Image.Ready
                    property variant source: spotlightTex
                    property vector2d texelStep: Qt.vector2d(1.0 / 32.0, 0.0)
                    property real sigma: 4.5
                    fragmentShader: "qrc:/shaders/backdrop_blur.frag.qsb"
                }

                ShaderEffectSource {
                    id: spotlightHorizTex
                    width: 32
                    height: 32
                    sourceItem: spotlightHoriz
                    hideSource: true
                    visible: false
                    smooth: true
                    textureSize: Qt.size(32, 32)
                    live: !Appearance.performanceMode && root.visible && spotlightSource.status === Image.Ready
                }

                // Dynamic ambient artwork tint (M3 Expressive content-based color)
                ShaderEffect {
                    anchors.fill: parent
                    property variant source: spotlightHorizTex
                    property size itemSize: Qt.size(width, height)
                    property real radius: spotlightCard.radius
                    fragmentShader: "qrc:/shaders/artwork_backdrop.frag.qsb"
                    visible: !Appearance.performanceMode && spotlightSource.status === Image.Ready
                    opacity: Appearance.colors.dark ? 0.40 : 0.24
                }

                // Tonal legibility scrim keeping text contrast crisp across any cover art
                Rectangle {
                    anchors.fill: parent
                    radius: spotlightCard.radius
                    visible: !Appearance.performanceMode && spotlightSource.status === Image.Ready
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.alpha(Appearance.colors.surfaceContainerHigh, 0.22) }
                        GradientStop { position: 0.45; color: Qt.alpha(Appearance.colors.surfaceContainerHigh, 0.56) }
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
                    columnSpacing: 28
                    rowSpacing: 16

                    Item {
                        id: spotlightArtBox
                        Layout.preferredWidth: root.narrow ? 148 : (root.heroLeftWidth >= 740 ? 220 : 184)
                        Layout.rightMargin: spotlightCard.showRecord ? 68 : 0
                        Layout.preferredHeight: Layout.preferredWidth
                        Layout.alignment: root.narrow ? Qt.AlignLeft : Qt.AlignVCenter
                        scale: spotlightArtTap.pressed && Backend.hasTrack ? 0.97 : 1.0

                        Behavior on scale {
                            enabled: !Appearance.performanceMode
                            NumberAnimation {
                                duration: Appearance.motion(180)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                            }
                        }

                        // The sleeve stays put while the record slides out on hover.
                        Canvas {
                            visible: spotlightCard.showRecord
                            width: parent.width - 8
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            x: spotlightArtHover.hovered ? 84 : 68
                            Behavior on x {
                                enabled: !Appearance.reduceMotion && !Appearance.performanceMode
                                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
                            }
                            onPaint: {
                                const ctx = getContext("2d");
                                const r = width / 2;
                                ctx.reset();
                                ctx.translate(r, r);
                                ctx.beginPath();
                                ctx.arc(0, 0, r, 0, Math.PI * 2);
                                ctx.fillStyle = "#101014";
                                ctx.fill();
                                ctx.clip();
                                for (let i = 0; i < 2; ++i) {
                                    ctx.rotate(i ? 1.15 : -0.6);
                                    const light = ctx.createLinearGradient(0, -24, 0, 24);
                                    light.addColorStop(0, "transparent");
                                    light.addColorStop(0.5, "rgba(211,218,255,0.16)");
                                    light.addColorStop(1, "transparent");
                                    ctx.fillStyle = light;
                                    ctx.fillRect(-r, -24, 2 * r, 48);
                                }
                                for (let j = 0; j < 22; ++j) {
                                    ctx.beginPath();
                                    ctx.arc(0, 0, r - 2 - j * 2.5, 0, Math.PI * 2);
                                    ctx.strokeStyle = j % 6 === 0 ? "#45454e" : "#27272e";
                                    ctx.lineWidth = 0.75;
                                    ctx.stroke();
                                }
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
                            text: Backend.hasTrack ? Backend.nowTitle : "Выберите музыку"
                            animateChange: true
                            changeDistanceY: 6
                            font.pixelSize: root.narrow ? 24 : (root.heroLeftWidth >= 740 ? 36 : 28)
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
                            font.pixelSize: 16
                            color: Appearance.colors.onSurfaceVariant
                        }

                        // Built-in M3 Expressive Wavy SeekBar + tabular timings
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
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
                            Layout.topMargin: Backend.hasTrack ? 2 : 10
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
                                tooltip: Backend.nowLiked ? "Убрать из «Мне нравится»" : "Мне нравится"
                                onClicked: Backend.toggleNowLike()
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // Right: Hero Bento (Expressive "Моя волна" Card + 2 Side-by-Side Tonal Tiles)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: root.heroRightWidth
                Layout.fillHeight: root.wideHero
                spacing: 12

                T.AbstractButton {
                    id: waveCard

                    readonly property int pressRadius: Math.max(12, Math.round(16 * AppSettings.roundingScale))

                    Layout.fillWidth: true
                    Layout.fillHeight: root.wideHero
                    implicitHeight: 144
                    hoverEnabled: true
                    focusPolicy: Qt.TabFocus
                    onClicked: Backend.startWave()

                    background: Rectangle {
                        radius: waveCard.down ? waveCard.pressRadius : root.bentoRadius
                        color: Appearance.colors.primaryContainer
                        border.width: waveCard.visualFocus ? 2 : 0
                        border.color: Appearance.colors.primary
                        clip: true

                        Behavior on radius {
                            enabled: !Appearance.performanceMode
                            NumberAnimation {
                                duration: Appearance.motion(220)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                            }
                        }

                        Canvas {
                            anchors.right: parent.right
                            anchors.rightMargin: 24
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(440, Math.max(0, parent.width - 236))
                            height: parent.height - 16
                            visible: width >= 96 && !AppSettings.noShapes
                            readonly property color ink: Appearance.colors.onPrimaryContainer
                            onInkChanged: requestPaint()
                            onVisibleChanged: if (visible) requestPaint()
                            onPaint: {
                                const ctx = getContext("2d");
                                ctx.reset();
                                ctx.strokeStyle = ink;
                                ctx.lineWidth = 1.5;
                                ctx.lineCap = "round";
                                for (let i = 0; i < 18; ++i) {
                                    const t = i / 17;
                                    ctx.globalAlpha = 0.16 + 0.34 * t;
                                    ctx.beginPath();
                                    ctx.moveTo(0, height * 0.5);
                                    ctx.bezierCurveTo(width * 0.24, height * (0.5 + t * 0.85),
                                                      width * 0.26, height * (-0.44 + t * 0.84),
                                                      width * 0.54, height * (0.32 + 0.36 * t));
                                    ctx.bezierCurveTo(width * 0.76, height * (1.44 - t * 0.84),
                                                      width * 0.84, height * (0.5 - t * 0.85),
                                                      width, height * 0.5);
                                    ctx.stroke();
                                }
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: Qt.alpha(Appearance.colors.onPrimaryContainer, waveCard.hovered ? 0.06 : 0)

                            Behavior on color { ElementMoveFastColor {} }
                        }
                    }

                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.margins: 20
                        spacing: 16
                        scale: waveCard.down ? 0.985 : 1.0

                        Behavior on scale {
                            enabled: !Appearance.performanceMode
                            NumberAnimation {
                                duration: Appearance.motion(180)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4

                            TitleText {
                                Layout.fillWidth: true
                                text: "Моя волна"
                                font.pixelSize: waveCard.width >= 440 ? 28 : 22
                                font.weight: Font.Bold
                                color: Appearance.colors.onPrimaryContainer
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: "Музыка по вашему вкусу"
                                font.pixelSize: 13
                                color: Qt.alpha(Appearance.colors.onPrimaryContainer, 0.80)
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 48
                            Layout.alignment: Qt.AlignVCenter
                            radius: 24
                            color: Appearance.colors.primary
                            scale: waveCard.hovered ? 1.06 : 1.0

                            Behavior on scale {
                                enabled: !Appearance.performanceMode
                                NumberAnimation {
                                    duration: Appearance.motion(200)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                                }
                            }

                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "play_arrow"
                                fill: 1
                                iconSize: 28
                                color: Appearance.colors.onPrimary
                            }
                        }
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    HomeBentoTile {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 1
                        title: "Мне нравится"
                        symbol: "favorite"
                        iconShape: "heart"
                        keepsShape: true
                        tileColor: Appearance.colors.surfaceContainerHigh
                        contentColor: Appearance.colors.onSurface
                        onClicked: Backend.loadLikes()
                    }

                    HomeBentoTile {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: 1
                        title: "Чарт"
                        symbol: "trending_up"
                        iconShape: "sunny"
                        tileColor: Appearance.colors.surfaceContainerHigh
                        contentColor: Appearance.colors.onSurface
                        onClicked: Backend.feature({action: "open_chart"})
                    }
                }
            }
        }

        // Band 2: Editorial Personal Mix Cards ("Подборки для вас")
        Column {
            width: parent.width
            visible: root.hasPersonal
            spacing: 14

            SectionHeader {
                width: parent.width
                title: "Подборки для вас"
                showDivider: false
            }

            GridLayout {
                id: personalGrid
                width: parent.width
                columns: Math.max(1, Math.min(root.personalCards.length, root.innerWidth >= 1040 ? 4 : (root.innerWidth >= 600 ? 2 : 1)))
                columnSpacing: 12
                rowSpacing: 12

                Repeater {
                    model: root.personalCards
                    delegate: HomeMixCard {
                        required property var modelData
                        cardData: modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.preferredWidth: Math.floor((personalGrid.width - (personalGrid.columns - 1) * 12) / personalGrid.columns)
                    }
                }
            }
        }

        // Band 3: User Playlists Expressive Card Shelf
        Column {
            width: parent.width
            visible: root.hasUserPlaylists
            spacing: 6

            RowLayout {
                width: parent.width
                spacing: 8

                SectionHeader {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    title: "Ваши плейлисты"
                    showDivider: false
                    showsSeeAll: true
                    onSeeAll: Backend.loadPlaylists()
                }

                Row {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6
                    visible: playlistsShelf.canScroll

                    IconButton {
                        variant: IconButton.Tonal
                        size: 34
                        iconSize: 18
                        symbol: "chevron_left"
                        enabled: !playlistsShelf.atBeginning
                        tooltip: "Назад"
                        onClicked: playlistsShelf.scrollBy(-1)
                    }

                    IconButton {
                        variant: IconButton.Tonal
                        size: 34
                        iconSize: 18
                        symbol: "chevron_right"
                        enabled: !playlistsShelf.atEnd
                        tooltip: "Вперёд"
                        onClicked: playlistsShelf.scrollBy(1)
                    }
                }
            }

            HomeCardShelf {
                id: playlistsShelf
                width: parent.width
                items: root.userPlaylistCards
            }
        }

        // Band 4: Full-Width Single-Row Tabbed Releases & Albums Carousel
        Column {
            width: parent.width
            visible: root.hasShowcase
            spacing: 10

            SectionHeader {
                width: parent.width
                title: "Новинки и альбомы"
                showDivider: false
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
                visible: root.showcaseTabs.length > 1 || showcaseShelf.canScroll
                spacing: 12

                SegmentedControl {
                    visible: root.showcaseTabs.length > 1
                    wrap: true
                    maxWidth: Math.max(200, root.innerWidth - 96)
                    segments: root.showcaseSegments
                    currentIndex: root.activeShowcaseTab
                    onActivated: index => {
                        root.selectShowcaseTab(index);
                        showcaseShelf.resetScroll();
                        showcaseShelf.playArrive();
                    }
                }

                Item { Layout.fillWidth: true }

                Row {
                    spacing: 6
                    visible: showcaseShelf.canScroll

                    IconButton {
                        variant: IconButton.Tonal
                        size: 36
                        iconSize: 18
                        symbol: "chevron_left"
                        enabled: !showcaseShelf.atBeginning
                        tooltip: "Назад"
                        onClicked: showcaseShelf.scrollBy(-1)
                    }

                    IconButton {
                        variant: IconButton.Tonal
                        size: 36
                        iconSize: 18
                        symbol: "chevron_right"
                        enabled: !showcaseShelf.atEnd
                        tooltip: "Вперёд"
                        onClicked: showcaseShelf.scrollBy(1)
                    }
                }
            }

            HomeCardShelf {
                id: showcaseShelf
                width: parent.width
                items: root.currentShowcaseItems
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
                showDivider: false
                showsSeeAll: Backend.history.count > 0
                seeAllText: "Очистить"
                seeAllSymbol: "delete_sweep"
                onSeeAll: clearHistory.open()
            }

            Item {
                width: parent.width
                height: historyGrid.implicitHeight
                clip: true

                Behavior on height {
                    enabled: !Appearance.performanceMode
                    ElementMove {}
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
