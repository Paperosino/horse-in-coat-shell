pragma Singleton

import Hyprstack
import Hyprstack.I18n
import Quickshell
import Hyprstack.Services
import Hyprstack.Config
import Hyprstack.Models
import qs.utils
import qs.services

Searcher {
    id: root

    function launch(entry: var): void {
        appDb.incrementFrequency(entry.id);

        if (entry.runInTerminal) {
            const terminal = GlobalConfig.general.apps.terminal;
            if (!terminal?.[0] || !entry.command?.[0]) {
                LaunchIssues.failed(entry.id, "terminal");
                return;
            }
            const command = [...terminal, `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, ...entry.command];
            if (Overview.active) launchForApp(command, entry.workingDirectory ?? "", entry.id);
            else if (!CUtils.execDetached({command, workingDirectory: entry.workingDirectory}))
                LaunchIssues.failed(entry.id, "terminal");
        } else launchDesktopEntry(entry, entry.id);
    }

    // Both applications and desktop actions use the catalogue's GIO
    // dispatch. Only the overview needs Hyprland to route a new process.
    function launchDesktopEntry(item: var, appId: string): void {
        if (!Overview.active) {
            item.execute();
            return;
        }
        const command = item.launchCommand();
        if (!command.length) {
            LaunchIssues.failed(appId, "launch");
            return;
        }
        launchForApp([...command], "", appId);
    }

    function launchHere(command: var, directory: string): void {
        launchForApp(command, directory, "hics");
    }
    function launchForApp(command: var, directory: string, appId: string): void {
        if (!Overview.active) {
            if (!CUtils.execDetached({command,workingDirectory:directory})) LaunchIssues.failed(appId, "launch");
            return;
        }
        // Capture the selection before the next navigation or IPC response.
        const request = JSON.stringify({argv:command,cwd:directory,monitor:Overview.monitorName,workspace:Overview.selectedWorkspace});
        Hypr.extras.request(`j/repl return hyprstack_layouts.overview_launch(${Hypr.luaJsonText(request)})`, (ok,result) => {
            if (!ok || result.trim() !== "true")
                LaunchIssues.failed(appId, "workspace");
            else Overview.refresh();
        });
    }

    function search(search: string): var {
        const prefix = GlobalConfig.launcher.specialPrefix;

        if (search.startsWith(`${prefix}i `)) {
            keys = ["id", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}c `)) {
            keys = ["categories", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}d `)) {
            keys = ["comment", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}e `)) {
            keys = ["execString", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}w `)) {
            keys = ["startupClass", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}g `)) {
            keys = ["genericName", "name"];
            weights = [0.9, 0.1];
        } else if (search.startsWith(`${prefix}k `)) {
            keys = ["keywords", "name"];
            weights = [0.9, 0.1];
        } else {
            keys = ["name"];
            weights = [1];

            if (!search.startsWith(`${prefix}t `))
                return query(search).map(e => e.entry);
        }

        const results = query(search.slice(prefix.length + 2)).map(e => e.entry);
        if (search.startsWith(`${prefix}t `))
            return results.filter(a => a.runInTerminal);
        return results;
    }

    function selector(item: var): string {
        return keys.map(k => item[k]).join(" ");
    }

    list: appDb.apps
    useFuzzy: GlobalConfig.launcher.useFuzzy.apps

    AppDb {
        id: appDb

        path: `${Paths.state}/apps.sqlite`
        favouriteApps: GlobalConfig.launcher.favouriteApps
        entries: ApplicationCatalogue.applications.values.filter(a => !Strings.testRegexList(GlobalConfig.launcher.hiddenApps, a.id))
    }
}
