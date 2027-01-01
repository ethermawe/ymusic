pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ymusic.ui

Flickable {
    id: root

    topMargin: Appearance.sizes.topBarHeight
    contentWidth: width
    contentHeight: column.implicitHeight + 28 + Appearance.sizes.playerBarClearance
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    ScrollBar.vertical: StyledScrollBar { topPadding: 3 + Appearance.sizes.topBarHeight }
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
    readonly property var filterValues: ["all", "track", "album", "artist", "playlist"]
    readonly property bool hasQuery: Backend.searchQuery.trim().length > 0
    readonly property bool overview: Backend.searchFilter === "all"
    readonly property bool hasTracks: !Backend.listLoading && Backend.tracks.count > 0
    readonly property var results: {
        const revision = Backend.cards.revision
        return visible && !Backend.listLoading ? Backend.cards.cardsForSection("") : []
    }

    function showCategory(kind: string) {
        if (hasQuery && kind !== Backend.searchFilter)
            Backend.feature({action: "search", query: Backend.searchQuery, filter: kind})
    }

    readonly property string scrollKey: Backend.searchFilter + "/" + Backend.searchQuery
    onScrollKeyChanged: contentY = originY - topMargin

    readonly property bool hasBest: overview && !Backend.listLoading && hasQuery && Boolean(Backend.searchBest && Backend.searchBest.title)

    Stickers {
        width: root.width
        height: 220
        key: "search"
        count: 4
    }

    Column {
        id: column
        x: root.margin
        y: 16
        width: Math.max(0, root.width - 2 * root.margin)
        spacing: 18

        TitleText {
            width: parent.width
            text: root.hasQuery ? ("Поиск: " + Backend.searchQuery) : "Поиск музыки"
            elide: Text.ElideRight
            font.pixelSize: Appearance.fontSize.huge
            font.weight: Font.Bold
        }

        SegmentedControl {
            id: filters
            visible: root.hasQuery
            wrap: true
            maxWidth: column.width
            currentIndex: Math.max(0, root.filterValues.indexOf(Backend.searchFilter))
            segments: [
                Segment { text: "Всё" },
                Segment { text: "Треки" },
                Segment { text: "Альбомы" },
                Segment { text: "Артисты" },
                Segment { text: "Плейлисты" }
            ]
            onActivated: (index) => {
                root.showCategory(root.filterValues[index])
            }
        }

        ModSlotHost {
            layoutMode: "column"
            width: parent.width
            visible: implicitHeight > 0
            slotName: "search.top"
            slotContext: ({
                query: Backend.searchQuery,
                filter: Backend.searchFilter,
                loading: Backend.listLoading
            })
        }

        // Недавние поисковые запросы, когда строка поиска пуста
        Column {
            width: parent.width
            spacing: 10
            opacity: (!root.hasQuery && Backend.searchHistory.length > 0 && !Backend.listLoading) ? 1 : 0
            visible: opacity > 0.01

            Behavior on opacity {
                NumberAnimation { duration: Appearance.duration(180); easing.type: Easing.OutCubic }
            }

            RowLayout {
                width: parent.width
                StyledText {
                    text: "Недавние запросы"
                    font.pixelSize: Appearance.fontSize.normal
                    font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                TextButton {
                    variant: TextButton.Text
                    symbol: "delete_sweep"
                    text: "Очистить"
                    onClicked: Backend.feature({action: "clear_search_history"})
                }
            }

            Flow {
                width: parent.width
                spacing: 8

                Repeater {
                    model: Backend.searchHistory
                    delegate: Rectangle {
                        id: historyChip
                        required property string modelData
                        implicitWidth: chipRow.implicitWidth + 16
                        height: 34
                        radius: Appearance.rounding.full
                        color: chipHover.hovered
                            ? Appearance.colors.secondaryContainerHover
                            : Appearance.colors.secondaryContainer

                        Behavior on color { ElementMoveFastColor {} }

                        HoverHandler { id: chipHover }

                        Row {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6

                            Item {
                                id: chipMain
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: chipMainRow.implicitWidth
                                implicitHeight: chipMainRow.implicitHeight

                                Row {
                                    id: chipMainRow
                                    spacing: 6

                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "history"
                                        iconSize: 16
                                        color: Appearance.colors.onSecondaryContainer
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: historyChip.modelData
                                        font.pixelSize: Appearance.fontSize.small
                                        font.weight: Font.Medium
                                        color: Appearance.colors.onSecondaryContainer
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.feature({action: "search", query: historyChip.modelData, filter: "all"})
                                }
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20
                                radius: 10
                                color: chipRemoveHover.hovered
                                    ? Qt.alpha(Appearance.colors.onSecondaryContainer, 0.16)
                                    : "transparent"

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: "close"
                                    iconSize: 14
                                    color: Appearance.colors.onSecondaryContainer
                                }

                                HoverHandler { id: chipRemoveHover; cursorShape: Qt.PointingHandCursor }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Backend.feature({action: "remove_search_history_item", query: historyChip.modelData})
                                }
                            }
                        }
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: 220
            Reveal.shown: Backend.listLoading

            Column {
                anchors.centerIn: parent
                spacing: 12
                LoadingSpinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                    running: Backend.listLoading
                }
                StyledText {
                    text: "Ищем…"
                    color: Appearance.colors.onSurfaceVariant
                }
            }
        }

        Grid {
            id: highlights
            width: parent.width
            visible: root.hasBest || root.hasTracks
            readonly property bool split: root.hasBest && root.hasTracks && width >= 780
            columns: split ? 2 : 1
            columnSpacing: 24
            rowSpacing: 18

            Column {
                id: best
                visible: root.hasBest
                width: highlights.split ? Math.min(400, Math.floor(highlights.width * 0.36)) : highlights.width
                spacing: 8

                SectionHeader { width: parent.width; title: "Лучший результат" }

                Rectangle {
                    id: bestCard
                    readonly property bool isTrack: Backend.searchBest?.kind === "track"
                    width: parent.width
                    height: highlights.split ? Math.max(210, tracks.height) : 136
                    radius: Appearance.rounding.large
                    color: bestHover.hovered ? Appearance.colors.surfaceContainerHighest : Appearance.colors.surfaceContainerHigh
                    Behavior on color { ElementMoveFastColor {} }

                    GridLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        columns: highlights.split ? 1 : 2
                        rowSpacing: 10
                        columnSpacing: 16

                        ArtworkImage {
                            Layout.preferredWidth: highlights.split ? Math.min(128, bestCard.height - 106) : 92
                            Layout.preferredHeight: Layout.preferredWidth
                            circular: Boolean(Backend.searchBest?.circular ?? false)
                            radius: circular ? width / 2 : Appearance.rounding.normal
                            source: Backend.searchBest?.cover_url ?? ""
                            placeholderSymbol: bestCard.isTrack ? "music_note" : (circular ? "artists" : "album")
                            fallbackKey: Backend.searchBest?.title ?? ""
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 8

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2

                                StyledText {
                                    text: ({track: "Трек", artist: "Артист", album: "Альбом", playlist: "Плейлист"})[Backend.searchBest?.kind] ?? ""
                                    font.pixelSize: Appearance.fontSize.smallest
                                    color: Appearance.colors.primary
                                }
                                TitleText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: Backend.searchBest?.title ?? ""
                                    elide: Text.ElideRight
                                    font.pixelSize: Appearance.fontSize.title
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    visible: text.length > 0
                                    text: Backend.searchBest?.subtitle ?? ""
                                    elide: Text.ElideRight
                                    font.pixelSize: Appearance.fontSize.small
                                    color: Appearance.colors.onSurfaceVariant
                                }
                            }

                            IconButton {
                                variant: IconButton.Filled
                                Accessible.name: bestCard.isTrack ? "Слушать" : "Открыть"
                                symbol: bestCard.isTrack ? "play_arrow" : "arrow_forward"
                                alwaysFilled: bestCard.isTrack
                                size: bestCard.isTrack ? 40 : 44
                                implicitWidth: bestCard.isTrack ? 68 : size
                                iconSize: bestCard.isTrack ? 28 : 24
                                scale: Appearance.reduceMotion || Appearance.performanceMode ? 1
                                    : down ? 0.95 : (bestCard.isTrack && hovered ? 1.08 : 1)
                                onClicked: bestTap.openResult()
                            }
                        }
                    }

                    HoverHandler { id: bestHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        id: bestTap
                        function openResult() {
                            Backend.feature({action: "open_search_best", source: "search"})
                        }
                        onTapped: openResult()
                    }
                }
            }

            Column {
                visible: root.hasTracks
                width: highlights.width - (highlights.split ? best.width + highlights.columnSpacing : 0)
                spacing: 8

                SectionHeader {
                    width: parent.width
                    title: "Треки"
                    showsSeeAll: root.overview
                    seeAllText: "Все треки"
                    onSeeAll: root.showCategory("track")
                }

                ListView {
                    id: tracks
                    width: parent.width
                    height: root.overview ? Math.min(count, 4) * 58 : contentHeight
                    clip: root.overview
                    interactive: false
                    keyNavigationEnabled: false
                    model: root.visible ? Backend.tracks : null
                    delegate: TrackRow {
                        width: tracks.width
                        showsNumber: !root.overview
                        enabled: !root.overview || index < 4
                    }
                }
            }
        }

        Repeater {
            model: [
                {kind: "artist", label: "Артисты"},
                {kind: "album", label: "Альбомы"},
                {kind: "playlist", label: "Плейлисты"}
            ]

            delegate: Column {
                id: category
                required property var modelData
                readonly property var entries: root.results.filter(card => card.kind === modelData.kind)
                readonly property int capacity: Math.max(1, Math.floor((width + 18) / 174))
                width: column.width
                visible: entries.length > 0
                spacing: 12

                SectionHeader {
                    width: parent.width
                    title: category.modelData.label
                    showsSeeAll: root.overview
                    seeAllText: "Показать все"
                    onSeeAll: root.showCategory(category.modelData.kind)
                }

                Grid {
                    width: parent.width
                    columns: category.capacity
                    columnSpacing: 18
                    rowSpacing: 20
                    Repeater {
                        model: root.overview ? category.entries.slice(0, category.capacity) : category.entries
                        delegate: CardItem {
                            required property var modelData
                            cardData: modelData
                            width: Math.min(210, Math.floor((category.width + 18) / category.capacity) - 18)
                        }
                    }
                }
            }
        }

        Item {
            width: parent.width
            height: 44
            visible: !root.overview && !Backend.listLoading && root.hasQuery && Backend.searchHasMore

            TextButton {
                anchors.centerIn: parent
                variant: TextButton.Tonal
                symbol: Backend.searchLoadingMore ? "hourglass_top" : "expand_more"
                text: Backend.searchLoadingMore ? "Загружаем…" : "Показать ещё"
                enabled: !Backend.searchLoadingMore
                onClicked: Backend.feature({action: "search_more"})
            }
        }

        EmptyState {
            width: parent.width
            height: 260
            Reveal.shown: !Backend.listLoading && root.results.length === 0 && tracks.count === 0 && !root.hasBest
            title: root.hasQuery ? "Ничего не найдено" : "Начните поиск"
            description: root.hasQuery
                ? "Измените запрос или выберите другой фильтр."
                : "Введите название трека, альбома или имя исполнителя в строке сверху."
            symbol: root.hasQuery ? "search_off" : "search"
        }
    }
}
