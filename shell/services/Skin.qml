pragma Singleton
import QtQuick
import Quickshell
import Hyprstack.Config
import qs.services

Singleton {
    function ink(screenName: string): color {
        const cfg = GlobalConfig.forScreen(screenName);
        if (!cfg.appearance.transparency.enabled || GlobalConfig.appearance.highContrast)
            return Colours.palette.m3onSurface;
        return Colours.wallLuminance > 0.52 ? Qt.rgba(0,0,0,1) : Qt.rgba(1,1,1,1);
    }
    function ms(duration: real): int {
        return GlobalConfig.appearance.reducedMotion ? 0 : Math.max(0,Math.round(duration));
    }
    function mix(a: color,b: color,t: real): color {
        const f = Math.max(0,Math.min(1,t));
        return Qt.rgba(a.r+(b.r-a.r)*f,a.g+(b.g-a.g)*f,a.b+(b.b-a.b)*f,a.a+(b.a-a.a)*f);
    }
}
