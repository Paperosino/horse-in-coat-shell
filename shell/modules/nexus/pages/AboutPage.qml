pragma ComponentBehavior: Bound
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services
import qs.utils

PageBase {
    id: root
    pageIcon: "info"
    title: Tr.tr("About")
    property var profile: ({})
    property var hidden: []
    property bool editing: false
    property string exported: ""
    readonly property FeatureBackend backend: FeatureBackend {helper:"machine_dossier.py"}
    readonly property FileDialog exporter: FileDialog {
        fileMode:FileDialog.SaveFile
        defaultSuffix:"json"
        nameFilters:["JSON (*.json)"]
        onAccepted:root.exportFile(Paths.toLocalFile(selectedFile))
    }
    readonly property var groups:[
        {id:"identity",label:"Machine dossier",icon:"badge",keys:["codename","identifier","date","edition"]},
        {id:"system",label:"System",icon:"computer",keys:["hostname","device","distro","kernel","firmware","uptime"]},
        {id:"hardware",label:"Hardware",icon:"memory",keys:["cpu","cores","threads","gpu","memory","disk"]},
        {id:"desktop",label:"Desktop",icon:"desktop_windows",keys:["compositor","displays","cursor","palette"]},
        {id:"software",label:"Software",icon:"apps",keys:["shell","cli","qs","qt","packages","foreign"]},
        {id:"plugins",label:"Plugins",icon:"extension",keys:["plugins"]}
    ]
    readonly property var labels:({
        codename:"Codename",identifier:"Identifier",date:profile.origin==="pacman" ? "First recorded installation" : "Profile created",
        edition:"Edition",hostname:"Hostname",device:"Device",distro:"Distro",kernel:"Kernel",firmware:"Firmware",uptime:"Uptime",
        cpu:"CPU",cores:"Physical cores",threads:"Logical processors",gpu:"GPU",memory:"Memory",disk:"Root filesystem",
        compositor:"Compositor",displays:"Displays",cursor:"Cursor theme",palette:"Palette",shell:"hics",cli:"CLI",qs:"Quickshell",
        qt:"Qt",packages:"Installed packages",foreign:"Outside configured repositories",plugins:"Loaded plugins"
    })
    readonly property var values:Object.assign({},profile,{
        hostname:SysInfo.hostname,device:SysInfo.device,distro:SysInfo.osPrettyName || SysInfo.osName,
        kernel:SysInfo.kernel,firmware:SysInfo.firmware,uptime:SysInfo.uptimeShort,
        shell:CUtils.version,qt:CUtils.qtVersion,plugins:Plugins.enabled.length,
        cursor:profile.cursor || AppearanceThemes.current.cursors,palette:Colours.scheme,
        displays:Hypr.monitors.values.map(m=>m.lastIpcObject).filter(m=>m?.width && m?.height)
            .map(m=>m.name+" · "+m.width+" × "+m.height+(m.refreshRate ? " · "+m.refreshRate.toFixed(2)+" Hz" : "")).join("\n")
    })
    function format(key) {
        const value=values[key];
        if (value===undefined || value===null || value==="") return "";
        return String(value)+(["memory","disk"].includes(key) ? " GiB" : "");
    }
    function exportFile(path) {
        const blocks={};
        for (const group of groups) {
            if (hidden.includes(group.id)) continue;
            blocks[group.id]={};
            for (const key of group.keys)
                if (format(key)) blocks[group.id][key]=format(key);
        }
        exported="";
        backend.call(["export"],{path,blocks},result=>{exported=result.path ?? "";});
    }
    function toggleBlock(key) {
        const next=hidden.includes(key) ? hidden.filter(id=>id!==key) : [...hidden,key];
        backend.call(["visibility"],{hidden:next},result=>{if (!result.error) hidden=result.hidden;});
    }
    Component.onCompleted:backend.call(["snapshot"],null,result=>{
        if (!result.error) {root.profile=result;root.hidden=result.hidden;}
    })
    SettingsColumn {
        anchors.horizontalCenter:parent.horizontalCenter
        anchors.top:parent.top
        width:root.cappedWidth
        SettingsHero {
            objectName: "systemIdentity"
            visible: !root.compactHeader
            heading: SysInfo.hostname || SysInfo.device || "hics"
            hint: [SysInfo.osPrettyName || SysInfo.osName, "hics " + CUtils.version].filter(Boolean).join("  ·  ")
            illustration: Item {
                DesktopPreview { anchors.centerIn: parent; width: Math.min(parent.width, parent.height / 0.66) }
            }
        }
        SettingsCard {
            objectName:"machineDossier"
            icon:"info"
            title:Tr.tr("Report settings")
            description:Tr.tr("Only visible sections are exported. Review identifiers before sharing.")
            RowButton {
                text:root.editing ? Tr.tr("Done") : Tr.tr("Edit sections")
                icon:root.editing ? "done" : "tune"
                disabled:root.backend.busy
                onClicked:root.editing=!root.editing
            }
            RowButton {
                text:Tr.tr("Export dossier")
                subtext:root.exported
                icon:"file_download"
                disabled:root.backend.busy || root.hidden.length===root.groups.length || !root.profile.identifier
                onClicked:root.exporter.open()
            }
            FeatureError {error:root.backend.error}
        }
        Repeater {
            model:root.groups
            SettingsCard {
                id:section
                required property var modelData
                readonly property bool shown:!root.hidden.includes(modelData.id)
                visible:root.editing || (shown && (modelData.keys.some(key => !!root.format(key)) || (modelData.id === "identity" && !!root.profile.barcode)))
                opacity:shown ? 1 : 0.52
                title:Tr.tr(modelData.label)
                icon:modelData.icon
                ToggleRow {
                    visible:root.editing
                    text:Tr.tr("Show section")
                    checked:section.shown
                    enabled:!root.backend.busy
                    onToggled:root.toggleBlock(section.modelData.id)
                }
                Image {
                    visible:section.modelData.id==="identity" && !!root.profile.barcode
                    source:visible ? "data:image/png;base64,"+root.profile.barcode : ""
                    Layout.fillWidth:true
                    Layout.minimumWidth:0
                    Layout.preferredHeight:88*Tokens.scale
                    fillMode:Image.PreserveAspectFit
                    smooth:false
                    Accessible.name:root.profile.identifier ?? ""
                }
                Repeater {
                    model:section.modelData.keys
                    InfoRow {
                        required property string modelData
                        label:modelData === "device" ? Tr.trCtx("Device", "system model name") : Tr.tr(root.labels[modelData])
                        value:root.format(modelData)
                        visible:value.length>0
                    }
                }
            }
        }
    }
}
