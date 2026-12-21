import Quickshell
import Hyprstack.Config

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool controlCenter
    property bool withVitals: false
    function toggleControlCenter(showVitals = false) {
        if (!GlobalConfig.session.enabled) return;
        if (session && controlCenter) {
            if (showVitals && !withVitals) withVitals = true;
            else session = false;
            return;
        }
        withVitals = showVitals;
        controlCenter = true;
        session = true;
    }
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar
    property bool clipboard

    // Dashboard state
    property int dashboardTab
    property int dashboardMonth: -1 // Follow the system month until the user browses away.
}
