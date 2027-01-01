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
import QtQuick.Layouts
import ymusic.ui

Rectangle {
    id: root

    property string sectionId: ""
    property string title: ""
    property string subtitle: ""
    property string symbol: ""
    property bool collapsible: false
    property bool expanded: true
    property string statusText: ""
    property bool statusActive: false
    property bool hasToggle: false
    property bool toggleChecked: false
    property bool highlighted: false
    signal toggleChanged(bool checked)

    readonly property list<string> shapes: ["cookie9", "clover4", "sunny", "flower", "bun", "heart", "puffy", "gem"]
    property string iconShape: {
        let hash = 0;
        for (let index = 0; index < title.length; ++index) {
            hash = (hash * 31 + title.charCodeAt(index)) >>> 0;
        }
        return shapes[hash % shapes.length];
    }
    readonly property bool bodyOpen: !root.collapsible || root.expanded
    default property alias content: rows.data

    function flashHighlight() {
        if (root.collapsible && !root.expanded) {
            root.expanded = true;
        }
        root.highlighted = true;
        highlightTimer.restart();
    }

    width: parent ? parent.width : 0
    implicitHeight: cardColumn.implicitHeight
    radius: Appearance.rounding.normal + 6
    color: Appearance.colors.surfaceContainer
    clip: true
    border.width: root.highlighted ? 2 : 0
    border.color: Appearance.colors.primary

    Behavior on border.width {
        enabled: !Appearance.performanceMode
        NumberAnimation { duration: 140 }
    }

    Timer {
        id: highlightTimer
        interval: 1400
        onTriggered: root.highlighted = false
    }

    Column {
        id: cardColumn
        width: parent.width
        spacing: 0

        Item {
            id: headerBar
            width: parent.width
            implicitHeight: headerRow.implicitHeight + 24

            HoverHandler {
                id: headerHover
            }

            MouseArea {
                anchors.fill: parent
                enabled: root.collapsible
                cursorShape: root.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.expanded = !root.expanded
            }

            RowLayout {
                id: headerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                ShapeIcon {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.symbol.length > 0
                    size: 34
                    iconSize: 18
                    shape: root.iconShape
                    symbol: root.symbol
                    hovered: headerHover.hovered
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 1

                    TitleText {
                        Layout.fillWidth: true
                        text: root.title
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.fontSize.larger
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: root.subtitle.length > 0
                        text: root.subtitle
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.fontSize.smaller
                        color: Appearance.colors.onSurfaceVariant
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.statusText.length > 0
                    implicitWidth: statusLabel.implicitWidth + 18
                    implicitHeight: 24
                    radius: 12
                    color: root.statusActive
                        ? Appearance.colors.primaryContainer
                        : Appearance.colors.surfaceContainerHighest

                    Behavior on color {
                        ElementMoveFastColor {}
                    }

                    StyledText {
                        id: statusLabel
                        anchors.centerIn: parent
                        text: root.statusText
                        font.pixelSize: Appearance.fontSize.smaller
                        font.weight: Font.Medium
                        color: root.statusActive
                            ? Appearance.colors.onPrimaryContainer
                            : Appearance.colors.onSurfaceVariant
                    }
                }

                StyledSwitch {
                    id: headerSwitch
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.hasToggle
                    checked: root.toggleChecked
                    onToggled: root.toggleChanged(checked)
                }

                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    visible: root.collapsible
                    text: "expand_more"
                    iconSize: 22
                    color: Appearance.colors.onSurfaceVariant
                    rotation: root.expanded ? 180 : 0

                    Behavior on rotation {
                        enabled: !Appearance.performanceMode && !Appearance.reduceMotion
                        NumberAnimation {
                            duration: Appearance.motion(220)
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                        }
                    }
                }
            }
        }

        Rectangle {
            width: parent.width - 28
            anchors.horizontalCenter: parent.horizontalCenter
            height: 1
            visible: root.bodyOpen
            color: Qt.alpha(Appearance.colors.outlineVariant, 0.2)
        }

        Item {
            id: bodyWrap
            width: parent.width
            implicitHeight: root.bodyOpen ? (rows.implicitHeight + 16) : 0
            height: implicitHeight
            visible: implicitHeight > 0.5
            clip: true

            Behavior on implicitHeight {
                enabled: !Appearance.performanceMode && !Appearance.reduceMotion
                NumberAnimation {
                    duration: Appearance.motion(260)
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                }
            }

            Column {
                id: rows
                x: 8
                y: 8
                width: parent.width - 16
                spacing: 2
                enabled: root.bodyOpen
                opacity: root.bodyOpen ? 1.0 : 0.0

                Behavior on opacity {
                    enabled: !Appearance.performanceMode && !Appearance.reduceMotion
                    NumberAnimation {
                        duration: Appearance.duration(160)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }
}
