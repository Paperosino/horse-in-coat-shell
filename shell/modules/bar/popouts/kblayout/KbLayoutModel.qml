pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Hyprstack
import Hyprstack.Config
import Hyprstack.I18n
import qs.services


Item {
    id: model

    property alias visibleModel: visibleModel
    readonly property int activeIndex: Hypr.keyboardIndex
    readonly property string activeLabel: Hypr.kbLayoutFull
    readonly property string layouts: Hypr.keyboard?.layout ?? ""
    property var _xkbMap: ({})
    onActiveIndexChanged: _rebuildVisible()
    onLayoutsChanged: refresh()

    function start() {
        xkbXmlBase.running = true;
        refresh();
    }
    function refresh() {
        _setLayouts(layouts);
        _rebuildVisible();
    }
    function switchTo(idx) {
        Hypr.selectLayout(idx);
    }

    function _buildXmlMap(xml) {
        const map = {};

        const re = /<name>\s*([^<]+?)\s*<\/name>[\s\S]*?<description>\s*([^<]+?)\s*<\/description>/g;

        let m;
        while ((m = re.exec(xml)) !== null) {
            const code = (m[1] || "").trim();
            const desc = (m[2] || "").trim();
            if (!code || !desc)
                continue;
            map[code] = _short(desc);
        }

        if (Object.keys(map).length === 0)
            return;

        _xkbMap = map;

        refresh();
    }

    function _short(desc) {
        const m = desc.match(/^(.*)\((.*)\)$/);
        if (!m)
            return desc;
        const lang = m[1].trim();
        const region = m[2].trim();
        const code = (region.split(/[,\s-]/)[0] || region).slice(0, 2).toUpperCase();
        // TRANSLATORS: %1 = language, %2 = layout code
        return Tr.trCtx("%1 (%2)", "keyboard layout language and code").arg(lang).arg(code);
    }

    function _setLayouts(raw) {
        const parts = raw.split(",").map(s => s.trim()).filter(Boolean);
        layoutsModel.clear();

        let idx = 0;

        for (const p of parts) {
            layoutsModel.append({
                layoutIndex: idx,
                token: p,
                label: _pretty(p)
            });
            idx++;
        }
    }

    function _rebuildVisible() {
        visibleModel.clear();

        let arr = [];
        for (let i = 0; i < layoutsModel.count; i++)
            arr.push(layoutsModel.get(i));

        arr = arr.filter(i => i.layoutIndex !== activeIndex);
        arr.forEach(i => visibleModel.append(i));

        if (!GlobalConfig.utilities.toasts.kbLimit)
            return;

        if (layoutsModel.count > 4) {
            Toaster.toast(Tr.tr("Keyboard layout limit"), Tr.tr("XKB supports only 4 layouts at a time"), "warning");
        }
    }

    function _pretty(token) {
        const code = token.replace(/\(.*\)$/, "").trim();
        if (_xkbMap[code])
            // TRANSLATORS: %1 = layout code, %2 = layout name
            return Tr.trCtx("%1 - %2", "keyboard layout code and name").arg(code.toUpperCase()).arg(_xkbMap[code]);
        // TRANSLATORS: %1 = layout code, %2 = layout name
        return Tr.trCtx("%1 - %2", "keyboard layout code and name").arg(code.toUpperCase()).arg(code);
    }

    visible: false

    ListModel {
        id: visibleModel
    }

    ListModel {
        id: layoutsModel
    }

    Process {
        id: xkbXmlBase

        command: ["xmllint", "--xpath", "//layout/configItem[name and description]", `${Hypr.xkbRulesDir}/base.xml`]
        stdout: StdioCollector {
            onStreamFinished: model._buildXmlMap(text)
        }
        onExited: code => { if (code !== 0) xkbXmlEvdev.running = true; }
    }

    Process {
        id: xkbXmlEvdev

        command: ["xmllint", "--xpath", "//layout/configItem[name and description]", `${Hypr.xkbRulesDir}/evdev.xml`]
        stdout: StdioCollector {
            onStreamFinished: model._buildXmlMap(text)
        }
    }

}
