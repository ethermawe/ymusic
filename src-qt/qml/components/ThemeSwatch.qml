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

import QtQuick
import QtQuick.Controls.Basic
import ymusic.ui

ItemDelegate {
    id: root

    required property var option
    property bool selected: false
    readonly property bool isAuto: option.id === "auto"
    readonly property bool isUserTheme: option.id.startsWith("user:")
    signal deleteRequested()

    implicitWidth: 124
    implicitHeight: 104
    padding: 0
    hoverEnabled: true

    Accessible.name: option.name
    Accessible.checked: selected
    scale: down ? 0.98 : 1
    Behavior on scale {
        enabled: !Appearance.reduceMotion && !Appearance.performanceMode
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    background: Item {}

    contentItem: Column {
        spacing: 6

        Item {
            width: root.width
            height: 76

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: root.option.window
                border.width: root.selected || root.visualFocus ? 2 : 1
                border.color: root.selected || root.visualFocus ? Appearance.colors.primary
                    : Qt.alpha(Appearance.colors.onSurface, root.hovered ? 0.55 : 0.16)
                Behavior on border.color { ElementMoveFastColor {} }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 11
                    color: root.option.page

                    Rectangle {
                        id: sleeve
                        x: 8
                        y: 8
                        width: 34
                        height: width
                        radius: 8
                        color: root.option.secondary

                        MaterialShape {
                            anchors.centerIn: parent
                            width: 30
                            height: width
                            shape: "flower"
                            color: root.option.tertiary
                        }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "play_arrow"
                            iconSize: 16
                            fill: 1
                            color: root.option.window
                        }
                    }

                    Column {
                        anchors.left: sleeve.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: sleeve.verticalCenter
                        spacing: 5

                        Rectangle {
                            width: parent.width * 0.92
                            height: 5
                            radius: 3
                            color: root.option.text
                        }
                        Rectangle {
                            width: parent.width * 0.56
                            height: 4
                            radius: 2
                            color: Qt.alpha(root.option.text, 0.5)
                        }
                    }

                    Rectangle {
                        x: 8
                        y: 50
                        width: parent.width - 16
                        height: 4
                        radius: 2
                        color: Qt.alpha(root.option.text, 0.18)
                        Rectangle {
                            width: parent.width * 0.62
                            height: parent.height
                            radius: 2
                            color: root.option.primary
                        }
                        Rectangle {
                            x: parent.width * 0.62 - 4
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: root.option.primary
                        }
                    }
                }
            }

            // Selected checkmark badge
            MaterialShape {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: -6
                width: 26
                height: 26
                shape: "cookie9"
                color: Appearance.colors.primary
                spinAngle: root.selected ? 0 : -90
                scale: root.selected ? 1 : 0
                visible: scale > 0.01

                Behavior on scale {
                    enabled: !Appearance.reduceMotion && !Appearance.performanceMode
                    NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "check"
                    iconSize: 16
                    color: Appearance.colors.onPrimary
                }
            }

            IconButton {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: -6
                visible: root.isUserTheme && (root.hovered || root.selected)
                symbol: "close"
                size: 22
                iconSize: 13
                colBackground: Appearance.colors.errorContainer
                colBackgroundHover: Appearance.colors.error
                iconColor: hovered ? Appearance.colors.onError : Appearance.colors.onErrorContainer
                tooltip: "Удалить тему"
                onClicked: root.deleteRequested()
            }
        }

        StyledText {
            width: root.width
            horizontalAlignment: Text.AlignHCenter
            text: root.option.name
            elide: Text.ElideRight
            font.pixelSize: Appearance.fontSize.smaller
            font.weight: root.selected ? Font.DemiBold : Font.Normal
            color: root.selected ? Appearance.colors.primary : Appearance.colors.onSurface
        }
    }
}
