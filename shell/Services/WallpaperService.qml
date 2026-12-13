pragma Singleton
import Quickshell
import qs.services
Singleton {
    readonly property string currentWallpaper: Wallpapers.actualCurrent
    function getWallpaper(screen = null): string { return Wallpapers.actualCurrent; }
    function screenName(screen: var): string { return screen?.name ?? ""; }
    function setWallpaper(path: string, screen = null): void {
        const output = screenName(screen);
        if (output) LiveWallpapers.save(output, Object.assign({}, LiveWallpapers.forScreen(output), {kind: "static"}));
        Wallpapers.setWallpaper(path);
    }
}
