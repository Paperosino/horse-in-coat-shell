pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Hyprstack.Services
import qs.services
import qs.utils

Singleton {
    id: root

    property var pinned: []
    property var order: []
    property bool loaded: false

    readonly property var startupEntries: {
        const entries = new Map();
        for (const entry of ApplicationCatalogue.applications.values) {
            const key = entry.startupClass?.toLowerCase();
            if (key && !entries.has(key)) entries.set(key, entry);
        }
        return entries;
    }
    function lookup(app: string): var {
        return startupEntries.get(app.toLowerCase())
            ?? ApplicationCatalogue.heuristicLookup(app)
            ?? ApplicationCatalogue.heuristicLookup(app.replace(/-browser$/, ""))
            ?? ApplicationCatalogue.heuristicLookup(app.replace(/\.desktop$/, "").split(".").pop());
    }


    // Observe only fields that affect membership. Titles, focus and geometry
    // are live on each toplevel and need no new list or icon lookups.
    function inputs(screen: ShellScreen): var {
        const windows = Hypr.taskWindows(screen).slice();
        return { windows, classes: windows.map(w => w.lastIpcObject.class),
            ids: windows.map(w => w.lastIpcObject.stableId),
            entries: startupEntries, pinned, order };
    }

    function reconcile(input: var, previous: var): var {
        if (!input) return null;
        const old = previous?.input;
        if (old && old.entries === input.entries && old.pinned === input.pinned && old.order === input.order
                && old.windows.length === input.windows.length
                && old.windows.every((w, i) => w === input.windows[i] && old.classes[i] === input.classes[i]
                    && old.ids[i] === input.ids[i]))
            return previous;

        const byKey = new Map();
        const windows = input.windows.slice().sort((a, b) =>
            a.lastIpcObject.stableId.localeCompare(b.lastIpcObject.stableId));
        for (const window of windows) {
            const app = window.lastIpcObject.class;
            const entry = lookup(app);
            const key = entry?.id ?? app.toLowerCase();
            if (!byKey.has(key)) byKey.set(key, { app, key, entry, windows: [] });
            byKey.get(key).windows.push(window);
        }
        for (const key of input.pinned) {
            if (byKey.has(key)) continue;
            const entry = ApplicationCatalogue.byId(key) ?? lookup(key);
            if (entry) byKey.set(key, { app: key, key, entry, windows: [] });
        }
        // Keep surviving apps in place when the oldest window in a group
        // exits. Explicit pinning and drag order take precedence.
        const keys = new Set(input.order);
        for (const group of previous?.groups ?? []) keys.add(group.key);
        for (const key of byKey.keys()) keys.add(key);
        const groups = [];
        for (const key of keys)
            if (byKey.has(key)) groups.push(byKey.get(key));
        return { input, byKey, groups };
    }

    function persist(): void {
        if (loaded)
            storage.setText(JSON.stringify({ pinned: pinned, order: order }));
    }

    function togglePin(id: string): void {
        if (!id || !loaded) return;
        pinned = pinned.includes(id) ? pinned.filter(key => key !== id) : [...pinned, id];
        if (!order.includes(id)) order = [...order, id];
        persist();
    }

    function move(id: string, target: string, after: bool, visibleIds: var): void {
        if (!loaded || id === target || !visibleIds.includes(id) || !visibleIds.includes(target)) return;
        const next = [...order];
        for (const key of visibleIds)
            if (!next.includes(key)) next.push(key);
        next.splice(next.indexOf(id), 1);
        next.splice(next.indexOf(target) + (after ? 1 : 0), 0, id);
        order = next;
        persist();
    }

    FileView {
        id: storage
        path: `${Paths.config}/taskbar.json`
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.pinned = [...new Set((data.pinned ?? []).filter(id => typeof id === "string"))];
                root.order = [...new Set((data.order ?? []).filter(id => typeof id === "string"))];
            } catch (error) {
                console.warn(`Unable to load taskbar preferences: ${error}`);
            }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
