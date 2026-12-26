/*
 * ymusic
 * Copyright (C) 2026  finrixx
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

    property bool active: true
    property bool darkSurface: Theme.dark
    property real elapsed: 0

    readonly property bool animating: active && visible && !Appearance.reduceMotion && !Appearance.performanceMode

    enabled: false
    opacity: animating ? 1 : 0

    Behavior on opacity {
        NumberAnimation {
            duration: Appearance.duration(350)
            easing.type: Easing.OutCubic
        }
    }

    FrameAnimation {
        running: root.animating
        onTriggered: root.elapsed += Math.min(0.05, frameTime)
    }

    ShaderEffect {
        anchors.fill: parent

        property size itemSize: Qt.size(Math.max(1, width), Math.max(1, height))
        property real time: root.elapsed
        property color snowColor: root.darkSurface
            ? Qt.rgba(0.93, 0.97, 1.0, 0.78)
            : Qt.rgba(0.32, 0.50, 0.74, 0.58)

        fragmentShader: "qrc:/shaders/snowfall.frag.qsb"
    }
}
