pragma ComponentBehavior: Bound
import Quickshell
import Hyprstack.I18n
import qs.components
import qs.services

Variants {
    model: Quickshell.screens
    TimedConfirmation {
        name: "display-confirmation"
        controller: DisplayProfiles
        symbol: "desktop_windows"
        duration: DisplayProfiles.settings.timeout ?? 15
        heading: Tr.tr("Keep these display settings?")
        detail: DisplayProfiles.pending?.label?Tr.tr("Display profile")+": "+DisplayProfiles.pending.label:Tr.tr("Check that all screens are visible and arranged correctly.")
        countdown: Tr.tr("Previous settings return automatically in %1 seconds.").arg(DisplayProfiles.secondsLeft)
    }
}
