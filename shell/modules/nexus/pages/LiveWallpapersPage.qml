pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.components.filedialog
import qs.services
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root
    pageIcon: "wallpaper"
    title: Tr.tr("Live wallpapers")
    objectName: "liveWallpapersPage"
    property string outputName: nState.screen?.name ?? Screens.screens[0]?.name ?? ""
    readonly property var applied: LiveWallpapers.forScreen(outputName)
    readonly property bool live: applied.kind !== "static"
    readonly property bool cycling: LiveWallpapers.rotating(applied)
    readonly property var current: LiveWallpapers.entries.find(e => e.path === applied.source)
    property var draft: applied
    readonly property bool scene: draft.kind === "engine" && entry?.type !== "video"
    property int filterIndex: 0
    readonly property var filteredWallpapers: {
        const type = ["", "video", "scene", "web"][filterIndex];
        const term = query.text.trim().toLowerCase();
        return LiveWallpapers.entries.filter(e => (!type || e.type === type) && matches(e, term));
    }
    function matches(item: var, term: string): bool {
        return !term || item.title.toLowerCase().includes(term) || String(item.id).includes(term);
    }
    function category(type: string): string {
        return type === "video" ? Tr.tr("Video") : type === "web" ? "Web" : Tr.tr("Scene");
    }
    function preview(settings: var, project: var): string {
        if (settings.kind === "video") return settings.source === posterSource ? posterData : "";
        const file = settings.kind === "static" ? Wallpapers.actualCurrent : project?.preview;
        return file ? Paths.fileUrl(file).toString() : "";
    }
    readonly property string videoPath: editing && draft.kind === "video" ? draft.source
        : applied.kind === "video" ? applied.source : ""
    property string posterSource: ""
    property string posterData: ""
    function updatePoster(): void {
        const path = videoPath;
        if (!path || poster.busy || posterSource === path) return;
        poster.call(["poster"], {source: path}, result => {
            if (!root || root.videoPath !== path) return;
            root.posterData = result.image ?? "";
            root.posterSource = path;
        });
    }
    onVideoPathChanged: Qt.callLater(updatePoster)
    readonly property FeatureBackend poster: FeatureBackend {
        helper: "live_wallpapers.py"
        onBusyChanged: if (!busy) Qt.callLater(root.updatePoster)
    }
    component Cover: StyledClippingRect {
        id: cover
        required property string picture
        property string scaling: "fill"
        radius: Tokens.rounding.medium
        color: Colours.palette.m3secondaryContainer
        MaterialIcon {
            visible: still.status !== Image.Ready
            anchors.centerIn: parent
            text: "wallpaper"
            fontStyle: Tokens.font.icon.extraLarge
            color: Colours.palette.m3onSecondaryContainer
        }
        Image {
            id: still
            anchors.fill: parent
            asynchronous: true
            sourceSize: Qt.size(480, 270)
            fillMode: cover.scaling === "fit" ? Image.PreserveAspectFit
                : cover.scaling === "stretch" ? Image.Stretch : Image.PreserveAspectCrop
            source: cover.picture
        }
    }
    property var folders: []
    property bool managing: false
    property Dialogs.FolderDialog picker: Dialogs.FolderDialog {
        onAccepted: {
            const path = Paths.toLocalFile(selectedFolder);
            if (!root.folders.includes(path)) root.folders = [...root.folders, path];
        }
    }
    readonly property var entry: LiveWallpapers.entries.find(e => e.path === draft.source) ?? null
    function set(key: string, value: var): void {
        draft = Object.assign({}, draft, {
            [key]: value
        });
    }
    Component.onCompleted: LiveWallpapers.reloadLibrary()
    readonly property FileDialog videoDialog: FileDialog {
        title: Tr.tr("Choose a video wallpaper")
        filterLabel: Tr.tr("Videos")
        filters: ["mp4", "webm", "mkv", "mov", "m4v", "ogv", "avi"]
        onAccepted: path => { root.editWallpaper({path: Paths.toLocalFile(path), local: true}); }
    }
    readonly property FeatureBackend stage: FeatureBackend { helper: "stage.py" }
    readonly property FileDialog foregroundDialog: FileDialog {
        title: Tr.tr("Choose a transparent PNG")
        filterLabel: "PNG"
        filters: ["png"]
        onAccepted: path => root.applyDepth("set", Paths.toLocalFile(path))
    }
    function applyDepth(action: string, manual: string): void {
        const background = LiveWallpapers.forScreen(outputName);
        stage.call([], {output:outputName, source:StageDepth.source(outputName),
            video:background.kind !== "static", manual:manual, action:action});
    }
    property bool editing: false
    property var previousDraft
    property int editGeneration: 0
    function editWallpaper(item: var): void {
        previousDraft = draft;
        draft = applied;
        if (item) {
            const kind = item.local ? "video" : "engine";
            draft = Object.assign({}, applied, {kind, source: item.path, rotationEnabled: false,
                properties: item.path === applied.source ? applied.properties : {}});
        }
        editing = true;
    }
    function cancelEdit(): void {
        if (!editing) return;
        ++editGeneration;
        draft = previousDraft;
        editing = false;
    }
    function applyEdit(): void {
        const generation = ++editGeneration;
        LiveWallpapers.save(outputName, draft, () => {
            if (root && root.editGeneration === generation) root.editing = false;
        });
    }
    readonly property Connections outputs: Connections {
        target: Screens
        function onScreensChanged(): void {
            if (!Screens.screens.some(screen => screen.name === root.outputName))
                root.outputName = Screens.screens[0]?.name ?? "";
        }
    }
    onOutputNameChanged: {
        cancelEdit();
        rotationObject.expanded = false;
    }

    SettingsColumn {
        width: root.cappedWidth
        anchors.horizontalCenter: parent.horizontalCenter
        FeatureError {
            error: LiveWallpapers.error
        }
        GenericSettingRow {
            visible: Screens.screens.length > 1
            spec: ({
                    label: "Monitor",
                    type: "choice",
                    choices: Screens.screens.map(s => s.name)
                })
            value: root.outputName
            onEdited: v => {
                root.outputName = v;
                root.draft = LiveWallpapers.forScreen(v);
            }
        }
        ToggleRow {
            visible: !Config.background.wallpaperEnabled
            text: Tr.tr("Display wallpaper")
            checked: Config.background.wallpaperEnabled
            onToggled: GlobalConfig.background.wallpaperEnabled = checked
        }
        StyledRect {
            objectName: "liveBackground"
            Layout.fillWidth: true
            radius: Tokens.rounding.large
            color: Colours.palette.m3surfaceContainer
            implicitHeight: hero.implicitHeight + 2 * Tokens.padding.large
            GridLayout {
                id: hero
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                columns: width >= 590 * Tokens.scale ? 2 : 1
                columnSpacing: Tokens.spacing.large
                rowSpacing: Tokens.spacing.medium
                Cover {
                    Layout.fillWidth: hero.columns === 1
                    Layout.preferredWidth: hero.width * 0.4
                    Layout.preferredHeight: Math.min(190 * Tokens.scale, width * 0.5625)
                    scaling: root.applied.scaling
                    picture: root.preview(root.applied, root.current)
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Tokens.spacing.small
                    StyledText {
                        Layout.fillWidth: true
                        font: Tokens.font.label.large
                        color: Colours.palette.m3primary
                        text: [root.outputName, root.live ? root.applied.kind === "video" ? Tr.tr("Video") : "Workshop" : Tr.tr("Static wallpaper")].join("  ·  ")
                        wrapMode: Text.Wrap
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        font: Tokens.font.title.large
                        textFormat: Text.PlainText
                        text: root.live ? root.current?.title || root.applied.source.split("/").pop() : Tr.tr("Bring your desktop to life")
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: !root.live
                        text: Tr.tr("Choose a local video or a project from the library below.")
                        font: Tokens.font.body.medium
                        color: Colours.palette.m3onSurfaceVariant
                        wrapMode: Text.Wrap
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        spacing: Tokens.spacing.small
                        IconTextButton {
                            type: IconTextButton.Filled
                            icon: "video_file"
                            text: Tr.tr("Choose video")
                            onClicked: root.videoDialog.open()
                        }
                        IconTextButton {
                            visible: root.live
                            type: IconTextButton.Tonal
                            icon: "tune"
                            text: Tr.tr("Playback")
                            onClicked: root.editWallpaper(null)
                        }
                    }
                }
            }
        }
        ActionGrid {
            visible: root.live
            RowButton {
                icon: "image"
                text: Tr.tr("Restore static wallpaper")
                disabled: LiveWallpapers.busy
                onClicked: LiveWallpapers.save(root.outputName, Object.assign({}, root.applied,
                    {kind: "static", source: "", properties: {}, rotationEnabled: false}))
            }
            RowButton {
                icon: "restart_alt"
                text: Tr.tr("Restart wallpaper")
                onClicked: LiveWallpapers.restart(root.outputName)
            }
        }
        ActionGrid {
            SettingsForm {
                id: rotationObject
                objectName: "wallpaperRotation"
                Layout.fillHeight: true
                disabled: LiveWallpapers.busy && !expanded
                title: Tr.tr("Wallpaper rotation")
                icon: "shuffle"
                description: root.cycling ? Tr.tr("Every %1 min").arg(root.applied.cycleMinutes) : Tr.tr("Choose projects and an interval")
                property var selected: []
                property int minutes: 15
                property bool shuffle: false
                readonly property var available: LiveWallpapers.entries.filter(e =>
                    LiveWallpapers.capabilities.engineAvailable !== false || e.type === "video")
                onExpandedChanged: {
                    if (!expanded) return;
                    search.text = "";
                    minutes = root.applied.cycleMinutes;
                    shuffle = root.applied.shuffle;
                    const paths = new Set(available.map(e => e.path));
                    selected = root.applied.playlist.filter(path => paths.has(path));
                }
                function saveRotation(start: bool): void {
                    const source = start && !selected.includes(root.applied.source) ? selected[0] : root.applied.source;
                    const update = start ? {kind: "engine", source, playlist: selected,
                        properties: source === root.applied.source ? root.applied.properties : {},
                        cycleMinutes: minutes, shuffle, rotationEnabled: true} : {rotationEnabled: false};
                    LiveWallpapers.save(root.outputName, Object.assign({}, root.applied, update), () => {
                        if (rotationObject) rotationObject.expanded = false;
                    });
                }
                FeatureError { error: LiveWallpapers.error }
                SearchBar {
                    id: search
                    objectName: "rotationSearch"
                    Layout.fillWidth: true
                    visible: rotationObject.available.length > 5
                    placeholderText: Tr.tr("Search by title or Workshop ID")
                }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    visible: choices.count === 0
                    text: rotationObject.available.length ? Tr.tr("No wallpapers found")
                        : Tr.tr("Add at least two compatible Workshop projects to the library.")
                }
                GridView {
                    id: choices
                    objectName: "rotationGallery"
                    readonly property int columns: Math.max(1, Math.floor((width - bar.width) / (165 * Tokens.scale)))
                    readonly property real gap: Tokens.spacing.small
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(3, Math.ceil(count / columns)) * cellHeight
                    visible: count > 0
                    cellWidth: Math.max(1, (width - bar.width) / columns)
                    cellHeight: Math.ceil((cellWidth - gap) * 0.56 + titleSize.height + 2 * gap)
                    clip: true
                    reuseItems: true
                    boundsBehavior: Flickable.StopAtBounds
                    StyledScrollBar.vertical: StyledScrollBar { id: bar; flickable: choices }
                    model: rotationObject.expanded ? rotationObject.available.filter(e => root.matches(e, search.text.trim().toLowerCase())) : []
                    onModelChanged: positionViewAtBeginning()
                    delegate: Item {
                        id: option
                        required property var modelData
                        readonly property int rank: rotationObject.selected.indexOf(modelData.path) + 1
                        width: choices.cellWidth - choices.gap
                        height: choices.cellHeight - choices.gap
                        transform: ButtonPress { input: select; down: select.motionPressed }
                        Cover {
                            id: thumbnail
                            width: option.width
                            height: width * 0.56
                            picture: option.modelData.preview ? Paths.fileUrl(option.modelData.preview).toString() : ""
                        }
                        Rectangle {
                            anchors.fill: thumbnail
                            visible: option.rank > 0
                            radius: thumbnail.radius
                            color: Qt.alpha(Colours.palette.m3primary, 0.14)
                            border.width: 3 * Tokens.scale
                            border.color: Colours.palette.m3primary
                        }
                        StyledRect {
                            anchors.right: thumbnail.right
                            anchors.top: thumbnail.top
                            anchors.margins: Tokens.padding.small
                            height: Math.max(rankText.implicitHeight + Tokens.padding.extraSmall, 26 * Tokens.scale)
                            width: Math.max(height, rankText.implicitWidth + Tokens.padding.small)
                            radius: height / 2
                            color: option.rank ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3scrim, 0.45)
                            border.color: option.rank ? Colours.palette.m3primary : "white"
                            border.width: 1.5 * Tokens.scale
                            StyledText {
                                id: rankText
                                anchors.centerIn: parent
                                font: Tokens.font.label.large
                                color: Colours.palette.m3onPrimary
                                text: option.rank ? String(option.rank) : ""
                            }
                        }
                        StyledText {
                            width: option.width
                            anchors.bottom: parent.bottom
                            font: Tokens.font.label.large
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            text: option.modelData.title
                            color: option.rank ? Colours.palette.m3primary : Colours.palette.m3onSurface
                        }
                        StateLayer {
                            id: select
                            keyboardFocusable: true
                            Accessible.name: option.modelData.title
                            Accessible.role: Accessible.CheckBox
                            Accessible.checked: option.rank > 0
                            onClicked: rotationObject.selected = option.rank
                                ? rotationObject.selected.filter(p => p !== option.modelData.path)
                                : [...rotationObject.selected, option.modelData.path]
                        }
                        SettingsHint { showing: select.containsMouse; message: option.modelData.title }
                    }
                }
                GridLayout {
                    Layout.fillWidth: true
                    columns: width > 510 * Tokens.scale ? 2 : 1
                    rowSpacing: Tokens.spacing.small
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText { text: Tr.tr("Interval, min"); font: Tokens.font.body.medium }
                        StyledSpinBox {
                            Accessible.name: Tr.tr("Rotation interval (minutes)")
                            from: 1
                            to: 1440
                            value: rotationObject.minutes
                            onValueModified: rotationObject.minutes = value
                        }
                        Item { Layout.fillWidth: true }
                    }
                    RowLayout {
                        IconTextButton {
                            type: rotationObject.shuffle ? IconTextButton.Tonal : IconTextButton.Filled
                            icon: "format_list_numbered"
                            text: Tr.tr("In order")
                            onClicked: rotationObject.shuffle = false
                        }
                        IconTextButton {
                            type: rotationObject.shuffle ? IconTextButton.Filled : IconTextButton.Tonal
                            icon: "shuffle"
                            text: Tr.tr("Shuffle")
                            onClicked: rotationObject.shuffle = true
                        }
                    }
                }
                dialog.footer: GridLayout {
                    anchors.fill: parent
                    columns: width > 490 * Tokens.scale ? 2 : 1
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font: Tokens.font.body.medium
                        text: rotationObject.available.length < 2 ? Tr.tr("At least two projects are needed")
                            : rotationObject.selected.length < 2 ? Tr.tr("Select at least two wallpapers.")
                            : Tr.tr("Selected: %1").arg(rotationObject.selected.length)
                    }
                    RowLayout {
                        IconTextButton {
                            visible: root.cycling
                            type: IconTextButton.Tonal
                            text: Tr.tr("Stop rotation")
                            icon: "stop"
                            disabled: LiveWallpapers.busy
                            onClicked: rotationObject.saveRotation(false)
                        }
                        IconTextButton {
                            type: IconTextButton.Filled
                            text: root.cycling ? Tr.tr("Save") : Tr.tr("Start rotation")
                            icon: root.cycling ? "check" : "play_arrow"
                            disabled: LiveWallpapers.busy || rotationObject.selected.length < 2
                            onClicked: rotationObject.saveRotation(true)
                        }
                    }
                }
            }
            SettingsForm {
                Layout.fillHeight: true
                title: Tr.tr("Foreground and depth")
                icon: "layers"
                description: root.stage.busy ? Tr.tr("Preparing foreground…") : StageDepth.outputs[root.outputName]
                    ? Tr.trCtx("Enabled", "toggle label") : Tr.tr("Cut out the subject or add a PNG")
                RowButton {
                    text: root.stage.busy ? Tr.tr("Preparing foreground…") : Tr.tr("Depth · cut out foreground")
                    icon: "layers"
                    subtext: Tr.tr("Current wallpaper or first video frame. Downloads U²-Net once (4.6 MB).")
                    disabled: root.stage.busy || (LiveWallpapers.forScreen(root.outputName).kind === "engine"
                        && !LiveWallpapers.videoSource(LiveWallpapers.forScreen(root.outputName)).toString())
                    onClicked: root.applyDepth("set", "")
                }
                RowButton {
                    text: Tr.tr("Choose a transparent PNG")
                    icon: "image"
                    disabled: root.stage.busy
                    onClicked: root.foregroundDialog.open()
                }
                RowButton {
                    visible: !!StageDepth.outputs[root.outputName]
                    text: Tr.tr("Remove foreground from this display")
                    icon: "layers_clear"
                    disabled: root.stage.busy
                    onClicked: root.applyDepth("clear", "")
                }
                FeatureError { error: root.stage.error }
            }
        }
        SettingsSheet {
            objectName: "wallpaperEditor"
            title: root.entry?.title || root.draft.source.split("/").pop() || Tr.tr("Wallpaper properties")
            requested: root.editing
            onDismissed: root.cancelEdit()
            FeatureError { error: LiveWallpapers.error }
            Cover {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(parent.width, 320 * Tokens.scale)
                Layout.preferredHeight: width * 0.5625
                scaling: root.draft.scaling
                picture: root.editing ? root.preview(root.draft, root.entry) : ""
            }
            InfoRow {
                visible: Screens.screens.length > 1
                label: Tr.tr("Monitor")
                value: root.outputName
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                visible: root.cycling && !root.draft.rotationEnabled
                text: Tr.tr("Applying this wallpaper pauses rotation. Your selection is kept.")
            }
            FeatureError {
                error: root.scene && LiveWallpapers.capabilities.engineAvailable === false
                    ? Tr.tr("Install linux-wallpaperengine to use scenes and web projects.") : ""
            }
            GenericSettingRow {
                spec: ({
                        label: "Scaling",
                        type: "choice",
                        choices: [{value: "fill", label: "Fill"}, {value: "fit", label: "Fit"},
                                  {value: "stretch", label: "Stretch"}, {value: "default", label: "Default"}]
                    })
                value: root.draft.scaling
                onEdited: v => root.set("scaling", v)
            }
            ToggleRow {
                text: Tr.tr("Mute wallpaper")
                checked: root.draft.muted
                onToggled: root.set("muted", checked)
            }
            GenericSettingRow {
                visible: !root.draft.muted
                spec: ({
                        label: "Volume",
                        type: "int",
                        min: 0,
                        max: 100
                    })
                value: root.draft.volume
                onEdited: v => root.set("volume", v)
            }
            GenericSettingRow {
                visible: root.scene
                spec: ({
                        label: "FPS limit",
                        type: "int",
                        min: 5,
                        max: 120
                    })
                value: root.draft.fps
                onEdited: v => root.set("fps", v)
            }
            ToggleRow {
                text: Tr.tr("Pause behind fullscreen windows")
                checked: root.draft.pauseFullscreen
                onToggled: root.set("pauseFullscreen", checked)
            }
            ToggleRow {
                text: Tr.tr("Pause on battery")
                checked: root.draft.pauseBattery
                onToggled: root.set("pauseBattery", checked)
            }
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.draft.kind === "engine"
                spacing: Tokens.spacing.small
                ToggleRow {
                    text: Tr.tr("Synchronize shell colors")
                    checked: root.draft.syncColors
                    onToggled: root.set("syncColors", checked)
                }
                ToggleRow {
                    visible: root.scene
                    text: Tr.tr("Disable wallpaper mouse interaction")
                    checked: root.draft.disableMouse
                    onToggled: root.set("disableMouse", checked)
                }
                ToggleRow {
                    visible: root.scene
                    text: Tr.tr("Disable particles")
                    checked: root.draft.disableParticles
                    onToggled: root.set("disableParticles", checked)
                }
                ToggleRow {
                    visible: root.scene
                    text: Tr.tr("Disable parallax")
                    checked: root.draft.disableParallax
                    onToggled: root.set("disableParallax", checked)
                }
            }
            SettingsCard {
                title: Tr.tr("Wallpaper properties")
                icon: "sliders"
                visible: root.scene && props.count > 0

                Repeater {
                    id: props
                    model: Object.entries(root.editing ? root.entry?.properties ?? {} : {}).filter(([k, p]) => ["bool", "slider", "combo", "color", "textinput"].includes(p?.type)).map(([k, p]) => ({
                                key: k,
                                label: String(p.text ?? k).replace(/<[^>]*>/g, " "),
                                type: p.type === "bool" ? "bool" : p.type === "slider" ? "number" : p.type === "combo" ? "choice" : "string",
                                min: p.min,
                                max: p.max,
                                default: p.value,
                                choices: p.options?.map(o => ({
                                            label: o.label ?? String(o.value),
                                            value: o.value
                                        })) ?? []
                            }))
                    delegate: GenericSettingRow {
                        required property var modelData
                        spec: modelData
                        value: root.draft.properties[modelData.key] ?? modelData.default
                        onEdited: v => root.set("properties", Object.assign({}, root.draft.properties, {
                                [modelData.key]: v
                            }))
                    }
                }
            }
            footer: GridLayout { rowSpacing: Tokens.spacing.small; columnSpacing: Tokens.spacing.small;
                anchors.fill: parent
                columns: width < 360 * Tokens.scale ? 1 : 2
                IconTextButton {
                    Layout.fillWidth: true
                    type: IconTextButton.Tonal
                    isRound: true
                    text: Tr.tr("Cancel")
                    icon: "close"
                    onClicked: root.cancelEdit()
                }
                IconTextButton {
                    Layout.fillWidth: true
                    type: IconTextButton.Filled
                    isRound: true
                    text: Tr.tr("Apply wallpaper")
                    icon: "check"
                    disabled: LiveWallpapers.busy || (root.scene && LiveWallpapers.capabilities.engineAvailable === false)
                    onClicked: root.applyEdit()
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            StyledText {
                Layout.fillWidth: true
                text: LiveWallpapers.entries.length ? "Steam Workshop  ·  " + root.filteredWallpapers.length : "Steam Workshop"
                font: Tokens.font.title.medium
                wrapMode: Text.Wrap
            }
            IconTextButton {
                type: IconTextButton.Tonal
                icon: "folder_open"
                text: Tr.tr("Folders")
                onClicked: {
                    root.folders = LiveWallpapers.config.workshopPaths ?? [];
                    root.managing = true;
                }
            }
            IconButton {
                icon: "refresh"
                Accessible.name: Tr.tr("Refresh library")
                disabled: LiveWallpapers.busy
                onClicked: LiveWallpapers.reloadLibrary()
            }
        }
        SettingsSheet {
            title: Tr.tr("Additional Workshop paths")
            requested: root.managing
            onDismissed: root.managing = false
            FeatureError { error: LiveWallpapers.error }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Tr.tr("Steam libraries are detected automatically. Add a Steam library, a 431960 folder or a project containing project.json.")
            }
            RowButton {
                icon: "create_new_folder"
                text: Tr.tr("Add folder")
                onClicked: root.picker.open()
            }
            Repeater {
                model: root.folders
                delegate: RowButton {
                    required property string modelData
                    text: modelData
                    trailingIcon: "remove_circle"
                    subtext: Tr.tr("Remove from library")
                    onClicked: root.folders = root.folders.filter(p => p !== modelData)
                }
            }
            footer: IconTextButton {
                anchors.fill: parent
                type: IconTextButton.Filled
                icon: "check"
                text: Tr.tr("Save")
                disabled: LiveWallpapers.busy
                onClicked: LiveWallpapers.setPaths(root.folders, () => { if (root) root.managing = false; })
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: LiveWallpapers.capabilities.engineAvailable === false
            wrapMode: Text.Wrap
            text: Tr.tr("Install linux-wallpaperengine to use scenes and web projects.")
        }
        SearchBar {
            id: query
            objectName: "workshopSearch"
            Layout.fillWidth: true
            visible: LiveWallpapers.entries.length > 0
            placeholderText: Tr.tr("Search by title or Workshop ID")
        }
        Flow {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            visible: LiveWallpapers.entries.length > 0
            spacing: Tokens.spacing.small
            Repeater {
                model: [Tr.tr("All"), Tr.tr("Video"), Tr.tr("Scene"), "Web"]
                delegate: IconTextButton {
                    required property string modelData
                    required property int index
                    text: modelData
                    icon: ["apps", "movie", "landscape", "language"][index]
                    type: root.filterIndex === index ? IconTextButton.Filled : IconTextButton.Tonal
                    onClicked: root.filterIndex = index
                }
            }
        }
        StyledText {
            visible: !root.filteredWallpapers.length
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            horizontalAlignment: Text.AlignHCenter
            text: LiveWallpapers.busy ? Tr.tr("Loading…") : LiveWallpapers.entries.length ? Tr.tr("No wallpapers found")
                : Tr.tr("Subscribe to wallpapers in Steam or add a project folder.")
            wrapMode: Text.Wrap
            color: Colours.palette.m3onSurfaceVariant
        }
        FontMetrics { id: titleSize; font: Tokens.font.label.large }
        FontMetrics { id: detailSize; font: Tokens.font.body.small }
        SettingsCatalogue {
            objectName: "workshopCatalogue"
            id: gallery
            viewport: root.flickable
            entries: root.filteredWallpapers
            columns: Math.max(1, Math.min(4, Math.floor(width / (202 * Tokens.scale))))
            tileHeight: Math.ceil(tileWidth * 0.56 + 2 * titleSize.height + detailSize.height + 3 * Tokens.padding.small)
            tile: StyledRect {
                id: tile
                required property var modelData
                readonly property bool selected: root.applied.source === modelData.path
                width: gallery.tileWidth
                height: gallery.tileHeight
                radius: Tokens.rounding.medium
                color: selected ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainer
                transform: ButtonPress { input: press; down: press.motionPressed }
                Cover {
                    anchors.top: parent.top
                    width: parent.width
                    height: width * 0.56
                    picture: tile.modelData.preview ? Paths.fileUrl(tile.modelData.preview).toString() : ""
                }
                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: Tokens.padding.medium
                    y: tile.width * 0.56 + Tokens.padding.small
                    StyledText {
                        width: parent.width
                        text: tile.modelData.title
                        textFormat: Text.PlainText
                        font: Tokens.font.label.large
                        height: 2 * titleSize.height
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    StyledText {
                        text: tile.selected ? Tr.tr("Current wallpaper") : root.category(tile.modelData.type)
                        font: Tokens.font.body.small
                        color: Colours.palette.m3primary
                    }
                }
                StateLayer {
                    id: press
                    keyboardFocusable: true
                    Accessible.name: tile.modelData.title
                    Accessible.role: Accessible.Button
                    onClicked: root.editWallpaper(tile.modelData)
                }
                SettingsHint { showing: press.containsMouse; message: tile.modelData.title }
            }
        }
    }
}
