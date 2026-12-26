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
import QtQuick.Controls.Basic
import QtQuick.Layouts
import ymusic.ui
import "../settings"

FocusScope {
    id: root

    property int page: 0
    property string activeModTabId: ""
    property string searchQuery: ""
    property real rightHeaderInset: 0
    signal closeRequested()

    readonly property bool compactRail: width < 820
    readonly property var modTabs: ModManager.reloadRevision >= 0 ? ModManager.slotEntries("settings.tab") : []
    readonly property list<string> titles: [
        "Оформление", "Плеер и фон", "Звук",
        "Управление", "Интеграции", "Моды", "Система"
    ]
    readonly property list<string> symbols: [
        "palette", "wallpaper", "play_circle",
        "animation", "extension", "widgets", "tune"
    ]
    readonly property list<string> shapes: [
        "clover4", "flower", "cookie9",
        "gem", "sunny", "softBurst", "cookie12"
    ]

    readonly property string activeModTabTitle: {
        if (activeModTabId.length === 0) return "";
        for (let i = 0; i < modTabs.length; ++i) {
            const entry = modTabs[i];
            if ((entry.entryId || entry.modId) === activeModTabId) {
                return entry.title || entry.settingsTabTitle || entry.modName || "";
            }
        }
        return "";
    }

    readonly property var currentAnchors: {
        if (activeModTabId.length > 0) return [];
        const map = pages.pageAnchors;
        return (map && map[page]) ? map[page] : [];
    }

    readonly property var filteredSearchResults: {
        const q = root.searchQuery.trim().toLowerCase().replace(/ё/g, "е");
        if (q.length === 0) return [];
        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const items = pages.searchIndex || [];
        const out = [];
        for (let i = 0; i < items.length; ++i) {
            const item = items[i];
            const hay = ((item.title || "") + " " + (item.section || "") + " " + (item.category || "") + " " + (item.keywords || "")).toLowerCase().replace(/ё/g, "е");
            let matched = true;
            for (let k = 0; k < tokens.length; ++k) {
                if (hay.indexOf(tokens[k]) === -1) {
                    matched = false;
                    break;
                }
            }
            if (matched) out.push(item);
        }
        return out;
    }

    function focusSearch() {
        searchInput.forceActiveFocus();
        searchInput.selectAll();
    }

    function scrollToY(targetY: real) {
        const maxY = Math.max(0, scroller.contentHeight - scroller.height);
        const clamped = Math.max(0, Math.min(maxY, targetY));
        if (Appearance.performanceMode || Appearance.reduceMotion) {
            scroller.contentY = clamped;
            return;
        }
        anchorScrollAnim.stop();
        anchorScrollAnim.from = scroller.contentY;
        anchorScrollAnim.to = clamped;
        anchorScrollAnim.start();
    }

    function jumpToSection(targetPage: int, sectionId: string) {
        root.searchQuery = "";
        root.activeModTabId = "";
        root.page = targetPage;
        Qt.callLater(() => {
            const y = pages.sectionY(sectionId);
            if (y >= 0) {
                root.scrollToY(Math.max(0, y - 12));
            }
            pages.highlightSection(sectionId);
        });
    }

    anchors.fill: parent

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.layer1

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onWheel: (wheel) => wheel.accepted = true
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.visible && root.searchQuery.length > 0
        onActivated: root.searchQuery = ""
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Left Category Rail
        Rectangle {
            id: railContainer
            Layout.fillHeight: true
            Layout.preferredWidth: root.compactRail ? 88 : 216
            color: Appearance.colors.surfaceContainerLowest

            Behavior on Layout.preferredWidth {
                enabled: !Appearance.performanceMode && !Appearance.reduceMotion
                NumberAnimation {
                    duration: Appearance.motion(220)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            Flickable {
                id: railScroller
                objectName: "settingsRail"
                anchors.fill: parent
                anchors.topMargin: 16
                anchors.bottomMargin: Appearance.sizes.playerBarClearance + 12
                anchors.leftMargin: root.compactRail ? 8 : 12
                anchors.rightMargin: root.compactRail ? 8 : 12
                contentHeight: rail.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                interactive: contentHeight > height
                clip: true

                ScrollBar.vertical: StyledScrollBar {}

                Column {
                    id: rail
                    width: railScroller.width
                    spacing: root.compactRail ? 4 : 6

                    StyledText {
                        visible: !root.compactRail
                        leftPadding: 12
                        bottomPadding: 4
                        text: qsTr("Настройки")
                        font.pixelSize: Appearance.fontSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.onSurfaceVariant
                    }

                    Repeater {
                        model: root.titles.length

                        delegate: RippleButton {
                            id: destination

                            required property int index
                            readonly property bool selected: root.searchQuery.trim().length === 0
                                && root.activeModTabId.length === 0
                                && root.page === index

                            width: rail.width
                            implicitHeight: root.compactRail ? 64 : 46
                            padding: 0
                            buttonRadius: root.compactRail ? Appearance.rounding.normal : 23
                            colBackground: selected ? Appearance.colors.secondaryContainer : "transparent"
                            colBackgroundHover: selected
                                ? Appearance.colors.secondaryContainer
                                : Appearance.colors.layer1Hover
                            onClicked: {
                                root.searchQuery = "";
                                root.activeModTabId = "";
                                root.page = index;
                            }

                            contentItem: Item {
                                // Wide horizontal pill row
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 10
                                    visible: !root.compactRail

                                    Item {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        Layout.alignment: Qt.AlignVCenter

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            Reveal.shown: !destination.selected
                                            text: root.symbols[destination.index]
                                            iconSize: 20
                                            color: Appearance.colors.onSurfaceVariant
                                        }
                                        ShapeIcon {
                                            anchors.centerIn: parent
                                            Reveal.shown: destination.selected
                                            Reveal.overshoot: 2.2
                                            size: 32
                                            iconSize: 18
                                            shape: root.shapes[destination.index]
                                            symbol: root.symbols[destination.index]
                                            hovered: destination.hovered
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        elide: Text.ElideRight
                                        text: root.titles[destination.index]
                                        font.pixelSize: Appearance.fontSize.normal
                                        font.weight: destination.selected ? Font.DemiBold : Font.Normal
                                        color: destination.selected
                                            ? Appearance.colors.onSecondaryContainer
                                            : Appearance.colors.onSurfaceVariant
                                    }
                                }

                                // Compact icon-over-label rail item
                                Column {
                                    anchors.centerIn: parent
                                    width: parent.width
                                    spacing: 4
                                    visible: root.compactRail

                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 48
                                        height: 30

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            Reveal.shown: !destination.selected
                                            text: root.symbols[destination.index]
                                            iconSize: 22
                                            color: Appearance.colors.onSurfaceVariant
                                        }
                                        ShapeIcon {
                                            anchors.centerIn: parent
                                            Reveal.shown: destination.selected
                                            Reveal.overshoot: 2.2
                                            size: 34
                                            iconSize: 18
                                            shape: root.shapes[destination.index]
                                            symbol: root.symbols[destination.index]
                                            hovered: destination.hovered
                                        }
                                    }

                                    StyledText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width - 4
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: root.titles[destination.index]
                                        font.pixelSize: Appearance.fontSize.smaller
                                        font.weight: destination.selected ? Font.DemiBold : Font.Normal
                                        color: destination.selected ? Appearance.colors.onSurface : Appearance.colors.onSurfaceVariant
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        visible: root.modTabs.length > 0
                        width: parent.width
                        height: root.compactRail ? 6 : 16

                        Rectangle {
                            visible: !root.compactRail
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            height: 1
                            color: Qt.alpha(Appearance.colors.outlineVariant, 0.35)
                        }
                    }

                    StyledText {
                        visible: !root.compactRail && root.modTabs.length > 0
                        leftPadding: 12
                        bottomPadding: 2
                        text: qsTr("Вкладки модов")
                        font.pixelSize: Appearance.fontSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.onSurfaceVariant
                    }

                    Repeater {
                        model: root.modTabs

                        delegate: RippleButton {
                            id: modDest
                            required property var modelData
                            readonly property string tabKey: modelData.entryId || modelData.modId
                            readonly property bool selected: root.searchQuery.trim().length === 0 && root.activeModTabId === tabKey

                            width: rail.width
                            implicitHeight: root.compactRail ? 64 : 46
                            padding: 0
                            buttonRadius: root.compactRail ? Appearance.rounding.normal : 23
                            colBackground: selected ? Appearance.colors.secondaryContainer : "transparent"
                            colBackgroundHover: selected
                                ? Appearance.colors.secondaryContainer
                                : Appearance.colors.layer1Hover
                            onClicked: {
                                root.searchQuery = "";
                                root.activeModTabId = tabKey;
                            }

                            contentItem: Item {
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 10
                                    visible: !root.compactRail

                                    Item {
                                        Layout.preferredWidth: 34
                                        Layout.preferredHeight: 34
                                        Layout.alignment: Qt.AlignVCenter

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            Reveal.shown: !modDest.selected
                                            text: modDest.modelData.symbol || modDest.modelData.settingsTabSymbol || "widgets"
                                            iconSize: 20
                                            color: Appearance.colors.onSurfaceVariant
                                        }
                                        ShapeIcon {
                                            anchors.centerIn: parent
                                            Reveal.shown: modDest.selected
                                            Reveal.overshoot: 2.2
                                            size: 32
                                            iconSize: 18
                                            shape: modDest.modelData.shape || modDest.modelData.settingsTabShape || "flower"
                                            symbol: modDest.modelData.symbol || modDest.modelData.settingsTabSymbol || "widgets"
                                            hovered: modDest.hovered
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        Layout.alignment: Qt.AlignVCenter
                                        elide: Text.ElideRight
                                        text: modDest.modelData.title || modDest.modelData.settingsTabTitle || modDest.modelData.modName || ""
                                        font.pixelSize: Appearance.fontSize.normal
                                        font.weight: modDest.selected ? Font.DemiBold : Font.Normal
                                        color: modDest.selected
                                            ? Appearance.colors.onSecondaryContainer
                                            : Appearance.colors.onSurfaceVariant
                                    }
                                }

                                Column {
                                    anchors.centerIn: parent
                                    width: parent.width
                                    spacing: 4
                                    visible: root.compactRail

                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 48
                                        height: 30

                                        MaterialSymbol {
                                            anchors.centerIn: parent
                                            Reveal.shown: !modDest.selected
                                            text: modDest.modelData.symbol || modDest.modelData.settingsTabSymbol || "widgets"
                                            iconSize: 22
                                            color: Appearance.colors.onSurfaceVariant
                                        }
                                        ShapeIcon {
                                            anchors.centerIn: parent
                                            Reveal.shown: modDest.selected
                                            Reveal.overshoot: 2.2
                                            size: 34
                                            iconSize: 18
                                            shape: modDest.modelData.shape || modDest.modelData.settingsTabShape || "flower"
                                            symbol: modDest.modelData.symbol || modDest.modelData.settingsTabSymbol || "widgets"
                                            hovered: modDest.hovered
                                        }
                                    }

                                    StyledText {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: parent.width - 4
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        text: modDest.modelData.title || modDest.modelData.settingsTabTitle || modDest.modelData.modName || ""
                                        font.pixelSize: Appearance.fontSize.smaller
                                        font.weight: modDest.selected ? Font.DemiBold : Font.Normal
                                        color: modDest.selected ? Appearance.colors.onSurface : Appearance.colors.onSurfaceVariant
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 1
                color: Qt.alpha(Appearance.colors.outlineVariant, 0.2)
            }
        }

        // Right Main Settings Area
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: Appearance.colors.layer1

            Stickers {
                anchors.fill: parent
                anchors.margins: 8
                key: root.activeModTabId.length > 0 ? root.activeModTabId : root.titles[root.page]
                count: 4
                minimumSize: 90
                maximumSize: 220
                clipRadius: Appearance.rounding.large - 4
            }

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Sticky Header + M3 Search Pill + Quick Section Anchors
                Item {
                    Layout.fillWidth: true
                    implicitHeight: headerCol.implicitHeight + 24

                    Column {
                        id: headerCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 24
                        anchors.rightMargin: 24 + root.rightHeaderInset
                        anchors.topMargin: 16
                        spacing: 12

                        RowLayout {
                            width: parent.width
                            spacing: 12

                            IconButton {
                                Layout.alignment: Qt.AlignVCenter
                                variant: IconButton.Tonal
                                size: 40
                                iconSize: 20
                                symbol: "arrow_back"
                                tooltip: qsTr("Назад (Esc)")
                                onClicked: root.closeRequested()
                            }

                            TitleText {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.alignment: Qt.AlignVCenter
                                text: root.searchQuery.trim().length > 0
                                    ? qsTr("Поиск по настройкам")
                                    : (root.activeModTabId.length > 0 ? root.activeModTabTitle : root.titles[root.page])
                                font.pixelSize: Appearance.fontSize.title
                                elide: Text.ElideRight
                            }

                            // Rounded M3 Search Pill
                            Rectangle {
                                id: searchPill
                                Layout.preferredWidth: Math.min(300, Math.max(170, root.width * 0.28))
                                implicitHeight: 40
                                Layout.alignment: Qt.AlignVCenter
                                radius: 20
                                color: Appearance.colors.surfaceContainerHigh
                                border.width: searchInput.activeFocus ? 2 : 0
                                border.color: Appearance.colors.primary

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 6
                                    spacing: 8

                                    MaterialSymbol {
                                        Layout.alignment: Qt.AlignVCenter
                                        text: "search"
                                        iconSize: 18
                                        color: searchInput.activeFocus
                                            ? Appearance.colors.primary
                                            : Appearance.colors.onSurfaceVariant
                                    }

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            visible: searchInput.text.length === 0
                                            text: qsTr("Поиск настроек")
                                            elide: Text.ElideRight
                                            font.pixelSize: Appearance.fontSize.smaller
                                            color: Appearance.colors.onSurfaceVariant
                                        }

                                        TextInput {
                                            id: searchInput
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            color: Appearance.colors.onSurface
                                            selectionColor: Appearance.colors.primary
                                            selectedTextColor: Appearance.colors.onPrimary
                                            font.family: Appearance.fontFamily
                                            font.pixelSize: Appearance.fontSize.normal
                                            clip: true
                                            selectByMouse: true
                                            text: root.searchQuery
                                            onTextEdited: root.searchQuery = text
                                            onAccepted: {
                                                const first = root.filteredSearchResults[0];
                                                if (first) root.jumpToSection(first.page, first.sectionId);
                                            }
                                        }
                                    }

                                    IconButton {
                                        Layout.alignment: Qt.AlignVCenter
                                        visible: root.searchQuery.length > 0
                                        variant: IconButton.Standard
                                        size: 28
                                        iconSize: 16
                                        symbol: "close"
                                        tooltip: qsTr("Очистить поиск")
                                        onClicked: {
                                            root.searchQuery = "";
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton
                                    propagateComposedEvents: true
                                    onPressed: (mouse) => {
                                        searchInput.forceActiveFocus();
                                        mouse.accepted = false;
                                    }
                                }
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: 8
                            visible: root.searchQuery.trim().length === 0
                                && root.activeModTabId.length === 0
                                && root.currentAnchors.length >= 3

                            Repeater {
                                model: root.currentAnchors

                                delegate: TextButton {
                                    id: anchorBtn
                                    required property var modelData
                                    variant: TextButton.Tonal
                                    compactSize: 32
                                    text: anchorBtn.modelData.title || ""
                                    onClicked: root.jumpToSection(root.page, anchorBtn.modelData.id)
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Qt.alpha(Appearance.colors.outlineVariant, 0.2)
                    }
                }

                // Content Area (either Search Results or Active Category Pages)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // Instant Search Results
                    Flickable {
                        id: searchResultsScroller
                        anchors.fill: parent
                        anchors.leftMargin: 24
                        anchors.rightMargin: 24
                        topMargin: 16
                        bottomMargin: Appearance.sizes.playerBarClearance + 28
                        visible: root.searchQuery.trim().length > 0
                        contentHeight: searchCol.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        FastWheel { target: searchResultsScroller }
                        ScrollBar.vertical: StyledScrollBar {}

                        Column {
                            id: searchCol
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(820, searchResultsScroller.width)
                            spacing: 10

                            StyledText {
                                visible: root.filteredSearchResults.length > 0
                                text: qsTr("Результатов: ") + root.filteredSearchResults.length
                                font.pixelSize: Appearance.fontSize.smaller
                                color: Appearance.colors.onSurfaceVariant
                                leftPadding: 4
                            }

                            EmptyState {
                                width: parent.width
                                visible: root.filteredSearchResults.length === 0
                                symbol: "search_off"
                                title: qsTr("Ничего не найдено")
                                description: qsTr("Попробуйте одно слово, например «звук» или «кэш».")
                            }

                            Repeater {
                                model: root.filteredSearchResults

                                delegate: RippleButton {
                                    id: resultCard
                                    required property var modelData
                                    width: searchCol.width
                                    implicitHeight: resultRow.implicitHeight + 24
                                    padding: 0
                                    buttonRadius: Appearance.rounding.normal
                                    colBackground: Appearance.colors.surfaceContainer
                                    colBackgroundHover: Appearance.colors.surfaceContainerHigh
                                    onClicked: root.jumpToSection(resultCard.modelData.page, resultCard.modelData.sectionId)

                                    contentItem: RowLayout {
                                        id: resultRow
                                        anchors.fill: parent
                                        anchors.leftMargin: 16
                                        anchors.rightMargin: 16
                                        anchors.topMargin: 12
                                        anchors.bottomMargin: 12
                                        spacing: 14

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            spacing: 3

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: resultCard.modelData.title || ""
                                                font.pixelSize: Appearance.fontSize.normal
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: (resultCard.modelData.category || "") + "  →  " + (resultCard.modelData.section || "")
                                                font.pixelSize: Appearance.fontSize.smaller
                                                color: Appearance.colors.onSurfaceVariant
                                                elide: Text.ElideRight
                                            }
                                        }

                                        MaterialSymbol {
                                            Layout.alignment: Qt.AlignVCenter
                                            text: "arrow_forward"
                                            iconSize: 20
                                            color: Appearance.colors.primary
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Normal Settings Pages Scroller
                    Flickable {
                        id: scroller
                        anchors.fill: parent
                        anchors.leftMargin: 24
                        anchors.rightMargin: 24
                        topMargin: 16
                        bottomMargin: Appearance.sizes.playerBarClearance + 28
                        visible: root.searchQuery.trim().length === 0
                        contentHeight: pageHolder.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        FastWheel { target: scroller }
                        ScrollBar.vertical: StyledScrollBar {}

                        NumberAnimation {
                            id: anchorScrollAnim
                            target: scroller
                            property: "contentY"
                            duration: Appearance.motion(280)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curves.expressiveDefaultSpatial
                        }

                        Item {
                            id: pageHolder
                            width: scroller.width
                            implicitHeight: pages.implicitHeight

                            SettingsPages {
                                id: pages
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(820, pageHolder.width)
                                page: root.page
                                activeModTabId: root.activeModTabId

                                onPageChanged: {
                                    anchorScrollAnim.stop();
                                    scroller.contentY = 0;
                                    if (!Appearance.performanceMode && !Appearance.reduceMotion) {
                                        arrive.restart();
                                    }
                                }
                                onActiveModTabIdChanged: {
                                    anchorScrollAnim.stop();
                                    scroller.contentY = 0;
                                    if (!Appearance.performanceMode && !Appearance.reduceMotion) {
                                        arrive.restart();
                                    }
                                }

                                ParallelAnimation {
                                    id: arrive
                                    NumberAnimation { target: pages; property: "opacity"; from: 0.4; to: 1; duration: Appearance.duration(180); easing.type: Easing.OutCubic }
                                    NumberAnimation { target: pages; property: "y"; from: 12; to: 0; duration: Appearance.motion(260); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.curves.expressiveFastSpatial }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
