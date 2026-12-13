import Quickshell
import Hyprstack.Config

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool controlCenter
    function toggleControlCenter() {
        if (session && controlCenter) session=false;
        else if (GlobalConfig.session.enabled) {controlCenter=true; session=true;}
    }
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar
    property bool clipboard

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()
}
