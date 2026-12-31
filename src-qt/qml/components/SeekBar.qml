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

    property MaterialScheme scheme: Appearance.colors
    property color activeColor: scheme.primary
    property color trackColor: scheme.secondaryContainer
    property real positionMs: Backend.positionSecs * 1000
    property real durationMs: Backend.durationSecs * 1000
    property bool playing: Backend.playing
    property bool externalHover: false
    property bool expanded: hover.hovered || externalHover || scrub.editing
    property real restThickness: 4
    property real expandedThickness: 6
    property real positionAnchorMs: positionMs
    property real clockAnchor: progressClock.value
    readonly property real runningPositionMs: root.playing && !Appearance.reduceMotion
                                              ? Math.min(root.durationMs, root.positionAnchorMs + (progressClock.value - root.clockAnchor) * 1000)
                                              : root.positionMs
    readonly property real displayPositionMs: scrub.editing && root.scrubPosition >= 0 ? root.scrubPosition : root.runningPositionMs
    readonly property real fraction: durationMs > 0 ? Math.min(1, Math.max(0, displayPositionMs / durationMs)) : 0
    property real scrubPosition: -1
    readonly property bool scrubbing: scrub.editing
    property bool followsCrossfade: false
    property real handoverFrom: 0
    property real handover: 0
    readonly property real shownFraction: fraction + (handoverFrom - fraction) * handover

    implicitHeight: 24
    enabled: Backend.hasTrack && durationMs > 0

    onPositionMsChanged: {
        positionAnchorMs = positionMs
        clockAnchor = progressClock.value
    }
    onPlayingChanged: {
        positionAnchorMs = positionMs
        clockAnchor = progressClock.value
    }

    AmbientClock {
        id: progressClock
        speed: root.playing && root.visible && root.durationMs > 0 && !Appearance.reduceMotion ? 1 : 0
    }

    ScrubSession {
        id: scrub
    }

    Connections {
        target: Backend
        function onTrackInstanceIdChanged() {
            scrub.cancel()
            root.scrubPosition = -1
            handoverAnimation.stop()
            root.handover = 0
        }
    }

    NumberAnimation {
        id: handoverAnimation
        target: root
        property: "handover"
        from: 1
        to: 0
        easing.type: Easing.InOutCubic
    }

    ShaderEffect {
        id: line

        anchors.fill: parent
        property size itemSize: Qt.size(width, height)
        property real progress: root.shownFraction
        property real amplitude: root.playing && !Appearance.reduceMotion && !AppSettings.noShapes
                                 ? (root.expanded ? 2.4 : 1.6) : 0
        property real wavelength: 34
        property real phase: root.visible ? -(UiState.spin * 4.36) % (2 * Math.PI) : 0
        property real thickness: root.expanded ? root.expandedThickness : root.restThickness
        property real handleWidth: 4
        property real handleHeight: 18
        property real handleReveal: root.expanded ? 1 : 0
        property real gap: 4
        property color activeColor: root.activeColor
        property color trackColor: root.trackColor
        property color handleColor: root.activeColor
        fragmentShader: "qrc:/shaders/wavy_progress.frag.qsb"
        opacity: Backend.hasTrack ? 1 : 0.45

        Behavior on amplitude {
            enabled: !Appearance.performanceMode
            NumberAnimation { duration: Appearance.motion(400); easing.type: Easing.OutCubic }
        }
        Behavior on thickness {
            enabled: !Appearance.performanceMode
            NumberAnimation { duration: Appearance.motion(180); easing.type: Easing.OutCubic }
        }
        Behavior on handleReveal {
            enabled: !Appearance.performanceMode
            NumberAnimation { duration: Appearance.motion(180); easing.type: Easing.OutCubic }
        }
    }

    HoverHandler {
        id: hover
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        preventStealing: true

        function positionAt(x: real): real {
            return Math.max(0, Math.min(1, x / width)) * root.durationMs
        }

        onPressed: (mouse) => {
            scrub.begin(Backend.trackInstanceId)
            root.scrubPosition = positionAt(mouse.x)
        }
        onPositionChanged: (mouse) => {
            if (scrub.acceptsChanges(Backend.trackInstanceId)) {
                root.scrubPosition = positionAt(mouse.x)
            }
        }
        onReleased: {
            const target = scrub.finish(Backend.trackInstanceId, root.scrubPosition)
            if (target >= 0 && root.durationMs > 0) {
                Backend.seek(target / root.durationMs)
            }
            root.scrubPosition = -1
        }
        onCanceled: {
            scrub.finish(0, -1)
            root.scrubPosition = -1
        }
    }
}
