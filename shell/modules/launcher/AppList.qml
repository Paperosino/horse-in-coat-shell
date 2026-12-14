pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import qs.utils
import qs.modules.nexus
import "Query.js" as Query
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.launcher.items
import qs.modules.launcher.services

StyledListView {
    id: root

    required property SearchBar search
    required property ScreenState screenState

    property bool active: screenState.launcher
    property bool favoritesOnly: false
    property bool suppressApps: false
    property string fileMessage: Tr.tr("No results")
    function applicationsFor(text: string): var {
        const apps=Apps.search(text);
        if (favoritesOnly) return apps.filter(a=>Strings.testRegexList(GlobalConfig.launcher.favouriteApps,a.id));
        const tools=Actions.matchTools(text);
        return tools.length ? [...tools,...apps] : apps;
    }
    signal appLaunched()

    property var fileResults:[]
    property int fileRequest:0
    property bool retrySearch:false
    property DesktopBackend filesBackend:DesktopBackend{}
    Timer {
        id:fileSearchDelay;interval:180
        onTriggered:{
            if (!root.active) return;
            if (root.filesBackend.busy) { root.retrySearch=true; return; }
            const mode=root.stateForText(root.search.text);
            const query=(mode==="apps" ? root.search.text : root.search.text.slice((GlobalConfig.launcher.actionPrefix+mode+" ").length)).trim();
            const generation=++root.fileRequest;
            const op=mode==="symbols"?"input.symbols":query?"search.query":"search.recent";
            root.filesBackend.call(op,mode==="symbols"?{query,category:query?"all":"emoji"}:query?{query}: {},value=>{
                if(root.retrySearch){root.retrySearch=false;if(root.active)fileSearchDelay.restart();}
                if(generation!==root.fileRequest||root.stateForText(root.search.text)!==mode)return;
                if (!root.active) return;
                const issue = value.error?.includes("org.hics.Desktop1")
                    ? Tr.tr("The hics desktop service is unavailable. Check your session services.") : value.error;
                root.fileMessage=issue || Tr.tr("No results");
                const rows=(value.items??[]).map(item=>mode==="symbols" ?
                    {name:item.text+"  "+item.name,desc:item.code??"",icon:"mood",onClicked:list=>{
                        root.filesBackend.call("input.copy",{text:item.text});
                        list.screenState.launcher=false;
                    }} :
                    {name:item.name,filePath:item.path,desc:item.path,icon:"description",onClicked:list=>{
                        Apps.launchHere(["gio","open",item.path],"");
                        if (!Overview.active) list.screenState.launcher=false;
                    }});
                if (mode==="files" && !rows.length)
                    rows.push({name:Tr.tr("File search"),desc:value.error?.includes("org.hics.Desktop1") ? Tr.tr("Desktop service unavailable") : issue || Tr.tr("Choose folders and build the index"),icon:"manage_search",onClicked:list=>{
                        list.screenState.launcher=false;
                        WindowFactory.openPage("file-search");
                    }});
                root.fileResults=rows;
            });
        }
    }
    property int scriptGeneration: 0
    property var scriptRows: null
    property string scriptMessage: ""
    FeatureBackend { id: scriptBackend; helper: "launcher_script.py" }

    function runScript(entry: var, selected: var, data: string): void {
        if (!active || scriptBackend.busy) return;
        const argv = Array.isArray(entry.exec) ? entry.exec : Query.argv(String(entry.exec ?? ""));
        const generation = ++scriptGeneration;
        scriptMessage = entry.name + "…";
        scriptRows = [];
        scriptBackend.call([], {argv, selected:selected?.value, info:selected?.info, data}, result => {
            if (!active || generation !== scriptGeneration) return;
            scriptMessage = result.error || result.message || Tr.tr("No results");
            if (result.error) return;
            if (!result.rows?.length && !result.message) {
                screenState.launcher = false;
                return;
            }
            scriptRows = (result.rows ?? []).map(row => ({
                name:row.label, desc:result.prompt || entry.name, icon:"terminal",
                onClicked:() => root.runScript(entry, row, result.data ?? "")
            }));
        });
    }

    function resetScript(): void {
        ++scriptGeneration;
        scriptRows = null;
        scriptMessage = "";
    }
    readonly property alias extensionRows: extensions.rows
    ExtensionSearch {
        id: extensions
        searching: root.active && !root.search.text.startsWith("@") && ["apps","actions"].includes(root.stateForText(root.search.text,true))
        text: root.search.text.startsWith(GlobalConfig.launcher.actionPrefix)
            ? root.search.text.slice(GlobalConfig.launcher.actionPrefix.length).replace(/^\s+/, "") : root.search.text
    }
    property string displayText

    readonly property string requestedState: stateForText(search.text)
    readonly property string displayState: stateForText(displayText)

    function syncDisplayText(): void {
        if (active && requestedState === displayState)
            displayText = search.text;
    }

    function stateForText(text: string, builtinOnly = false): string {
        if (text.startsWith("@")) return "actions";
        if (text.startsWith("!")) return "run";
        if (text.startsWith("=") || (LauncherPrefs.autoCalc && Query.math(text))) return "calc";
        const prefix = GlobalConfig.launcher.actionPrefix;
        if (text.startsWith(prefix)) {
            for (const action of ["calc", "scheme", "variant", "files", "symbols", "script", "snip", "link"])
                if (text.startsWith(`${prefix}${action} `))
                    return action;

            return "actions";
        }

        if (!builtinOnly && extensions.matching.length) return "actions";
        return "apps";
    }

    function resultsForText(text: string): var {
        switch (stateForText(text)) {
        case "script": {
            if (scriptRows !== null) return scriptRows;
            const query = text.slice(GlobalConfig.launcher.actionPrefix.length+7).trim().toLowerCase();
            return LauncherPrefs.scripts.entries.filter(entry => entry.keyword.toLowerCase().startsWith(query))
                .map(entry => ({key:entry.keyword,name:entry.name,desc:entry.keyword,icon:"terminal",
                    onClicked:() => root.runScript(entry, null, "")}));
        }
        case "snip":
        case "link": {
            const link = stateForText(text) === "link";
            const query = text.slice(GlobalConfig.launcher.actionPrefix.length + 5).trim();
            const keyword = query.split(/\s+/, 1)[0].toLowerCase();
            const argument = query.slice(keyword.length).trim();
            const entries = link ? LauncherPrefs.quicklinks.entries : LauncherPrefs.snippets.entries;
            return entries.filter(row => (argument ? row.keyword.toLowerCase() === keyword :
                row.keyword.toLowerCase().startsWith(keyword) || row.name.toLowerCase().includes(keyword))
                && (link ? typeof row.url === "string" && !!Query.quicklink(row.url, argument) :
                    typeof row.text === "string" && row.text.length > 0 && row.text.length <= 16384))
                .map(row => ({key:row.keyword, copyValue:link ? Query.quicklink(row.url, argument) : "", name:row.name, desc:row.keyword, icon:link ? "open_in_new" : "content_copy",
                    onClicked:list => {
                        if (link) Qt.openUrlExternally(Query.quicklink(row.url, argument));
                        else {
                            const clip = row.text.includes("{clipboard}") ? Quickshell.clipboardText : "";
                            Quickshell.clipboardText = Query.expandSnippet(row.text, new Date(), clip ?? "").text;
                        }
                        list.screenState.launcher = false;
                    }}));
        }
        case "run": {
            const args=Query.argv(text.slice(1));
            if (!args.length) return [];
            return [{name:Tr.tr("Run command"),desc:text.slice(1).trim(),icon:"terminal",onClicked:list=>{
                Apps.launchHere(args,"");
                if (!Overview.active) list.screenState.launcher=false;
            }}];
        }
        case "symbols":
        case "files":
            return fileResults;
        case "actions":
            if (text.startsWith("@")) return Radio.results(text);
            return extensions.matching.length ? extensions.rows : [...extensions.rows,...Actions.results(text)];
        case "calc":
            return [0];
        case "scheme":
            return Schemes.query(text);
        case "variant":
            return M3Variants.query(text);
        default:
            return active && !suppressApps ? applicationsFor(text) : [];
        }
    }

    model: ScriptModel {
        values: root.resultsForText(root.displayText)
        onValuesChanged: root.currentIndex = 0
    }

    spacing: Tokens.spacing.small
    orientation: Qt.Vertical
    implicitHeight: (Tokens.sizes.launcher.itemHeight + spacing) * Math.min(Config.launcher.maxShown, count) - spacing

    preferredHighlightBegin: 0
    preferredHighlightEnd: height
    highlightRangeMode: ListView.ApplyRange

    highlightFollowsCurrentItem: false
    highlight: StyledRect {
        radius: Tokens.rounding.large
        color: Colours.palette.m3onSurface
        opacity: 0.08

        y: root.currentItem?.y ?? 0
        implicitWidth: root.width
        implicitHeight: root.currentItem?.implicitHeight ?? 0

        Behavior on y {
            Anim {}
        }
    }

    state: active ? requestedState : displayState

    onStateChanged: {
        if (state === "scheme" || state === "variant")
            Schemes.reload();
    }

    onActiveChanged: {
        resetScript();
        if (active) displayText = search?.text ?? "";
        else { ++fileRequest; fileSearchDelay.stop(); fileResults=[]; }
    }
    Component.onCompleted: displayText = search.text

    states: [
        State {name:"script";PropertyChanges {root.delegate:actionItem}},
        State {name:"snip";PropertyChanges {root.delegate:actionItem}},
        State {name:"link";PropertyChanges {root.delegate:actionItem}},
        State {name:"run";PropertyChanges {root.delegate:actionItem}},
        State {name:"files";PropertyChanges {root.delegate:actionItem}},
        State {name:"symbols";PropertyChanges {root.delegate:actionItem}},
        State {
            name: "apps"

            PropertyChanges {
                root.delegate: appItem
            }
        },
        State {
            name: "actions"

            PropertyChanges {
                root.delegate: actionItem
            }
        },
        State {
            name: "calc"

            PropertyChanges {
                root.delegate: calcItem
            }
        },
        State {
            name: "scheme"

            PropertyChanges {
                root.delegate: schemeItem
            }
        },
        State {
            name: "variant"

            PropertyChanges {
                root.delegate: variantItem
            }
        }
    ]

    transitions: Transition {
        SequentialAnimation {
            ParallelAnimation {
                Anim {
                    target: root
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardAccel
                }
                Anim {
                    target: root
                    property: "scale"
                    from: 1
                    to: 0.9
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardAccel
                }
            }
            PropertyAction {
                target: root
                property: "delegate"
                value: null
            }
            ScriptAction {
                script: root.displayText = root.search.text
            }
            PropertyAction {
                target: root
                property: "delegate"
            }
            ParallelAnimation {
                Anim {
                    target: root
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardDecel
                }
                Anim {
                    target: root
                    property: "scale"
                    from: 0.9
                    to: 1
                    duration: Tokens.anim.durations.small
                    easing: Tokens.anim.standardDecel
                }
            }
            PropertyAction {
                targets: [root.add, root.remove]
                property: "enabled"
                value: true
            }
        }
    }

    StyledScrollBar.vertical: StyledScrollBar {
        flickable: root
    }

    add: Transition {
        enabled: !root.state

        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            from: 0
            to: 1
        }
    }

    remove: Transition {
        enabled: !root.state

        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            from: 1
            to: 0
        }
    }

    move: Transition {
        Anim {
            property: "y"
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
    }

    addDisplaced: Transition {
        Anim {
            property: "y"
            type: Anim.StandardSmall
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
    }

    displaced: Transition {
        Anim {
            property: "y"
        }
        Anim {
            type: Anim.DefaultEffects
            property: "opacity"
            to: 1
        }
    }

    Component {
        id: appItem

        AppItem {
            screenState: root.screenState
            onLaunched: root.appLaunched()
        }
    }

    Component {
        id: actionItem

        ActionItem {
            list: root
        }
    }

    Component {
        id: calcItem

        CalcItem {
            list: root
        }
    }

    Component {
        id: schemeItem

        SchemeItem {
            list: root
        }
    }

    Component {
        id: variantItem

        VariantItem {
            list: root
        }
    }

    Connections {
        function onTextChanged() {
            root.resetScript();
            ++root.fileRequest;
            root.retrySearch=false;
            root.fileResults=[];
            const mode=root.stateForText(root.search.text);
            if(root.active && (["files","symbols"].includes(mode) || (LauncherPrefs.suggestFiles && mode==="apps" && !root.favoritesOnly && root.search.text.trim().length>=3))){
                root.fileMessage=Tr.tr("Searching…");
                fileSearchDelay.restart();
            }
            else {fileSearchDelay.stop();root.fileResults=[];}
            root.syncDisplayText();
        }

        target: root.search
    }

    Connections {
        function onLauncherChanged() {
            root.syncDisplayText();
        }

        target: root.screenState
    }
}
