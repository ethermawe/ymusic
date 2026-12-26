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

pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import ymusic.ui

QtObject {
    id: root

    property bool immersiveOpen: false
    property bool showingLyrics: false
    property bool showingQueue: false
    property string activeModPageId: ""
    property string activeWaveWheelId: ""
    property bool playerBarHiddenByScroll: false
    property real _scrollAccum: 0

    function reportScroll(deltaY: real, atTop: bool) {
        if (atTop) {
            playerBarHiddenByScroll = false
            _scrollAccum = 0
            return
        }
        if ((deltaY > 0 && _scrollAccum < 0) || (deltaY < 0 && _scrollAccum > 0)) {
            _scrollAccum = 0
        }
        _scrollAccum += deltaY
        if (_scrollAccum >= 24) {
            playerBarHiddenByScroll = true
            _scrollAccum = 0
        } else if (_scrollAccum <= -16) {
            playerBarHiddenByScroll = false
            _scrollAccum = 0
        }
    }

    function showPlayerBar() {
        playerBarHiddenByScroll = false
        _scrollAccum = 0
    }

    function openModPage(modId: string) {
        activeModPageId = modId
        showPlayerBar()
    }

    function closeModPage() {
        activeModPageId = ""
        showPlayerBar()
    }

    readonly property Connections modPageAutoClose: Connections {
        target: Backend
        function onViewHeaderChanged() {
            if (root.activeModPageId.length > 0) {
                root.activeModPageId = ""
            }
            root.showPlayerBar()
        }
        function onPageChanged() {
            root.showPlayerBar()
        }
    }

    function openImmersive() {
        immersiveOpen = true
        ensureLyrics(false)
    }

    function closeImmersive() {
        immersiveOpen = false
    }

    function toggleLyricsPanel() {
        showingLyrics = !showingLyrics
        if (showingLyrics) {
            showingQueue = false
            ensureLyrics(true)
        }
    }

    function toggleQueuePanel() {
        showingQueue = !showingQueue
        if (showingQueue) {
            showingLyrics = false
        }
    }

    /// Music plays and the window is active/open: squiggles and spinning shapes follow this.
    property bool spinning: false
    property real spinSpeed: spinning && !Appearance.reduceMotion ? 0.9 : 0
    Behavior on spinSpeed {
        NumberAnimation { duration: 900; easing.type: Easing.InOutSine }
    }
    readonly property real spin: SpinClock.value
    readonly property Binding spinDrive: Binding {
        target: SpinClock
        property: "speed"
        value: root.spinSpeed
    }

    /// True once pointer settles still inside the immersive player.
    property bool pointerResting: false

    // Shared lyrics state used by both LyricsPanel and ImmersiveLyrics
    property string lyricsTrackId: ""
    property bool lyricsLoading: false
    property bool lyricsSynced: false
    property bool lyricsWordSynced: false
    property string lyricsSource: ""
    property var lyricsLines: []
    property string lyricsMessage: ""
    property string lyricsWriters: ""
    property string lyricsMajor: ""
    // Smooth 60fps playback position interpolation while synced lyrics are visible
    property real smoothPositionSecs: Backend.positionSecs
    readonly property bool karaokeClockActive: Backend.playing && lyricsSynced && (showingLyrics || immersiveOpen)

    readonly property Connections lyricsPosSync: Connections {
        target: Backend
        function onProgressChanged() {
            if (!root.karaokeClockActive || Math.abs(root.smoothPositionSecs - Backend.positionSecs) > 0.35) {
                root.smoothPositionSecs = Backend.positionSecs
            }
        }
        function onNowPlayingChanged() {
            root.smoothPositionSecs = 0
        }
    }

    readonly property FrameAnimation karaokeFrame: FrameAnimation {
        running: root.karaokeClockActive
        onTriggered: {
            const speed = AppSettings ? Math.max(0.5, Math.min(2.0, AppSettings.playbackSpeed)) : 1.0
            const nextPos = root.smoothPositionSecs + frameTime * speed
            const lead = 0.35 * speed
            const lag = 0.15 * speed
            const cap = Backend.durationSecs > 0 ? Math.min(Backend.durationSecs, Backend.positionSecs + lead) : Backend.positionSecs + lead
            root.smoothPositionSecs = Math.min(cap, Math.max(Backend.positionSecs - lag, nextPos))
        }
    }

    readonly property int activeLyricIndex: {
        if (!lyricsSynced || !lyricsLines || lyricsLines.length === 0) {
            return -1
        }
        const pos = smoothPositionSecs + 0.05
        let idx = -1
        for (let i = 0; i < lyricsLines.length; ++i) {
            const rawTime = lyricsLines[i] ? lyricsLines[i].time : undefined
            if (rawTime === undefined || rawTime === null) {
                continue
            }
            const t = Number(rawTime)
            if (!isNaN(t) && t <= pos) {
                idx = i
            } else if (!isNaN(t) && t > pos) {
                break
            }
        }
        return idx
    }

    readonly property real firstLyricTimeSecs: {
        if (!lyricsSynced || !lyricsLines || lyricsLines.length === 0) {
            return -1
        }
        for (let i = 0; i < lyricsLines.length; ++i) {
            const raw = lyricsLines[i] ? lyricsLines[i].time : undefined
            if (raw !== undefined && raw !== null) {
                const t = Number(raw)
                if (!isNaN(t)) {
                    return t
                }
            }
        }
        return -1
    }

    readonly property real activeLyricProgress: {
        if (!lyricsSynced || !lyricsLines || lyricsLines.length === 0) {
            return 0
        }
        const idx = activeLyricIndex
        if (idx < 0) {
            if (firstLyricTimeSecs <= 0.1) {
                return 0
            }
            return Math.max(0, Math.min(1, smoothPositionSecs / firstLyricTimeSecs))
        }
        const start = Number(lyricsLines[idx].time)
        let end = Backend.durationSecs > start ? Backend.durationSecs : start + 4.0
        for (let i = idx + 1; i < lyricsLines.length; ++i) {
            const raw = lyricsLines[i] ? lyricsLines[i].time : undefined
            if (raw !== undefined && raw !== null) {
                const nextT = Number(raw)
                if (!isNaN(nextT) && nextT > start) {
                    end = nextT
                    break
                }
            }
        }
        const span = Math.max(0.25, end - start)
        return Math.max(0, Math.min(1, (smoothPositionSecs + 0.05 - start) / span))
    }

    function formatLyricTime(secs: real): string {
        if (isNaN(secs) || secs < 0) {
            return ""
        }
        const total = Math.floor(secs)
        const m = Math.floor(total / 60)
        const s = total % 60
        return m + ":" + (s < 10 ? "0" + s : "" + s)
    }

    function ensureLyrics(forceCheck: bool) {
        if (!Backend.hasTrack || Backend.nowId === "") {
            return
        }
        if (!forceCheck && !immersiveOpen && !showingLyrics) {
            return
        }
        if (lyricsTrackId === Backend.nowId) {
            if (!forceCheck || lyricsLoading || (lyricsLines && lyricsLines.length > 0)) {
                return
            }
        }
        lyricsTrackId = Backend.nowId
        lyricsLoading = true
        lyricsSynced = false
        lyricsWordSynced = false
        lyricsSource = ""
        lyricsLines = []
        lyricsMessage = ""
        lyricsWriters = ""
        lyricsMajor = ""
        ModManager.syncLyricsState(lyricsTrackId, false, [])
        Backend.feature({
            action: "lyrics",
            id: Backend.nowId,
            sourceMode: AppSettings.lyricsSourceMode,
            preferWordSync: AppSettings.lrclibPreferWordSync,
            lrclibUrl: AppSettings.lrclibBaseUrl
        })
    }

    function reloadLyrics() {
        if (lyricsTrackId === "" && !showingLyrics && !immersiveOpen) {
            return
        }
        lyricsTrackId = ""
        ensureLyrics(true)
    }

    readonly property Connections lyricsSettingsSync: Connections {
        target: AppSettings
        function onLyricsSettingsChanged() {
            if (root.showingLyrics || root.immersiveOpen) {
                root.reloadLyrics()
            } else {
                root.lyricsTrackId = ""
            }
        }
    }

    readonly property Connections lyricsWatcher: Connections {
        target: Backend
        function onNowPlayingChanged() { root.ensureLyrics(false) }
        function onFeatureResult(result) {
            if (result.type === "toast" && result.message) {
                root.showToast(String(result.message))
            } else if (result.type === "lyrics" && result.trackId === root.lyricsTrackId) {
                root.lyricsLoading = false
                root.lyricsSynced = Boolean(result.synced)
                root.lyricsWordSynced = Boolean(result.wordSynced)
                root.lyricsSource = result.source ? String(result.source) : ""
                root.lyricsLines = result.lines || []
                root.lyricsMessage = result.message || ""
                root.lyricsWriters = result.writers || ""
                root.lyricsMajor = result.major || ""
                ModManager.syncLyricsState(root.lyricsTrackId, root.lyricsSynced, root.lyricsLines)
            }
        }
    }

    /// Hero artwork flight between CardItem and CollectionHero
    property rect heroFrom
    property real heroBaseSize: 0
    property url heroSource
    property bool heroCircular: false
    property bool heroArmed: false
    property var heroCover: null
    property real heroFromRadius: Appearance.sizes.artworkRadius
    property real heroToRadius: Appearance.sizes.artworkRadius
    property Item heroTarget: null
    property bool heroReady: false
    readonly property Timer heroExpiry: Timer {
        interval: 600
        onTriggered: root.heroArmed = false
    }

    function launchHero(cover: var, source: url, circular: bool) {
        if (Appearance.performanceMode || !cover || cover.width <= 0 || source.toString().length === 0) {
            return
        }
        heroFrom = cover.mapToItem(null, 0, 0, cover.width, cover.height)
        heroBaseSize = cover.width
        heroSource = source
        heroCircular = circular
        heroCover = cover
        heroFromRadius = cover.radius
        heroToRadius = Appearance.sizes.artworkRadius
        heroArmed = true
        heroExpiry.restart()
    }

    function launchReturn(from: rect, cover: var, source: url, circular: bool) {
        if (Appearance.performanceMode || !cover) {
            return
        }
        heroArmed = false
        heroExpiry.stop()
        heroFrom = from
        heroBaseSize = cover.width
        heroSource = source
        heroCircular = circular
        heroFromRadius = Appearance.sizes.artworkRadius
        heroToRadius = cover.radius
        heroReady = true
        heroTarget = cover
    }

    function claimHero(box: Item): bool {
        if (!heroArmed) {
            return false
        }
        heroArmed = false
        heroExpiry.stop()
        heroReady = false
        heroTarget = box
        return true
    }

    signal toastRequested(string message)
    signal burstRequested(Item item, string kind)
    signal createPlaylistRequested()
    signal settingsRequested()

    function burst(item: Item, kind: string) {
        if (item !== null && !Appearance.performanceMode && AppSettings.burstsEnabled) {
            burstRequested(item, kind)
        }
    }

    function showToast(message: string) {
        if (message && message.length > 0) {
            toastRequested(message)
        }
    }

    function goToAlbum() {
        immersiveOpen = false
        Backend.openNowAlbum()
    }

    function goToArtist(artistId: string, artistName: string) {
        immersiveOpen = false
        if (artistId && artistId.length > 0) {
            Backend.openArtist(artistId)
        } else {
            Backend.openNowArtist()
        }
    }
}
