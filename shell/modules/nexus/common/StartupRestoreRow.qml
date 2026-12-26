pragma ComponentBehavior: Bound
import QtQuick
import Hyprstack.I18n
import qs.services

RowButton {
    id: root
    property var review: null
    property var selectedSections: []
    property bool stale: false
    readonly property var labels: ({
        "shell.json": Tr.tr("Main shell settings"), "shell-tokens.json": Tr.tr("Shell style tokens"),
        "panels.json": Tr.tr("Panels"), "dock.json": Tr.tr("Dock"), "effects.json": Tr.tr("Effects")
    })
    function showReview(result: var): void {
        if (!result?.startupReview) return;
        stale = !!result.reviewChanged;
        selectedSections = [];
        review = result.startupReview;
    }
    readonly property bool retrying: DesktopConfiguration.rollbackCount > 0
    text: retrying ? Tr.tr("Retry settings rollback now") : Tr.tr("Try working startup settings")
    icon: "restore"
    trailingIcon: retrying ? "refresh" : "chevron_right"
    subtext: retrying ? DesktopConfiguration.rollbackMessage
        : DesktopConfiguration.data.startupCheckpoint?.error ? Tr.tr("The startup checkpoint is damaged.")
        : !DesktopConfiguration.data.startupCheckpoint?.available ? Tr.tr("No working startup checkpoint is available.")
        : Tr.tr("Choose which settings to try for 30 seconds.")
    disabled: DesktopConfiguration.busy || (!retrying && (!!DesktopConfiguration.pending || !DesktopConfiguration.data.startupCheckpoint?.available))
    onClicked: {
        if (retrying) DesktopConfiguration.revert();
        else DesktopConfiguration.call("inspect-startup", {}, result => root.showReview(result));
    }
    onRetryingChanged: if (retrying) review = null;

    readonly property SettingsSheet sheet: SettingsSheet {
        parent: root
        title: Tr.tr("Review what changes")
        requested: !!root.review
        onDismissed: root.review = null
        FeatureError { error: DesktopConfiguration.error }
        FeatureError { error: root.stale ? Tr.tr("Settings changed. Review the updated selection before trying again.") : "" }
        SettingsCard {
            title: root.review?.sections.length ? Tr.tr("Try working startup settings") : Tr.tr("Startup settings already match")
            description: root.review?.sections.length ? Tr.tr("Only selected sections will change. Without confirmation, the previous settings return after 30 seconds.") : ""
            icon: "restore"
            Repeater {
                model: root.review?.sections ?? []
                delegate: ToggleRow {
                    required property var modelData
                    text: root.labels[modelData.section] ?? modelData.section
                    subtext: Tr.tr("Changed top-level settings: %1").arg(modelData.count)
                    checked: root.selectedSections.includes(modelData.section)
                    onToggled: root.selectedSections = checked ? [...root.selectedSections, modelData.section]
                        : root.selectedSections.filter(name => name !== modelData.section)
                }
            }
            RowButton {
                text: Tr.tr("Try selected sections")
                icon: "play_arrow"
                visible: !!root.review?.sections.length
                disabled: root.disabled || !root.selectedSections.length
                onClicked: DesktopConfiguration.call("restore-startup", {
                    sections: root.selectedSections, revision: root.review.revision
                }, result => {
                    if (!root.review) return;
                    if (result?.pending?.token) root.review = null;
                    else root.showReview(result);
                })
            }
        }
    }
}
