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
import ymusic.ui

Item {
    id: root

    property url source
    property string placeholderSymbol: "music_note"
    property string fallbackKey: source.toString().length > 0 ? source.toString() : placeholderSymbol
    property real radius: Appearance.sizes.artworkRadius
    property bool circular: false
    property string badgeSymbol: "arrow_forward"
    property bool current: false
    property bool hovered: false
    property bool wavy: false
    property bool calmHover: false

    readonly property real effectiveRadius: circular ? width / 2 : radius
    readonly property ArtworkImage cover: art

    SoftShadow {
        anchors.fill: art
        radius: root.effectiveRadius
        blur: root.hovered ? 13 : 7
        offset: Qt.vector2d(0, root.hovered ? 6 : 3)
        color: Qt.rgba(0, 0, 0, root.hovered ? 0.22 : 0.11)
        scale: art.scale

        Behavior on blur {
            NumberAnimation { duration: Appearance.duration(160); easing.type: Easing.OutCubic }
        }
    }

    ArtworkImage {
        id: art
        anchors.fill: parent
        source: root.source
        placeholderSymbol: root.placeholderSymbol
        fallbackKey: root.fallbackKey
        circular: root.circular
        radius: root.radius
        scale: (root.hovered && !root.calmHover) ? 1.015 : 1
        opacity: UiState.heroTarget === art ? 0 : 1
        waviness: root.wavy ? 3.5 : 0
        borderWidth: root.current ? 2 : 0
        borderColor: Appearance.colors.primary
        squiggleColor: Qt.alpha(Appearance.colors.primary, root.hovered || root.current ? 1 : 0.24)
        Behavior on squiggleColor {
            enabled: !Appearance.reduceMotion && !Appearance.performanceMode
            ElementMoveFastColor {}
        }
        squiggleTurning: root.hovered && !root.calmHover

        Behavior on waviness {
            enabled: !Appearance.performanceMode
            Bounce {}
        }

        Behavior on scale {
            NumberAnimation { duration: Appearance.motion(160); easing.type: Easing.OutCubic }
        }
    }

    Rectangle {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 10
        width: 34
        height: 34
        radius: 17
        color: Qt.rgba(0, 0, 0, 0.58)
        border.width: 0.75
        border.color: Qt.rgba(1, 1, 1, 0.18)
        opacity: root.hovered ? 1 : 0
        scale: root.hovered ? 1 : 0.82
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: Appearance.duration(160); easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            NumberAnimation { duration: Appearance.motion(160); easing.type: Easing.OutCubic }
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.badgeSymbol
            iconSize: 18
            fill: 1
            weight: 600
            color: "white"
        }
    }
}
