import QtQuick
import Quickshell
import Hyprstack.Services
import Hyprstack.Config
import qs.services

Scope {
    id: root
    VpnAuthentication {}
    property bool backgroundStarted: false
    function startBackgroundServices(): void {
        if (backgroundStarted) return;
        backgroundStarted = true;
        Hypr.extras.request('eval if hics_shortcuts and hics_shortcuts.plain then hics_shortcuts.plain("ready") end if hl.plugin.hics_windows and hl.plugin.hics_windows.shell_ready then hl.plugin.hics_windows.shell_ready() end', () => Hypr.seedFocus());
        const services = [Comfort, HungApplications, CaptivePortal, DesktopIntegrationMonitor, DefaultApps];
        Weather.reload();
    }
    Connections {
        target: StartupPerformance
        function onFirstFrameChanged(): void { if (StartupPerformance.firstFrame) Qt.callLater(root.startBackgroundServices); }
    }
    Timer {interval:60000;running:StartupPerformance.firstFrame && GlobalConfig.general.maintenance.automaticThumbnailCleanup;triggeredOnStart:true;repeat:true;onTriggered:DesktopConveniences.automaticCleanup(GlobalConfig.general.maintenance.thumbnailRetentionDays)}

    Component.onCompleted: {
        // Force certain singletons to load on shell init instead of lazily

        StartupPerformance;
        if (StartupPerformance.firstFrame) Qt.callLater(root.startBackgroundServices);
        DesktopJobs;
        ApplicationLayouts;
        DesktopConfiguration;
        DisplayProfiles;
        LayoutModes;
        Plugins;
        LiveWallpapers;
        ThemeAutomation;
        IdleInhibitor;
        PerformancePolicy;
        GameMode;
        Notifs;
        Players;
        WindowSwitcher;
        Brightness;

        if (GlobalConfig.utilities.vpn.enabled)
            VPN;
    }
}
