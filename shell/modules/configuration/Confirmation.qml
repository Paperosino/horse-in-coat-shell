pragma ComponentBehavior: Bound
import Quickshell
import Hyprstack.I18n
import qs.components
import qs.services

Variants {
    model: DesktopConfiguration.rollbackCount ? [] : Quickshell.screens
    TimedConfirmation {
        name: "configuration-confirmation"
        controller: DesktopConfiguration
        symbol: "palette"
        duration: 30
        heading: Tr.tr("Keep this desktop profile?")
        detail: DesktopConfiguration.pending?.name?Tr.tr("Desktop profile")+": "+DesktopConfiguration.pending.name:Tr.tr("Explore the desktop before keeping this appearance. Your previous configuration is ready to return.")
        countdown: Tr.tr("The previous desktop returns in %1 seconds.").arg(DesktopConfiguration.secondsLeft)
    }
}
