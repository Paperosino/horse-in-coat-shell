pragma Singleton

import Hyprstack
import ".."
import QtQuick
import Quickshell
import Hyprstack.Config
import Hyprstack.I18n
import Hyprstack.Services
import qs.services
import qs.utils
import qs.modules.nexus

Searcher {
    id: root

    function transformSearch(search: string): string {
        return search.slice(GlobalConfig.launcher.actionPrefix.length);
    }

    function tool(key:string,name:string,icon:string,keywords:string,desc:string):var {
        return {key:key,name:name,icon:icon,desc:desc,comment:desc,keywords:(name+" "+keywords).toLowerCase(),
            shellAction:true,onClicked:list=>{ if(key==="shortcuts"){list.screenState.launcher=false;WindowFactory.openPage("shortcuts");} else ShellState.runLauncherTool(list.screenState,key); }};
    }
    readonly property var tools: !GlobalConfig.utilities.comfort.launcherActions ? [] : [
        tool("draw",Tr.tr("Draw on screen"),"draw","мел рисование карандаш chalk draw",Tr.tr("Drawing mode")),
        tool("undo",Tr.tr("Undo stroke"),"undo","мел отмена chalk undo",Tr.tr("Drawing mode")),
        tool("clear",Tr.tr("Clear drawing"),"delete_sweep","мел очистить chalk clear",Tr.tr("Drawing mode")),
        tool("freeze",Tr.tr("Screenshot frozen region"),"screenshot","снимок скриншот screenshot capture",Tr.tr("Screen capture & sharing")),
        tool("region",Tr.tr("Screenshot region"),"crop_free","снимок скриншот screenshot capture",Tr.tr("Screen capture & sharing")),
        tool("ocr",Tr.tr("Copy text from screen"),"content_copy","ocr распознать текст",Tr.tr("Screen capture & sharing")),
        tool("qr",Tr.tr("Copy QR code from screen"),"qr_code_scanner","qr код",Tr.tr("Screen capture & sharing")),
        tool("circle",Tr.tr("Circle to Search"),"image_search","обвести поиск объектив lens",Tr.tr("Screen capture & sharing")),
        ...(Recorder.busy ? [
            tool("stop",Recorder.running?Tr.tr("Stop recording"):Tr.tr("Cancel recording"),"stop","запись остановить record stop",Tr.tr("Screen recording")),
            ...(Recorder.running?[tool("pause",Recorder.paused?Tr.tr("Resume recording"):Tr.tr("Pause recording"),
                Recorder.paused?"play_arrow":"pause","запись пауза продолжить record resume",Tr.tr("Screen recording"))]:[])
        ] : [
            tool("record",Tr.tr("Record screen"),"videocam","запись экрана видео record screen",Tr.tr("Screen recording")),
            tool("audio",Tr.tr("Record with audio"),"mic","запись звук record audio",Tr.tr("Screen recording")),
            tool("area",Tr.tr("Record region"),"crop_free","запись области record region",Tr.tr("Screen recording")),
            tool("areaAudio",Tr.tr("Record region with sound"),"mic","запись области звук record region audio",Tr.tr("Screen recording"))
        ]),
        tool("shortcuts",Tr.tr("Keyboard shortcuts"),"keyboard","горячие клавиши сочетания shortcuts hotkeys",Tr.tr("Settings"))
    ]
    function matchTools(text:string,all=false):var {
        const q=text.trim().toLowerCase();
        if (!all && q.length<2) return [];
        const words=q.split(/\s+/);
        return tools.filter(a=>words.every(w=>a.keywords.includes(w)));
    }
    readonly property var integratedActions: GlobalConfig.utilities.comfort.launcherActions ? [
        {name:Tr.tr("Open home folder"),desc:Tr.tr("Use your default file manager"),icon:"home",onClicked:list=>{DesktopJobs.request("integration.open",{target:"home"});list.screenState.launcher=false;}},
        {name:Tr.tr("Open downloads"),desc:Tr.tr("Use your default file manager"),icon:"download",onClicked:list=>{DesktopJobs.request("integration.open",{target:"downloads"});list.screenState.launcher=false;}},
        {name:Tr.tr("Open trash"),desc:Tr.tr("Restore files in your file manager"),icon:"delete",onClicked:list=>{DesktopJobs.request("integration.open",{target:"trash"});list.screenState.launcher=false;}},
        {name:Tr.tr("File manager integration"),desc:Tr.tr("File managers and archive applications"),icon:"folder_open",onClicked:list=>{WindowFactory.openPage("file-integration");list.screenState.launcher=false;}},
        {name:Tr.tr("Focus & breaks"),desc:Tr.tr("Focus sessions and temporary wake locks"),icon:"timer",onClicked:list=>{WindowFactory.openPage("focus");list.screenState.launcher=false;}},
        {name:Tr.tr("Find my pointer now"),desc:Tr.tr("Highlight the pointer without moving it"),icon:"my_location",onClicked:list=>{CursorLocator.show();list.screenState.launcher=false;}},
        {name:Tr.tr("Remove clipboard formatting"),desc:Tr.tr("Prepare the current text for Ctrl+V"),icon:"format_clear",onClicked:list=>{Comfort.plainText();list.screenState.launcher=false;}}
    ] : []
    list: variants.instances
    function results(text: string): var {
        const queryText=transformSearch(text).trim().toLowerCase();
        return [...matchTools(queryText,true), ...query(text), ...integratedActions.filter(a=>a.name.toLowerCase().includes(queryText))];
    }
    useFuzzy: GlobalConfig.launcher.useFuzzy.actions

    Variants {
        id: variants

        model: {
            const enableDangerous = GlobalConfig.launcher.enableDangerousActions;
            return GlobalConfig.launcher.actions.values.filter(a => a.enabled && (enableDangerous || !a.dangerous));
        }

        Action {}
    }

    component Action: QtObject {
        required property var modelData
        readonly property string name: modelData.name ? Tr.trMarked(modelData.name) : Tr.trCtx("Unnamed", "launcher action with no name")
        readonly property string desc: modelData.description ? Tr.trMarked(modelData.description) : Tr.trCtx("No description", "launcher action with no description")
        readonly property string icon: modelData.icon ?? "help_outline"
        readonly property list<string> command: modelData.command ?? []
        readonly property bool enabled: modelData.enabled ?? true
        readonly property bool dangerous: modelData.dangerous ?? false

        function onClicked(list: AppList): void {
            if (command.length === 0)
                return;

            if (command[0] === "autocomplete" && command.length > 1) {
                list.search.text = `${GlobalConfig.launcher.actionPrefix}${command[1]} `;
            } else if (command[0] === "setMode" && command.length > 1) {
                list.screenState.launcher = false;
                Colours.setMode(command[1]);
            } else {
                list.screenState.launcher = false;
                if (!SessionManager.exec(command)) Apps.launchHere([...command],"");
            }
        }
    }
}
