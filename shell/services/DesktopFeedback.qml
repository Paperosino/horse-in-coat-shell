pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.I18n
import qs.utils
import "FeedbackSchema.js" as Schema

Singleton {
    id: root
    readonly property var nightSchema: Schema.NightLight
    readonly property var soundSchema: Schema.InterfaceSounds
    property var night: ({enabled:false})
    property var sounds: ({enabled:false})
    property bool ready: false
    property bool writing: false
    property bool pending: false
    property string error: ""

    readonly property var basicEvents: soundSchema.filter(row =>
        row.type === "bool" && row.key !== "quiet" && row.default).map(row => row.key)

    function withBasicEvents(values: var): var {
        const updated = Object.assign({}, values);
        for (const key of basicEvents) updated[key] = true;
        return updated;
    }

    function upgradeSounds(values: var): var {
        if (!values || values.eventDefaultsVersion === 1) return values;
        // The old store serialized every switch, even untouched defaults.
        // Upgrade only its original event mask or that mask with USB enabled.
        const old = ["message", "capture", "plug", "unplug", "installStart", "installDone", "installFail"];
        const usbPair = values.usbIn === true && values.usbOut === true;
        for (const spec of soundSchema) {
            if (spec.type !== "bool" || spec.key === "quiet") continue;
            const key = spec.key;
            const expected = old.includes(key) || (usbPair && (key === "usbIn" || key === "usbOut"));
            if (values[key] !== expected) return values;
        }
        return withBasicEvents(values);
    }

    function validated(schema, values) {
        const result = {enabled:values?.enabled === true};
        for (const row of schema) {
            const v = values?.[row.key];
            const valid = row.type === "int" ? Number.isInteger(v) && v>=row.min && v<=row.max
                : row.type === "bool" ? typeof v === "boolean" : typeof v === "string";
            result[row.key] = valid ? v : row.default;
        }
        if (schema === soundSchema) {
            result.eventDefaultsVersion = 1;
            result.scheme = typeof values?.scheme === "string" ? values.scheme : "freedesktop";
            result.schemeName = typeof values?.schemeName === "string" ? values.schemeName : "FreeDesktop";
            const files = {};
            for (const spec of schema) {
                if (spec.type !== "bool" || spec.key === "quiet") continue;
                const path = values?.schemeFiles?.[spec.key];
                if (typeof path === "string" && path.startsWith("/") && path.length <= 4096)
                    files[spec.key] = path;
            }
            result.schemeFiles = files;
        }
        return result;
    }
    readonly property var defaults: {
        const values = {};
        for (const spec of soundSchema) values[spec.key] = spec.default;
        return values;
    }
    function soundFile(options: var, key: string): string {
        const field = key + "File";
        const value = options[field];
        if (value && value !== defaults[field]) return value;
        return options.schemeFiles?.[key] ?? defaults[field] ?? "";
    }
    function apply(data) {
        night = validated(nightSchema,data.night);
        sounds = validated(soundSchema,upgradeSounds(data.sounds));
        ready = true;
        error = "";
    }
    function update(group, patch) {
        if (!ready) return;
        if (group === "night") night = validated(nightSchema,Object.assign({},night,patch));
        else sounds = validated(soundSchema,Object.assign({},sounds,patch));
        pending = true;
        Qt.callLater(flush);
    }
    function flush() {
        if (writing || !pending) return;
        writing = true;
        pending = false;
        store.setText(JSON.stringify({night,sounds}));
    }
    function migrate(old) {
        function previous(id) {
            return Object.assign({},old.settings?.[id],{enabled:old.enabled?.[id] === true});
        }
        apply({night:previous("night-light"),sounds:previous("ui-sounds")});
        pending = true;
        Qt.callLater(flush);
    }
    FileView {
        id: legacy
        printErrors: false
        onLoaded: {
            try { root.migrate(JSON.parse(text())); }
            catch (_) { root.error = Tr.tr("Cannot read previous sound and display settings"); }
        }
        onLoadFailed: reason => {
            if (reason === FileViewError.FileNotFound) root.migrate({});
            else root.error = Tr.tr("Cannot read previous sound and display settings");
        }
    }
    FileView {
        id: store
        path: Paths.config+"/desktop-feedback.json"
        printErrors: false
        watchChanges: true
        atomicWrites: true
        blockWrites: false
        onFileChanged: if (!root.writing && !root.pending) reload()
        onLoaded: {
            if (root.pending || root.writing) return;
            try { root.apply(JSON.parse(text())); }
            catch (_) { root.error = Tr.tr("Cannot read desktop-feedback.json"); }
        }
        onLoadFailed: reason => {
            if (reason === FileViewError.FileNotFound && !root.ready)
                legacy.path = Paths.config+"/plugins.json";
            else root.error = Tr.tr("Cannot read desktop-feedback.json");
        }
        onSaved: { root.writing=false; root.error=""; Qt.callLater(root.flush); }
        onSaveFailed: {
            root.writing=false;
            root.error=Tr.tr("Cannot save desktop-feedback.json");
        }
    }
}
