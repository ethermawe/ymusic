pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Templates as T
import QtQuick.Window
import ymusic.ui

FocusScope {
    id: root
    focus: true

    property var selected: ({})
    property bool fetching: false
    property bool applying: false
    property string errorMessage: ""
    property bool settingsOpen: false
    onSettingsOpenChanged: {
        if (settingsOpen && !settingsPopup.opened) settingsPopup.open();
        else if (!settingsOpen && settingsPopup.opened) settingsPopup.close();
    }
    onVisibleChanged: {
        if (!visible) {
            if (settingsOpen) settingsOpen = false;
            waveAutoReturnTimer.stop();
            waveWheel.stopSmooth();
            waveTrackList.manualBrowsing = false;
        } else {
            if (root.groups.length === 0 && !root.fetching && Backend.loggedIn) {
                root.reload();
            }
            Qt.callLater(waveTrackList.follow, false);
        }
    }

    readonly property var groups: Backend.waveSettings.groups || []
    readonly property var wheelPresets: Backend.waveSettings.wheel || []
    readonly property bool inWave: Backend.tracks.currentIndex >= 0
    readonly property bool wavePlaying: inWave && Backend.playing
    readonly property bool compact: width < 820
    readonly property bool threeColumn: width >= 1120
    property int narrowRightTab: 0
    readonly property string activeWheelId: UiState.activeWaveWheelId
    readonly property Segment segWheel: Segment { text: "Колесо"; symbol: "explore" }
    readonly property Segment segQueue: Segment { text: "Поток"; symbol: "queue_music" }
    readonly property real topInset: Appearance.sizes.topBarHeight + 8
    readonly property real bottomInset: Appearance.sizes.playerBarClearance + 8
    readonly property real usableHeight: Math.max(320, height - topInset - bottomInset)
    readonly property real stageOrbDiameter: compact
        ? Math.min(340, Math.max(220, Math.min(usableHeight - 96, centerStage.width * 0.84)))
        : Math.min(480, Math.max(300, Math.min(usableHeight - 104, centerStage.width * 0.84)))
    readonly property bool showsRing: AppSettings.visualizersEnabled && AppSettings.waveVisualizer && !Appearance.performanceMode
    readonly property bool auroraActive: AppSettings.waveAurora && !Appearance.performanceMode
    readonly property bool showsOrbCover: AppSettings.waveOrbArtwork && root.inWave && Backend.hasCover
    property real auroraIdleTime: 0
    readonly property real innerOrbSize: showsRing ? stageOrbDiameter * ring.innerRadiusRatio : stageOrbDiameter * 0.76
    readonly property real beatEnergy: root.wavePlaying && !Appearance.reduceMotion && !Appearance.performanceMode
        ? Math.min(1.5, clock.energy.x * 0.65 + clock.energy.y * 0.35) : 0
    property real smoothMidEnergy: 0
    property real smoothOuterEnergy: 0
    Behavior on smoothMidEnergy {
        enabled: !root.wavePlaying && !Appearance.performanceMode
        NumberAnimation { duration: 260; easing.type: Easing.OutQuad }
    }
    Behavior on smoothOuterEnergy {
        enabled: !root.wavePlaying && !Appearance.performanceMode
        NumberAnimation { duration: 420; easing.type: Easing.OutQuad }
    }
    onWavePlayingChanged: {
        if (!wavePlaying) {
            smoothMidEnergy = 0;
            smoothOuterEnergy = 0;
        }
    }
    readonly property real orbBeatScale: 1.0 + root.beatEnergy * 0.048
    property real orbVisualScale: coreMouse.pressed ? 0.93 : (coreHover.hovered ? 1.05 : 1.0)
    Behavior on orbVisualScale { enabled: !Appearance.performanceMode; Bounce {} }

    readonly property bool changed: JSON.stringify(selected) !== JSON.stringify(Backend.waveSettings.selected || {})
    readonly property int activeFilterCount: Object.keys(selected).length

    readonly property color accentPrimary: (inWave && PlayerStyle.palette.length > 0)
        ? PlayerStyle.primary : Appearance.colors.primary
    readonly property color accentSecondary: (inWave && PlayerStyle.palette.length > 1)
        ? PlayerStyle.secondary : Appearance.colors.tertiary

    readonly property var activeFilterItems: {
        const out = [];
        const sel = root.selected || {};
        const grps = root.groups || [];
        for (let i = 0; i < grps.length; ++i) {
            const g = grps[i];
            const chosenSeed = sel[g.key];
            if (!chosenSeed) continue;
            const choices = g.choices || [];
            for (let j = 0; j < choices.length; ++j) {
                if (choices[j].seed === chosenSeed) {
                    out.push({ key: g.key, name: choices[j].name, seed: chosenSeed });
                    break;
                }
            }
        }
        return out;
    }

    readonly property var wheelDisplayItems: {
        const wheel = root.wheelPresets || [];
        const out = [];
        if (wheel.length > 0) {
            for (let i = 0; i < wheel.length && out.length < 30; ++i) {
                const item = wheel[i];
                if (!item || !item.id || !item.name) continue;
                const et = String(item.entity_type || "");
                let sub = String(item.description || "");
                if (et === "artist") sub = "Артист";
                else if (et === "album") sub = "Альбом";
                else if (et === "playlist") sub = "Плейлист";
                out.push({
                    isWheel: true,
                    id: String(item.id),
                    name: String(item.name),
                    subtitle: sub,
                    style: String(item.style || ""),
                    entityType: et,
                    coverUrl: String(item.cover_url || ""),
                    accentColor: String(item.color || ""),
                    key: "",
                    seed: ""
                });
            }
            if (out.length > 0) return out;
        }
        const grps = root.groups || [];
        for (let gIdx = 0; gIdx < grps.length && out.length < 24; ++gIdx) {
            const g = grps[gIdx];
            const choices = g.choices || [];
            for (let cIdx = 0; cIdx < choices.length && out.length < 24; ++cIdx) {
                const c = choices[cIdx];
                if (!c || !c.name || !c.seed) continue;
                out.push({
                    isWheel: false,
                    id: "",
                    name: String(c.name),
                    subtitle: String(g.name || ""),
                    style: "",
                    entityType: "",
                    coverUrl: "",
                    accentColor: "",
                    key: String(g.key || ""),
                    seed: String(c.seed)
                });
            }
        }
        return out;
    }

    function wheelShapeFor(index: int): string {
        const shapes = ["cookie9", "sunny", "clover4", "softBurst", "flower", "gem", "puffy"];
        return shapes[index % shapes.length];
    }

    function wheelSymbolFor(item): string {
        if (!item) return "explore";
        if (item.entityType === "artist") return "artists";
        const lower = String(item.name || "").toLowerCase();
        if (lower.indexOf("встряхн") >= 0) return "shuffle";
        if (lower.indexOf("привычн") >= 0 || lower.indexOf("назад") >= 0) return "history";
        const syms = ["auto_awesome", "bolt", "music_note", "explore"];
        let hash = 0;
        for (let i = 0; i < lower.length; ++i) hash += lower.charCodeAt(i);
        return syms[hash % syms.length];
    }

    function wheelTintColor(rawColor: string, fallback: color): color {
        const trimmed = String(rawColor || "").trim();
        if (!/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(trimmed)) {
            return fallback;
        }
        const base = Appearance.colors.surfaceContainerHighest;
        const accent = Qt.color(trimmed);
        const k = Appearance.colors.dark ? 0.28 : 0.20;
        return Qt.rgba(
            base.r * (1 - k) + accent.r * k,
            base.g * (1 - k) + accent.g * k,
            base.b * (1 - k) + accent.b * k,
            1.0
        );
    }

    Keys.onEscapePressed: (event) => {
        if (root.settingsOpen) {
            root.settingsOpen = false;
            event.accepted = true;
        }
    }

    function select(key: string, seed: string) {
        const next = Object.assign({}, selected);
        if (seed.length > 0) next[key] = seed;
        else delete next[key];
        selected = next;
    }

    function selectAndApply(key: string, seed: string) {
        UiState.activeWaveWheelId = "";
        select(key, seed);
        applying = true;
        errorMessage = "";
        Backend.feature({action: "wave_apply", selected: selected});
    }

    function applyWheelPreset(presetId: string) {
        if (!presetId || presetId.length === 0) return;
        UiState.activeWaveWheelId = (presetId === "user:onyourwave" || presetId.indexOf("diversity:reshuffle") === 0)
            ? ""
            : presetId;
        applying = true;
        errorMessage = "";
        Backend.feature({action: "wave_wheel_apply", id: presetId});
    }

    function reload() {
        if (!Backend.loggedIn) {
            fetching = false;
            return;
        }
        fetching = true;
        errorMessage = "";
        Backend.feature({action: "wave_settings"});
    }

    function toggleWavePlayback() {
        if (root.inWave) Backend.toggle();
        else if (Backend.tracks.count > 0) Backend.play(0);
        else Backend.startWave();
    }

    Component.onCompleted: {
        selected = Object.assign({}, Backend.waveSettings.selected || {});
        if (Backend.loggedIn && root.groups.length === 0) {
            reload();
        }
    }

    Connections {
        target: Backend
        function onAuthChanged() {
            if (!Backend.loggedIn) {
                UiState.activeWaveWheelId = "";
            } else if (root.groups.length === 0 && !root.fetching) {
                root.reload();
            }
        }
        function onFeaturesChanged() {
            if (root.groups.length > 0 && root.fetching) {
                root.fetching = false;
            }
        }
    }

    BackdropClock {
        id: clock
        running: root.wavePlaying && root.visible && !Appearance.reduceMotion && !Appearance.performanceMode
        playing: root.wavePlaying
        reactivity: AppSettings.waveReactivity
        onFrame: {
            if (!root.wavePlaying || Appearance.reduceMotion || Appearance.performanceMode) return;
            const targetMid = Math.min(1.5, clock.energy.z * 0.45 + clock.energy.w * 0.55);
            const targetOuter = Math.min(1.5, clock.lead * 0.55 + clock.energy.w * 0.45);
            root.smoothMidEnergy += (targetMid - root.smoothMidEnergy) * 0.22;
            root.smoothOuterEnergy += (targetOuter - root.smoothOuterEnergy) * 0.09;
        }
    }

    FrameAnimation {
        running: root.visible && root.auroraActive && !root.wavePlaying && !Appearance.reduceMotion
        onTriggered: root.auroraIdleTime += frameTime * 0.65
    }

    function paletteShade(index: int, fallback: color): color {
        const pal = PlayerStyle.palette;
        if (root.inWave && pal && pal.length > 0) {
            return pal[index % pal.length];
        }
        return fallback;
    }

    Image {
        id: waveBackdropSource
        width: 32
        height: 32
        source: AppSettings.coversEnabled && root.inWave && Backend.hasCover ? Backend.nowCover : ""
        sourceSize: Qt.size(32, 32)
        smooth: true
        asynchronous: true
    }

    ShaderEffectSource {
        id: waveBackdropTex
        width: 32
        height: 32
        sourceItem: waveBackdropSource
        hideSource: true
        visible: false
        smooth: true
        live: !root.auroraActive && root.visible && waveBackdropSource.status === Image.Ready
    }

    // Horizontal blur pass so artwork_backdrop's vertical blur does not leave vertical stripes
    ShaderEffect {
        id: waveBackdropHoriz
        width: 32
        height: 32
        visible: !root.auroraActive && waveBackdropSource.status === Image.Ready
        property variant source: waveBackdropTex
        property vector2d texelStep: Qt.vector2d(1.0 / 32.0, 0.0)
        property real sigma: 4.5
        fragmentShader: "qrc:/shaders/backdrop_blur.frag.qsb"
    }

    ShaderEffectSource {
        id: waveBackdropHorizTex
        width: 32
        height: 32
        sourceItem: waveBackdropHoriz
        hideSource: true
        visible: false
        smooth: true
        textureSize: Qt.size(32, 32)
        live: !root.auroraActive && root.visible && waveBackdropSource.status === Image.Ready
    }

    // Ambient cover wash matching HomeView spotlight card
    ShaderEffect {
        anchors.fill: parent
        property variant source: waveBackdropHorizTex
        property size itemSize: Qt.size(width, height)
        property real radius: Appearance.rounding.large
        fragmentShader: "qrc:/shaders/artwork_backdrop.frag.qsb"
        visible: !root.auroraActive && waveBackdropSource.status === Image.Ready
        opacity: 0.24
    }

    // 3D silk-plasma sphere + acoustic wave fronts spanning behind the split stage
    ShaderEffect {
        id: waveAurora
        anchors.fill: parent
        visible: root.auroraActive
        fragmentShader: "qrc:/shaders/wave_aurora.frag.qsb"
        // Render soft aura at 0.5x resolution with bilinear upscale (4x lower GPU/CPU load)
        layer.enabled: root.auroraActive && root.visible && width > 64 && height > 64
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.round(width * 0.5)), Math.max(1, Math.round(height * 0.5)))

        property size itemSize: Qt.size(width, height)
        property point orbCenter: Qt.point(
            splitContainer.x + centerStage.x + orbColumn.x + coreStage.x + coreStage.width * 0.5,
            splitContainer.y + centerStage.y + orbColumn.y + coreStage.y + coreStage.height * 0.5
        )
        property real radius: 0
        property real time: Appearance.reduceMotion ? 0 : (clock.time + root.auroraIdleTime)
        property vector4d energy: root.wavePlaying ? clock.energy : Qt.vector4d(0, 0, 0, 0)
        property real lead: root.wavePlaying ? clock.lead : 0
        property real waveActive: root.wavePlaying ? 1.0 : 0.0
        Behavior on waveActive {
            enabled: !Appearance.reduceMotion
            NumberAnimation { duration: 480; easing.type: Easing.InOutQuad }
        }
        property color bgColor: Appearance.colors.layer1
        property color c0: root.paletteShade(0, Appearance.colors.primary)
        property color c1: root.paletteShade(1, Appearance.colors.tertiary)
        property color c2: root.paletteShade(2, Appearance.colors.secondary)
        property real orbSize: (coreButton.width * 0.5) * root.orbVisualScale
        property real tintStrength: AppSettings.visualizersEnabled ? 0.95 : 0.72
        property real hasCover: root.showsOrbCover ? 1.0 : 0.0
        Behavior on hasCover {
            enabled: !Appearance.reduceMotion
            NumberAnimation { duration: 280; easing.type: Easing.InOutQuad }
        }
    }

    component Chip: Button {
        id: chip
        property bool chosen: false
        implicitHeight: 36
        implicitWidth: chipRow.implicitWidth + (chip.chosen ? 24 : 28)
        leftPadding: chip.chosen ? 11 : 14
        rightPadding: 14
        hoverEnabled: true
        opacity: enabled ? 1 : 0.5
        scale: down ? 0.95 : (hovered ? 1.03 : 1)
        Behavior on scale { enabled: !Appearance.performanceMode; Bounce {} }

        contentItem: Row {
            id: chipRow
            spacing: 6
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.chosen
                text: "check"
                iconSize: 16
                fill: 1
                color: Appearance.colors.onPrimary
            }
            StyledText {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: chip.text
                font.pixelSize: Appearance.fontSize.smaller
                font.weight: chip.chosen ? Font.DemiBold : Font.Medium
                color: chip.chosen ? Appearance.colors.onPrimary : Appearance.colors.onSurface
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
            }
        }
        background: Rectangle {
            radius: 18
            color: chip.chosen
                ? Appearance.colors.primary
                : (chip.hovered
                    ? Qt.rgba(Appearance.colors.surfaceContainerHighest.r,
                              Appearance.colors.surfaceContainerHighest.g,
                              Appearance.colors.surfaceContainerHighest.b, 0.92)
                    : Qt.rgba(Appearance.colors.surfaceContainerHigh.r,
                              Appearance.colors.surfaceContainerHigh.g,
                              Appearance.colors.surfaceContainerHigh.b, 0.72))
            border.width: chip.visualFocus ? 2 : 1
            border.color: chip.visualFocus
                ? Appearance.colors.primary
                : Qt.rgba(Appearance.colors.outlineVariant.r,
                          Appearance.colors.outlineVariant.g,
                          Appearance.colors.outlineVariant.b, 0.45)
            Behavior on color { ElementMoveFastColor {} }
        }
    }

    component WaveQueueItem: T.AbstractButton {
        id: qItem

        required property int index
        required property var model

        readonly property string trackId: model ? String(model.id || "") : ""
        readonly property string title: model ? String(model.title || "") : ""
        readonly property string artists: model ? String(model.artists || "") : ""
        readonly property string duration: model ? String(model.duration || "") : ""
        readonly property url coverUrl: (model && model.hasCover && model.coverUrl) ? model.coverUrl : ""
        readonly property bool isCurrent: Boolean(model?.isCurrent)
        readonly property bool liked: Boolean(model?.liked)
        readonly property bool available: model?.available === undefined ? true : Boolean(model.available)

        readonly property int itemRadius: Math.max(8, Math.round(14 * AppSettings.roundingScale))
        readonly property int artRadius: Math.max(6, Math.round(9 * AppSettings.roundingScale))

        implicitHeight: 54
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        opacity: available ? 1.0 : 0.45

        onClicked: {
            if (qItem.isCurrent) Backend.toggle();
            else Backend.play(qItem.index);
        }

        background: Rectangle {
            radius: qItem.itemRadius
            color: qItem.isCurrent
                ? Appearance.colors.secondaryContainer
                : (qItem.hovered ? Appearance.colors.layer1Hover : "transparent")
            border.width: qItem.visualFocus ? 2 : 0
            border.color: Appearance.colors.primary

            Behavior on color { ElementMoveFastColor {} }
        }

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 10
            anchors.topMargin: 6
            anchors.bottomMargin: 6
            spacing: 10
            scale: qItem.down ? 0.985 : 1.0

            Behavior on scale {
                enabled: !Appearance.performanceMode
                NumberAnimation { duration: Appearance.duration(120); easing.type: Easing.OutCubic }
            }

            Item {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 42

                ArtworkImage {
                    anchors.fill: parent
                    radius: qItem.artRadius
                    source: qItem.coverUrl
                    placeholderSymbol: "music_note"
                    fallbackKey: qItem.title
                }

                Rectangle {
                    anchors.fill: parent
                    radius: qItem.artRadius
                    color: Qt.rgba(0, 0, 0, 0.42)
                    opacity: (qItem.hovered || (qItem.isCurrent && Backend.playing)) ? 1.0 : 0.0

                    Behavior on opacity {
                        NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                    }

                    CompactMeter {
                        anchors.centerIn: parent
                        active: visible && root.visible
                        width: 30
                        height: 34
                        visible: qItem.isCurrent && Backend.playing && !qItem.hovered && !Appearance.reduceMotion
                            && AppSettings.visualizersEnabled && AppSettings.playerBarVisualizer
                    }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: (qItem.isCurrent && Backend.playing) ? "pause" : "play_arrow"
                        iconSize: 20
                        fill: 1
                        color: "white"
                        visible: qItem.hovered || !Backend.playing || Appearance.reduceMotion
                            || !AppSettings.visualizersEnabled || !AppSettings.playerBarVisualizer
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: qItem.title
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: qItem.isCurrent ? Font.DemiBold : Font.Medium
                    color: qItem.isCurrent ? Appearance.colors.onSecondaryContainer : Appearance.colors.onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: qItem.artists
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: qItem.isCurrent
                        ? Qt.alpha(Appearance.colors.onSecondaryContainer, 0.78)
                        : Appearance.colors.onSurfaceVariant
                }
            }

            Item {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 28

                IconButton {
                    anchors.centerIn: parent
                    opacity: (qItem.hovered || qItem.liked) ? 1.0 : 0.0
                    visible: opacity > 0.01
                    enabled: qItem.hovered || qItem.liked
                    variant: IconButton.Standard
                    size: 28
                    iconSize: 16
                    symbol: qItem.liked ? "favorite" : "favorite_border"
                    toggled: qItem.liked
                    iconColor: qItem.liked
                        ? Appearance.colors.primary
                        : (qItem.isCurrent ? Appearance.colors.onSecondaryContainer : Appearance.colors.onSurfaceVariant)
                    tooltip: qItem.liked ? qsTr("Убрать из Мне нравится") : qsTr("Мне нравится")
                    onClicked: Backend.toggleLike(qItem.index)

                    Behavior on opacity {
                        NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                    }
                }

                StyledText {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: (qItem.hovered || qItem.liked) ? 0.0 : 1.0
                    visible: opacity > 0.01 && text.length > 0
                    text: qItem.duration
                    tabularNumbers: true
                    font.pixelSize: 12
                    color: qItem.isCurrent
                        ? Qt.alpha(Appearance.colors.onSecondaryContainer, 0.72)
                        : Appearance.colors.onSurfaceVariant

                    Behavior on opacity {
                        NumberAnimation { duration: Appearance.duration(140); easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: (eventPoint) => {
                const win = qItem.Window.window;
                if (!win || qItem.trackId.length === 0) return;
                const pt = qItem.mapToItem(win.contentItem, eventPoint.position.x, eventPoint.position.y);
                Backend.requestTrackMenu(qItem.trackId, qItem.title, true, pt.x, pt.y);
            }
        }
    }

    // 3-Zone Orbital Stage (Attached Left Drop Queue · Living Wave Orb · Wave Wheel Arc)
    Item {
        id: splitContainer
        anchors.fill: parent
        anchors.topMargin: root.threeColumn ? 0 : root.topInset
        anchors.bottomMargin: root.threeColumn ? 0 : root.bottomInset
        anchors.leftMargin: root.threeColumn ? 0 : Appearance.sizes.pageMargin
        anchors.rightMargin: Appearance.sizes.pageMargin

        readonly property int gap: root.compact ? 12 : 20
        readonly property int queueWidth: root.threeColumn
            ? Math.min(352, Math.max(276, Math.round(width * 0.265)))
            : Math.min(400, Math.max(270, Math.round(width * 0.44)))
        readonly property int wheelWidth: root.threeColumn
            ? Math.min(340, Math.max(264, Math.round(width * 0.265)))
            : queueWidth

        SegmentedControl {
            id: narrowSwitch
            visible: !root.threeColumn
            x: splitContainer.width - splitContainer.queueWidth
            y: 0
            width: splitContainer.queueWidth
            segmentWidth: Math.floor((splitContainer.queueWidth - 8) / 2)
            segments: [root.segWheel, root.segQueue]
            currentIndex: root.narrowRightTab
            onActivated: idx => root.narrowRightTab = idx
        }

        // Concave top-left liquid fillet connecting the queue drop to the sidebar frame
        Item {
            id: dropTopFillet
            visible: root.threeColumn
            x: 0
            y: leftQueuePane.y - leftQueuePane.dropFillet
            width: leftQueuePane.dropFillet
            height: leftQueuePane.dropFillet
            clip: true
            z: leftQueuePane.z

            Rectangle {
                x: -leftQueuePane.dropFillet
                y: -2 * leftQueuePane.dropFillet
                width: 4 * leftQueuePane.dropFillet
                height: 4 * leftQueuePane.dropFillet
                radius: 2 * leftQueuePane.dropFillet
                color: "transparent"
                border.width: leftQueuePane.dropFillet
                border.color: Appearance.colors.layer0
            }
        }

        // Concave bottom-left liquid fillet connecting the queue drop to the sidebar frame
        Item {
            id: dropBottomFillet
            visible: root.threeColumn
            x: 0
            y: leftQueuePane.y + leftQueuePane.height
            width: leftQueuePane.dropFillet
            height: leftQueuePane.dropFillet
            clip: true
            z: leftQueuePane.z

            Rectangle {
                x: -leftQueuePane.dropFillet
                y: -leftQueuePane.dropFillet
                width: 4 * leftQueuePane.dropFillet
                height: 4 * leftQueuePane.dropFillet
                radius: 2 * leftQueuePane.dropFillet
                color: "transparent"
                border.width: leftQueuePane.dropFillet
                border.color: Appearance.colors.layer0
            }
        }

        // ====================================================================
        // LEFT COLUMN (or Tab 1 when narrow): Attached Drop Queue Drawer
        // ====================================================================
        Rectangle {
            id: leftQueuePane
            readonly property int dropFillet: Math.max(16, Math.round(28 * AppSettings.roundingScale))
            readonly property int dropRightRadius: Math.max(16, Math.round(32 * AppSettings.roundingScale))

            x: root.threeColumn ? 0 : (splitContainer.width - width)
            y: root.threeColumn
                ? Math.max(dropFillet + 4, root.topInset - 20)
                : (narrowSwitch.height + 10)
            width: splitContainer.queueWidth
            height: root.threeColumn
                ? Math.max(220, splitContainer.height - y - Math.max(dropFillet + 4, root.bottomInset - 28))
                : (splitContainer.height - y)
            visible: root.threeColumn || root.narrowRightTab === 1
            topLeftRadius: root.threeColumn ? 0 : 22
            bottomLeftRadius: root.threeColumn ? 0 : 22
            topRightRadius: root.threeColumn ? dropRightRadius : 22
            bottomRightRadius: root.threeColumn ? dropRightRadius : 22
            color: root.threeColumn
                ? Appearance.colors.layer0
                : Qt.rgba(Appearance.colors.surfaceContainerLow.r,
                          Appearance.colors.surfaceContainerLow.g,
                          Appearance.colors.surfaceContainerLow.b, 0.56)
            border.width: root.threeColumn ? 0 : 1
            border.color: Qt.rgba(Appearance.colors.outlineVariant.r,
                                  Appearance.colors.outlineVariant.g,
                                  Appearance.colors.outlineVariant.b, 0.25)

            // Queue Header + Quick Wave Feedback Buttons
            Item {
                id: queueHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 16
                anchors.leftMargin: 18
                anchors.rightMargin: 14
                height: 36

                // Quick Wave Actions (Dislike / Like / Next)
                Row {
                    id: headerActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    IconButton {
                        symbol: "thumb_down"
                        size: 32
                        iconSize: 17
                        tooltip: "Меньше такого"
                        enabled: root.inWave
                        onClicked: Backend.dislikeNow()
                    }
                    IconButton {
                        symbol: Backend.nowLiked && root.inWave ? "favorite" : "favorite_border"
                        size: 32
                        iconSize: 18
                        toggled: Backend.nowLiked && root.inWave
                        burst: "hearts"
                        tooltip: "Мне нравится"
                        enabled: root.inWave
                        onClicked: Backend.toggleNowLike()
                    }
                    TransportButton {
                        symbol: "skip_next"
                        size: 32
                        iconSize: 20
                        iconColor: Appearance.colors.primary
                        effect: TransportButton.NudgeRight
                        hoverShape: "pill"
                        tooltip: "Следующий трек"
                        enabled: root.inWave
                        onClicked: Backend.next()
                    }
                }

                TitleText {
                    anchors.left: parent.left
                    anchors.right: headerActions.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Поток"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            // Fixed-height scrollable track list with soft top/bottom edge fade
            Item {
                anchors.top: queueHeader.bottom
                anchors.topMargin: 6
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.bottomMargin: 12

                ListView {
                    id: waveTrackList
                    anchors.fill: parent
                    topMargin: 14
                    bottomMargin: 14
                    spacing: 2
                    clip: true
                    reuseItems: true
                    boundsBehavior: Flickable.StopAtBounds
                    maximumFlickVelocity: 5000
                    flickDeceleration: 2400
                    model: root.visible ? Backend.tracks : null

                    property bool autoScrolling: false
                    property bool manualBrowsing: false
                    property bool scrolledAway: false

                    FastWheel {
                        id: waveWheel
                        target: waveTrackList
                        onWheelScrolled: {
                            waveScroll.stop();
                            waveTrackList.manualBrowsing = true;
                            waveTrackList.scheduleAutoReturn();
                        }
                    }

                    HoverHandler {
                        id: wavePointerActivity
                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        property real lastX: -1
                        property real lastY: -1
                        onHoveredChanged: {
                            if (hovered && waveTrackList.manualBrowsing) {
                                lastX = point.position.x;
                                lastY = point.position.y;
                                waveTrackList.scheduleAutoReturn();
                            }
                        }
                        onPointChanged: {
                            if (!hovered || !waveTrackList.manualBrowsing) return;
                            const dx = point.position.x - lastX;
                            const dy = point.position.y - lastY;
                            if (dx * dx + dy * dy >= 4) {
                                lastX = point.position.x;
                                lastY = point.position.y;
                                waveTrackList.scheduleAutoReturn();
                            }
                        }
                    }

                    Timer {
                        id: waveAutoReturnTimer
                        interval: 5000
                        repeat: false
                        onTriggered: {
                            if (!waveTrackList.manualBrowsing || !root.inWave || !root.visible || Backend.tracks.count === 0) {
                                return;
                            }
                            if (waveTrackList.dragging || waveTrackList.moving || waveBar.pressed
                                    || waveWheel.activeFlick === waveTrackList
                                    || wavePointerActivity.point.pressedButtons !== Qt.NoButton) {
                                waveAutoReturnTimer.restart();
                                return;
                            }
                            waveTrackList.resumeFollowing();
                        }
                    }

                    function scheduleAutoReturn() {
                        if (manualBrowsing && root.inWave && root.visible && Backend.tracks.count > 0 && !dragging && !waveBar.pressed) {
                            waveAutoReturnTimer.restart();
                        }
                    }

                    function resumeFollowing() {
                        waveAutoReturnTimer.stop();
                        manualBrowsing = false;
                        follow(true);
                    }

                    function updateScrolledAway() {
                        const index = Backend.tracks.currentIndex;
                        if (!root.inWave || index < 0 || index >= Backend.tracks.count) {
                            scrolledAway = false;
                            return;
                        }
                        const item = waveTrackList.itemAtIndex(index);
                        if (!item) {
                            scrolledAway = true;
                            return;
                        }
                        const viewTop = waveTrackList.contentY + 8;
                        const viewBottom = waveTrackList.contentY + waveTrackList.height - 8;
                        scrolledAway = (item.y + item.height) < viewTop || item.y > viewBottom;
                    }

                    function follow(animated: bool) {
                        if (manualBrowsing || !root.visible) {
                            updateScrolledAway();
                            return;
                        }
                        waveWheel.stopSmooth();
                        const index = Backend.tracks.currentIndex;
                        if (!root.inWave || index < 0 || index >= Backend.tracks.count) {
                            updateScrolledAway();
                            return;
                        }
                        let item = waveTrackList.itemAtIndex(index);
                        if (!item) {
                            waveScroll.stop();
                            autoScrolling = true;
                            waveTrackList.positionViewAtIndex(index, ListView.Beginning);
                            autoScrolling = false;
                            item = waveTrackList.itemAtIndex(index);
                            if (!item) {
                                updateScrolledAway();
                                return;
                            }
                        }
                        const minY = waveTrackList.originY - waveTrackList.topMargin;
                        const maxY = Math.max(minY,
                            waveTrackList.contentHeight + waveTrackList.originY - waveTrackList.height + waveTrackList.bottomMargin);
                        const anchorOffset = Math.min(72, Math.max(0, waveTrackList.height * 0.22));
                        const target = Math.max(minY, Math.min(item.y - anchorOffset, maxY));
                        waveScroll.stop();
                        if (animated && !Appearance.performanceMode && !Appearance.reduceMotion
                                && Math.abs(target - waveTrackList.contentY) >= 2) {
                            waveScroll.from = waveTrackList.contentY;
                            waveScroll.to = target;
                            waveScroll.start();
                            return;
                        }
                        autoScrolling = true;
                        waveTrackList.contentY = target;
                        autoScrolling = false;
                        updateScrolledAway();
                    }

                    NumberAnimation {
                        id: waveScroll
                        target: waveTrackList
                        property: "contentY"
                        duration: 380
                        easing.type: Easing.OutCubic
                        onStopped: waveTrackList.updateScrolledAway()
                    }

                    onDraggingChanged: {
                        if (dragging) {
                            waveScroll.stop();
                            manualBrowsing = true;
                            waveAutoReturnTimer.stop();
                        } else {
                            scheduleAutoReturn();
                        }
                    }

                    onContentYChanged: {
                        if (!autoScrolling && !waveScroll.running
                                && (moving || dragging || waveBar.pressed || waveWheel.activeFlick === waveTrackList)) {
                            manualBrowsing = true;
                            if (!dragging && !waveBar.pressed) {
                                scheduleAutoReturn();
                            }
                        }
                        updateScrolledAway();
                    }

                    onHeightChanged: Qt.callLater(waveTrackList.follow, false)

                    Connections {
                        target: Backend.tracks
                        function onCurrentIndexChanged() {
                            if (!waveTrackList.manualBrowsing) {
                                Qt.callLater(waveTrackList.follow, true);
                            } else {
                                waveTrackList.updateScrolledAway();
                            }
                        }
                        function onCountChanged() {
                            Qt.callLater(waveTrackList.updateScrolledAway);
                        }
                    }

                    ScrollBar.vertical: StyledScrollBar {
                        id: waveBar
                        onPressedChanged: {
                            if (pressed) {
                                waveScroll.stop();
                                waveTrackList.manualBrowsing = true;
                                waveAutoReturnTimer.stop();
                            } else {
                                waveTrackList.scheduleAutoReturn();
                            }
                        }
                    }

                    layer.enabled: true
                    layer.effect: ShaderEffect {
                        property variant source
                        property real edge: 0.025
                        fragmentShader: "qrc:/shaders/edge_fade.frag.qsb"
                    }

                    delegate: WaveQueueItem {
                        width: waveTrackList.width
                    }
                }

                Rectangle {
                    id: waveJumpPill
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 12
                    anchors.bottomMargin: 10
                    z: 5
                    height: 28
                    radius: 14
                    width: waveJumpText.implicitWidth + 22
                    Reveal.shown: root.inWave && waveTrackList.scrolledAway && Backend.tracks.count > 0
                    Reveal.scaleFrom: 0.85
                    color: waveJumpMouse.containsMouse
                        ? Appearance.colors.primary
                        : Appearance.colors.surfaceContainerHighest
                    border.width: 1
                    border.color: waveJumpMouse.containsMouse
                        ? Appearance.colors.primary
                        : Appearance.colors.outlineVariant

                    Behavior on color { ElementMoveFastColor {} }
                    Behavior on border.color { ElementMoveFastColor {} }

                    StyledText {
                        id: waveJumpText
                        anchors.centerIn: parent
                        text: "К текущему"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: waveJumpMouse.containsMouse ? Appearance.colors.onPrimary : Appearance.colors.onSurface
                    }

                    MouseArea {
                        id: waveJumpMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: waveTrackList.resumeFollowing()
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 12
                    visible: Backend.tracks.count === 0 && Backend.listLoading
                    LoadingSpinner { anchors.horizontalCenter: parent.horizontalCenter }
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Подбираем треки…"
                        color: Appearance.colors.onSurfaceVariant
                    }
                }

                EmptyState {
                    anchors.centerIn: parent
                    width: Math.min(320, parent.width - 24)
                    visible: Backend.tracks.count === 0 && !Backend.listLoading
                    symbol: "my_wave"
                    title: "Поток готов к запуску"
                    description: "Нажмите на сферу справа, чтобы запустить Мою волну"
                }
            }
        }

        // ====================================================================
        // CENTER STAGE: Living Wave Orb + Backdrop Shapes + Controls
        // ====================================================================
        Item {
            id: centerStage
            x: root.threeColumn ? (splitContainer.queueWidth + splitContainer.gap) : 0
            y: root.threeColumn ? root.topInset : 0
            width: root.threeColumn
                ? Math.max(260, splitContainer.width - splitContainer.queueWidth - splitContainer.wheelWidth - splitContainer.gap * 2)
                : Math.max(260, splitContainer.width - splitContainer.queueWidth - splitContainer.gap)
            height: root.threeColumn
                ? Math.max(200, splitContainer.height - root.topInset - root.bottomInset)
                : splitContainer.height

            // Expressive M3 shapes framing the open center stage (kept cleanly in-bounds)
            Item {
                id: waveM3Backdrop
                anchors.fill: parent
                visible: !AppSettings.noShapes

                readonly property var shapeSpecs: [
                    { nx: 0.12, ny: 0.16, sizeRatio: 0.19, shape: "clover4",    tone: 0, alpha: 0.22, angle: 18,  pace: 14 },
                    { nx: 0.86, ny: 0.17, sizeRatio: 0.22, shape: "sunny",      tone: 1, alpha: 0.20, angle: 42,  pace: -16 },
                    { nx: 0.90, ny: 0.56, sizeRatio: 0.16, shape: "cookie9",    tone: 2, alpha: 0.22, angle: 110, pace: 18 },
                    { nx: 0.10, ny: 0.78, sizeRatio: 0.21, shape: "softBurst",  tone: 1, alpha: 0.20, angle: 205, pace: -13 },
                    { nx: 0.82, ny: 0.86, sizeRatio: 0.24, shape: "flower",     tone: 0, alpha: 0.22, angle: 280, pace: 12 },
                    { nx: 0.24, ny: 0.44, sizeRatio: 0.13, shape: "gem",        tone: 2, alpha: 0.18, angle: 65,  pace: 21 },
                    { nx: 0.74, ny: 0.36, sizeRatio: 0.14, shape: "puffy",      tone: 0, alpha: 0.18, angle: 150, pace: -19 }
                ]

                function shapeTint(toneIdx: int, alphaVal: real): color {
                    const c = toneIdx === 0
                        ? root.accentPrimary
                        : (toneIdx === 1 ? root.accentSecondary : Appearance.colors.tertiary);
                    const scaled = Appearance.colors.dark ? alphaVal : alphaVal * 0.46;
                    return Qt.alpha(c, scaled);
                }

                Repeater {
                    model: AppSettings.noShapes ? 0 : waveM3Backdrop.shapeSpecs.length

                    MaterialShape {
                        required property int index
                        readonly property var spec: waveM3Backdrop.shapeSpecs[index]
                        readonly property real baseDim: Math.min(centerStage.width, centerStage.height)

                        width: Math.max(76, Math.round(baseDim * spec.sizeRatio))
                        height: width
                        x: spec.nx * centerStage.width - width * 0.5
                        y: spec.ny * centerStage.height - height * 0.5
                        shape: spec.shape
                        color: waveM3Backdrop.shapeTint(spec.tone, spec.alpha)
                        spinAngle: spec.angle
                        spinRate: Appearance.reduceMotion ? 0 : spec.pace
                    }
                }
            }

            // Outer ambient halo decoupled from orb scale: blooms lazily from vocal/lead bands
            ArtworkGlow {
                id: outerWaveGlow
                visible: !root.auroraActive
                x: orbColumn.x + coreStage.x + (coreStage.width - width) * 0.5
                y: orbColumn.y + coreStage.y + (coreStage.height - height) * 0.5
                width: root.stageOrbDiameter * 1.24
                height: width
                intensity: root.wavePlaying ? (0.16 + root.smoothOuterEnergy * 0.16) : 0.12
                glowRadius: 96
                cornerRadius: width / 2
                circular: true
                primary: root.accentSecondary
                secondary: Appearance.colors.tertiary
                scale: root.wavePlaying && !Appearance.reduceMotion && !Appearance.performanceMode
                    ? 1.0 + root.smoothOuterEnergy * 0.16 + 0.03 * Math.sin(clock.time * 1.2) : 1.0
                rotation: root.wavePlaying && !Appearance.reduceMotion && !Appearance.performanceMode
                    ? (clock.time * 8) % 360 : 0
            }

            // Mid halo: reacts smoothly to upper-bass / vocal with gentle counter-rotation
            ArtworkGlow {
                id: innerWaveGlow
                visible: !root.auroraActive
                x: orbColumn.x + coreStage.x + (coreStage.width - width) * 0.5
                y: orbColumn.y + coreStage.y + (coreStage.height - height) * 0.5
                width: root.innerOrbSize * 1.08
                height: width
                intensity: root.wavePlaying ? (0.34 + root.smoothMidEnergy * 0.18) : 0.22
                glowRadius: 54
                cornerRadius: width / 2
                circular: true
                primary: root.accentPrimary
                secondary: root.accentSecondary
                scale: root.wavePlaying && !Appearance.reduceMotion && !Appearance.performanceMode
                    ? 1.0 + root.smoothMidEnergy * 0.08 : 1.0
                rotation: root.wavePlaying && !Appearance.reduceMotion && !Appearance.performanceMode
                    ? (clock.time * -12) % 360 : 0
            }

            Column {
                id: orbColumn
                anchors.centerIn: parent
                width: parent.width
                spacing: root.compact ? 18 : 26

                // 1. Immersive-style Wave Orb + Ring Spectrum
                Item {
                    id: coreStage
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.stageOrbDiameter
                    height: root.stageOrbDiameter
                    scale: root.orbVisualScale * root.orbBeatScale

                    transform: Scale {
                        id: orbPop
                        origin.x: coreStage.width / 2
                        origin.y: coreStage.height / 2
                    }

                    Connections {
                        target: Backend
                        function onNowPlayingChanged() {
                            if (root.inWave && !Appearance.performanceMode) {
                                orbPopIn.restart();
                            }
                        }
                    }

                    NumberAnimation {
                        id: orbPopIn
                        target: orbPop
                        properties: "xScale,yScale"
                        from: 0.9
                        to: 1
                        duration: 640
                        easing.type: Easing.OutBack
                        easing.overshoot: 2
                    }

                    SpectrumView {
                        id: ring
                        anchors.fill: parent
                        Reveal.shown: root.showsRing && root.wavePlaying
                        kind: SpectrumView.Ring
                        wave: AppSettings.waveVisualizerShape === "wave"
                        sensitivity: AppSettings.waveVisualizerSensitivity
                        active: root.visible && root.wavePlaying && root.showsRing
                        cutWaves: orbCover.showsSquiggle ? orbCover.squiggleWaves : 0
                        cutRadius: orbCover.squiggleMiddle
                        cutAmplitude: orbCover.squiggleAmplitude
                        cutPhase: orbCover.squigglePhase
                    }

                    Item {
                        id: coreButton
                        anchors.centerIn: parent
                        width: root.innerOrbSize
                        height: width

                        ArtworkImage {
                            id: orbCover
                            anchors.fill: parent
                            circular: true
                            showArtwork: AppSettings.waveOrbArtwork
                            borderWidth: root.auroraActive && root.showsOrbCover ? 1.5 : 0
                            borderColor: Qt.rgba(1, 1, 1, 0.22)
                            opacity: root.showsOrbCover ? 1.0 : (root.auroraActive ? 0.0 : 1.0)
                            Behavior on opacity {
                                enabled: !Appearance.reduceMotion
                                NumberAnimation { duration: 300; easing.type: Easing.InOutQuad }
                            }
                            blankTopColor: Qt.rgba(root.accentPrimary.r * 0.28 + 0.06, root.accentPrimary.g * 0.28 + 0.06, root.accentPrimary.b * 0.28 + 0.08, 1)
                            blankBottomColor: Qt.rgba(root.accentSecondary.r * 0.22 + 0.04, root.accentSecondary.g * 0.22 + 0.04, root.accentSecondary.b * 0.22 + 0.06, 1)
                            squiggly: AppSettings.waveOrbSquiggle && !root.auroraActive
                            squiggleFollowsPlayback: true
                            squiggleAmplitudeBoost: 1.25 + root.beatEnergy * 1.15
                            squiggleColor: root.accentPrimary
                            dim: coreHover.hovered ? 0.40 : 0.48
                            Behavior on dim { ElementMoveFast {} }
                            loading: Backend.listLoading || root.applying
                            source: AppSettings.waveOrbArtwork && root.inWave && Backend.hasCover ? Backend.nowCover : ""
                            placeholderSymbol: "my_wave"
                            fallbackKey: Backend.listTitle || "Моя волна"
                            crossfade: true
                            revealDuration: 360
                        }

                        HoverHandler {
                            id: coreHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        MouseArea {
                            id: coreMouse
                            anchors.fill: parent
                            enabled: !root.applying && !Backend.listLoading
                            onClicked: {
                                if (!root.wavePlaying) UiState.burst(coreButton, "play");
                                root.toggleWavePlayback();
                            }
                        }

                        Column {
                            id: orbControls
                            anchors.centerIn: parent
                            width: parent.width * 0.80
                            readonly property bool smallOrb: width < 176
                            spacing: smallOrb ? 4 : 8

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: orbControls.smallOrb ? 40 : 64
                                height: width
                                radius: width * 0.5
                                color: coreHover.hovered ? Appearance.colors.primaryHover : Appearance.colors.primary
                                border.width: 1
                                border.color: Qt.alpha(Appearance.colors.onPrimary, 0.12)
                                Behavior on color { ElementMoveFastColor {} }

                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: root.applying || Backend.listLoading ? "hourglass_top"
                                        : (root.wavePlaying ? "pause" : "play_arrow")
                                    iconSize: orbControls.smallOrb ? 24 : 36
                                    fill: 1
                                    color: Appearance.colors.onPrimary
                                }
                            }

                            TitleText {
                                id: orbTitle
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: Backend.listTitle.replace(/^Моя волна\s*·\s*/, "") || "Моя волна"
                                font.pixelSize: orbControls.smallOrb ? 16 : 24
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: orbControls.smallOrb ? 13 : 18
                                maximumLineCount: orbControls.smallOrb ? 3 : 2
                                wrapMode: Text.Wrap
                                font.weight: Font.Bold
                                color: "white"
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.42)
                                elide: Text.ElideRight
                            }

                            StyledText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                visible: orbTitle.lineCount < 3 || root.innerOrbSize >= 180
                                text: root.applying ? "Подбираем треки…"
                                    : (root.wavePlaying ? "В эфире"
                                    : (root.inWave ? "На паузе" : "Запустить поток"))
                                font.pixelSize: Appearance.fontSize.smaller
                                font.weight: Font.Medium
                                color: Qt.rgba(1, 1, 1, 0.88)
                                style: Text.Raised
                                styleColor: Qt.rgba(0, 0, 0, 0.42)
                                elide: Text.ElideRight
                            }
                        }
                    }
                }

                // 2. Active Filter Pills + Tuner Controls
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    spacing: 10

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: root.activeFilterCount > 0
                        spacing: 8

                        // Active selected filters (with one-click removal)
                        Repeater {
                            model: root.activeFilterItems
                            delegate: Button {
                                id: activePill
                                required property var modelData
                                implicitHeight: 36
                                implicitWidth: activePillRow.implicitWidth + 24
                                hoverEnabled: true
                                enabled: !root.applying && (!root.fetching || root.groups.length > 0)
                                scale: down ? 0.95 : (hovered ? 1.03 : 1)
                                Behavior on scale { enabled: !Appearance.performanceMode; Bounce {} }
                                onClicked: root.selectAndApply(modelData.key, "")

                                contentItem: Row {
                                    id: activePillRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: activePill.modelData.name
                                        font.pixelSize: Appearance.fontSize.smaller
                                        font.weight: Font.DemiBold
                                        color: Appearance.colors.onPrimary
                                    }
                                    MaterialSymbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "close"
                                        iconSize: 15
                                        color: Appearance.colors.onPrimary
                                    }
                                }
                                background: Rectangle {
                                    radius: 18
                                    color: Appearance.colors.primary
                                }
                            }
                        }
                    }

                    // "Настроить волну" + Refresh Wheel Controls centered underneath
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8

                        Button {
                            id: tuneBtn
                            implicitHeight: 38
                            implicitWidth: tuneRow.implicitWidth + 32
                            hoverEnabled: true
                            scale: down ? 0.95 : (hovered ? 1.03 : 1)
                            Behavior on scale { enabled: !Appearance.performanceMode; Bounce {} }
                            onClicked: root.settingsOpen = true

                            contentItem: Row {
                                id: tuneRow
                                anchors.centerIn: parent
                                spacing: 7
                                MaterialSymbol {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "tune"
                                    iconSize: 18
                                    color: Appearance.colors.onSecondaryContainer
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.activeFilterCount > 0
                                        ? ("Настроить волну · " + root.activeFilterCount)
                                        : "Настроить волну"
                                    font.pixelSize: Appearance.fontSize.smaller
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.onSecondaryContainer
                                }
                            }
                            background: Rectangle {
                                radius: 19
                                color: tuneBtn.hovered
                                    ? Appearance.colors.secondaryContainerHover
                                    : Appearance.colors.secondaryContainer
                                Behavior on color { ElementMoveFastColor {} }
                            }
                        }

                        IconButton {
                            variant: IconButton.Tonal
                            size: 38
                            iconSize: 18
                            symbol: "refresh"
                            tooltip: "Обновить подборки"
                            enabled: !root.fetching && !root.applying
                            onClicked: root.reload()
                        }
                    }
                }
            }
        }

        // ====================================================================
        // RIGHT COLUMN (or Tab 0 when narrow): Orbital Wave Wheel Arc
        // ====================================================================
        Item {
            id: wheelPane
            x: splitContainer.width - width
            y: root.threeColumn ? root.topInset : (narrowSwitch.height + 10)
            width: splitContainer.wheelWidth
            height: root.threeColumn
                ? Math.max(200, splitContainer.height - root.topInset - root.bottomInset)
                : (splitContainer.height - y)
            visible: root.threeColumn || root.narrowRightTab === 0

            ListView {
                id: wheelList
                anchors.fill: parent
                topMargin: 20
                bottomMargin: 20
                spacing: 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                reuseItems: true
                model: root.wheelDisplayItems

                FastWheel { target: wheelList }

                layer.enabled: !Appearance.performanceMode
                layer.effect: ShaderEffect {
                    property variant source
                    property real edge: 0.03
                    fragmentShader: "qrc:/shaders/edge_fade.frag.qsb"
                }

                delegate: T.AbstractButton {
                    id: wheelItem

                    required property int index
                    required property var modelData
                    readonly property bool isActive: modelData.isWheel
                        ? (root.activeWheelId === modelData.id)
                        : (root.selected[modelData.key] === modelData.seed)

                    readonly property real itemCenterY: (y - wheelList.contentY) + height * 0.5
                    readonly property real norm: Math.max(-1.25, Math.min(1.25, (itemCenterY - wheelList.height * 0.5) / Math.max(1, wheelList.height * 0.5)))
                    readonly property real focusFactor: Math.max(0, 1.0 - Math.abs(norm) * 0.82)
                    readonly property real arcOffset: (1.0 - Math.min(1.0, norm * norm)) * 22

                    width: wheelList.width
                    height: 64
                    hoverEnabled: true
                    focusPolicy: Qt.TabFocus
                    enabled: !root.applying

                    onClicked: {
                        if (wheelItem.modelData.isWheel) root.applyWheelPreset(wheelItem.modelData.id);
                        else root.selectAndApply(wheelItem.modelData.key, wheelItem.modelData.seed);
                    }

                    contentItem: Item {
                        anchors.fill: parent

                        Rectangle {
                            id: wheelPill
                            property real interactionScale: wheelItem.down ? 0.96 : (wheelItem.hovered ? 1.02 : 1.0)
                            Behavior on interactionScale {
                                enabled: !Appearance.performanceMode
                                NumberAnimation {
                                    duration: Appearance.motion(180)
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Appearance.curves.expressiveFastSpatial
                                }
                            }

                            x: wheelItem.arcOffset
                            width: Math.max(0, parent.width - wheelItem.arcOffset - 12)
                            height: parent.height
                            radius: Math.max(12, Math.round(22 * AppSettings.roundingScale))
                            opacity: (wheelItem.isActive || wheelItem.hovered)
                                ? 1.0
                                : 0.68 + 0.32 * wheelItem.focusFactor
                            scale: (0.90 + wheelItem.focusFactor * 0.10) * interactionScale
                            transformOrigin: Item.Left
                            color: wheelItem.isActive
                                ? Qt.alpha(Appearance.colors.secondaryContainer, 0.85)
                                : (wheelItem.hovered
                                    ? Qt.alpha(Appearance.colors.surfaceContainerHighest, 0.65)
                                    : "transparent")
                            border.width: wheelItem.visualFocus ? 2 : 0
                            border.color: Appearance.colors.primary

                            Behavior on color { ElementMoveFastColor {} }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 12
                                spacing: 12

                                Item {
                                    Layout.preferredWidth: 46
                                    Layout.preferredHeight: 46
                                    readonly property bool isControlAccent: wheelItem.modelData.style === "CONTROL_ACCENT"
                                    readonly property bool showArtwork: AppSettings.coversEnabled
                                        && !isControlAccent
                                        && wheelItem.modelData.coverUrl.length > 0

                                    ArtworkImage {
                                        anchors.fill: parent
                                        visible: parent.showArtwork
                                        circular: wheelItem.modelData.entityType === "artist"
                                        squiggly: false
                                        borderWidth: 1
                                        borderColor: Qt.alpha(Appearance.colors.outlineVariant, 0.35)
                                        source: parent.showArtwork ? wheelItem.modelData.coverUrl : ""
                                        placeholderSymbol: root.wheelSymbolFor(wheelItem.modelData)
                                        fallbackKey: wheelItem.modelData.name
                                    }

                                    ShapeIcon {
                                        anchors.centerIn: parent
                                        visible: !parent.showArtwork
                                        size: 46
                                        iconSize: 21
                                        shape: parent.isControlAccent ? "sunny" : root.wheelShapeFor(wheelItem.index)
                                        symbol: root.wheelSymbolFor(wheelItem.modelData)
                                        color: wheelItem.isActive
                                            ? Appearance.colors.primary
                                            : (parent.isControlAccent
                                                ? Appearance.colors.primaryContainer
                                                : root.wheelTintColor(wheelItem.modelData.accentColor, Appearance.colors.surfaceContainerHighest))
                                        iconColor: wheelItem.isActive
                                            ? Appearance.colors.onPrimary
                                            : (parent.isControlAccent
                                                ? Appearance.colors.onPrimaryContainer
                                                : Appearance.colors.onSurface)
                                        hovered: wheelItem.hovered
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 1

                                    StyledText {
                                        Layout.fillWidth: true
                                        visible: text.length > 0
                                        text: wheelItem.modelData.subtitle
                                        elide: Text.ElideRight
                                        font.pixelSize: 11
                                        color: wheelItem.isActive
                                            ? Qt.alpha(Appearance.colors.onSecondaryContainer, 0.78)
                                            : Appearance.colors.onSurfaceVariant
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: wheelItem.modelData.name
                                        elide: Text.ElideRight
                                        font.pixelSize: 14
                                        font.weight: (wheelItem.isActive || wheelItem.focusFactor > 0.75) ? Font.DemiBold : Font.Medium
                                        color: wheelItem.isActive
                                            ? Appearance.colors.onSecondaryContainer
                                            : Appearance.colors.onSurface
                                    }
                                }
                            }
                        }
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 10
                Reveal.shown: root.wheelDisplayItems.length === 0 && root.fetching
                LoadingSpinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                    running: root.wheelDisplayItems.length === 0 && root.fetching
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Загрузка подборок…"
                    font.pixelSize: Appearance.fontSize.smaller
                    color: Appearance.colors.onSurfaceVariant
                }
            }
        }
    }

    // ========================================================================
    // Overlay Sheet: Frequency Tuner ("Настроить Мою волну")
    // ========================================================================
    T.Popup {
        id: settingsPopup
        parent: T.Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(820, parent ? parent.width - 48 : 820)
        height: Math.min(tunerHeader.implicitHeight + tunerFlick.contentHeight + tunerFooter.implicitHeight + 76,
                         parent ? parent.height - 48 : 680)
        modal: true
        focus: true
        closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
        padding: 0
        popupType: T.Popup.Item
        onOpened: root.settingsOpen = true
        onClosed: root.settingsOpen = false

        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Appearance.duration(150) }
            NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Appearance.motion(380); easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.curves.expressiveFastSpatial }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: Appearance.duration(120) }
            NumberAnimation { property: "scale"; to: 0.97; duration: Appearance.duration(120) }
        }

        T.Overlay.modal: Rectangle {
            color: Appearance.colors.scrimOverlay
        }

        background: Rectangle {
            radius: 28
            color: Appearance.colors.surfaceContainer
            border.width: 1
            border.color: Appearance.colors.outlineVariant
            clip: true
        }

        contentItem: Item {
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                RowLayout {
                    id: tunerHeader
                    Layout.fillWidth: true
                    spacing: 10

                    ShapeIcon {
                        size: 36
                        iconSize: 18
                        shape: "sunny"
                        symbol: "tune"
                        color: Appearance.colors.primaryContainer
                        iconColor: Appearance.colors.onPrimaryContainer
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        TitleText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: "Настроить Мою волну"
                            font.pixelSize: 21
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: "Выберите настроение, характер музыки или язык песен"
                            font.pixelSize: Appearance.fontSize.smaller
                            color: Appearance.colors.onSurfaceVariant
                        }
                    }

                    IconButton {
                        symbol: "refresh"
                        tooltip: "Обновить список частот"
                        enabled: !root.fetching && !root.applying
                        onClicked: root.reload()
                    }

                    IconButton {
                        symbol: "close"
                        tooltip: "Закрыть"
                        onClicked: settingsPopup.close()
                    }
                }

                Flickable {
                    id: tunerFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: groupsCol.implicitHeight + 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: StyledScrollBar {}
                    FastWheel { target: tunerFlick }

                    ColumnLayout {
                        id: groupsCol
                        width: tunerFlick.width
                        spacing: 16

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: root.wheelPresets.length > 0

                            StyledText {
                                text: "По интересам"
                                font.pixelSize: Appearance.fontSize.smaller
                                font.weight: Font.DemiBold
                                color: Appearance.colors.onSurfaceVariant
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 7

                                Repeater {
                                    model: root.wheelPresets
                                    delegate: Button {
                                        id: wheelChip
                                        required property var modelData
                                        readonly property bool isAccent: modelData.style === "CONTROL_ACCENT"
                                        readonly property bool hasCover: AppSettings.coversEnabled && !isAccent && (modelData.cover_url || "").length > 0
                                        implicitHeight: 36
                                        implicitWidth: wheelChipRow.implicitWidth + (hasCover ? 20 : 24)
                                        leftPadding: hasCover ? 6 : 12
                                        rightPadding: 14
                                        hoverEnabled: true
                                        enabled: !root.applying && !root.fetching
                                        opacity: enabled ? 1 : 0.5
                                        scale: down ? 0.95 : (hovered ? 1.03 : 1)
                                        Behavior on scale { enabled: !Appearance.performanceMode; Bounce {} }
                                        onClicked: root.applyWheelPreset(modelData.id)

                                        ToolTip.visible: wheelChip.hovered && (modelData.description || "").length > 0
                                        ToolTip.delay: 450
                                        ToolTip.text: modelData.description || ""

                                        contentItem: Row {
                                            id: wheelChipRow
                                            spacing: 7

                                            MaterialSymbol {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: wheelChip.isAccent
                                                text: wheelChip.modelData.id === "user:onyourwave" ? "undo" : "shuffle"
                                                iconSize: 16
                                                color: Appearance.colors.onSecondaryContainer
                                            }

                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: wheelChip.hasCover
                                                width: 24
                                                height: 24
                                                radius: wheelChip.modelData.entity_type === "artist" ? 12 : 8
                                                color: Appearance.colors.surfaceContainerHighest
                                                clip: true

                                                Image {
                                                    anchors.fill: parent
                                                    source: wheelChip.hasCover ? wheelChip.modelData.cover_url : ""
                                                    sourceSize: Qt.size(48, 48)
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    smooth: true
                                                }
                                            }

                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: wheelChip.modelData.name
                                                font.pixelSize: Appearance.fontSize.smaller
                                                font.weight: wheelChip.isAccent ? Font.DemiBold : Font.Medium
                                                color: wheelChip.isAccent
                                                    ? Appearance.colors.onSecondaryContainer
                                                    : Appearance.colors.onSurface
                                                verticalAlignment: Text.AlignVCenter
                                            }
                                        }

                                        background: Rectangle {
                                            radius: 18
                                            color: wheelChip.isAccent
                                                ? (wheelChip.hovered
                                                    ? Appearance.colors.secondaryContainerHover
                                                    : Appearance.colors.secondaryContainer)
                                                : (wheelChip.hovered
                                                    ? Qt.rgba(Appearance.colors.surfaceContainerHighest.r,
                                                              Appearance.colors.surfaceContainerHighest.g,
                                                              Appearance.colors.surfaceContainerHighest.b, 0.92)
                                                    : Qt.rgba(Appearance.colors.surfaceContainerHigh.r,
                                                              Appearance.colors.surfaceContainerHigh.g,
                                                              Appearance.colors.surfaceContainerHigh.b, 0.72))
                                            border.width: wheelChip.visualFocus ? 2 : 1
                                            border.color: wheelChip.visualFocus
                                                ? Appearance.colors.primary
                                                : Qt.rgba(Appearance.colors.outlineVariant.r,
                                                          Appearance.colors.outlineVariant.g,
                                                          Appearance.colors.outlineVariant.b, 0.45)
                                            Behavior on color { ElementMoveFastColor {} }
                                        }
                                    }
                                }
                            }
                        }

                        Repeater {
                            model: root.groups
                            delegate: ColumnLayout {
                                id: group
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 8

                                StyledText {
                                    text: group.modelData.name
                                    font.pixelSize: Appearance.fontSize.smaller
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.onSurfaceVariant
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 7

                                    Chip {
                                        text: "Любой"
                                        chosen: !root.selected[group.modelData.key]
                                        enabled: !root.applying && (!root.fetching || root.groups.length > 0)
                                        onClicked: root.select(group.modelData.key, "")
                                    }

                                    Repeater {
                                        model: group.modelData.choices
                                        delegate: Chip {
                                            required property var modelData
                                            text: modelData.name
                                            chosen: root.selected[group.modelData.key] === modelData.seed
                                            enabled: !root.applying && (!root.fetching || root.groups.length > 0)
                                            onClicked: root.select(group.modelData.key, modelData.seed)
                                        }
                                    }
                                }
                            }
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: root.fetching || (!root.fetching && root.groups.length === 0)
                            text: root.fetching ? "Загружаем частоты…" : "Фильтры пока недоступны."
                            color: Appearance.colors.onSurfaceVariant
                            wrapMode: Text.WordWrap
                        }

                        StyledText {
                            Layout.fillWidth: true
                            visible: root.errorMessage.length > 0
                            text: root.errorMessage
                            color: Appearance.colors.error
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                RowLayout {
                    id: tunerFooter
                    Layout.fillWidth: true
                    spacing: 10

                    TextButton {
                        variant: TextButton.Tonal
                        symbol: "restart_alt"
                        text: "Сбросить"
                        enabled: !root.applying && !root.fetching && root.activeFilterCount > 0
                        onClicked: root.selected = ({})
                    }

                    Item { Layout.fillWidth: true }

                    TextButton {
                        id: applyWaveButton
                        variant: TextButton.Filled
                        wavy: applyWaveButton.enabled
                        symbol: "my_wave"
                        text: root.applying ? "Настраиваем…" : "Применить"
                        enabled: !root.applying && !root.fetching
                        onClicked: {
                            root.applying = true;
                            root.errorMessage = "";
                            Backend.feature({action: "wave_apply", selected: root.selected});
                        }
                    }
                }
            }
        }
    }

    ModSlotHost {
        anchors.fill: parent
        z: 15
        slotName: "wave.overlay"
        slotContext: ({ inWave: root.inWave, applying: root.applying })
    }

    Connections {
        target: Backend
        function onLoggedInChanged() {
            if (Backend.loggedIn && root.groups.length === 0 && !root.fetching) {
                root.reload();
            }
        }
        function onFeatureResult(result) {
            if (result.type === "wave_settings") {
                root.fetching = false;
                root.errorMessage = "";
                root.selected = Object.assign({}, result.selected || {});
            } else if (result.type === "wave_error") {
                root.fetching = false;
                root.applying = false;
                root.errorMessage = result.message;
            } else if (result.type === "wave_applied") {
                root.applying = false;
                root.settingsOpen = false;
                root.selected = Object.assign({}, result.selected || {});
            }
        }
    }
}
