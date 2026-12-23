pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Hyprstack
import Hyprstack.Config
import qs.components
import qs.services
import qs.modules.nexus

Item {
    id: root

    readonly property int spacing: Tokens.spacing.small
    readonly property Region issueInput: Region {}
    property bool flag

    function shouldShowToast(toast: Toast): bool {
        if (!Notifs.hasFullscreen())
            return true;
        if (GlobalConfig.utilities.toasts.fullscreen === "all")
            return true;
        if (GlobalConfig.utilities.toasts.fullscreen === "important")
            return toast.type === Toast.Warning || toast.type === Toast.Error;
        return false;
    }

    implicitWidth: Tokens.sizes.utilities.toastWidth - Tokens.padding.medium * 2
    implicitHeight: {
        let h = -spacing;
        for (let i = 0; i < repeater.count; i++) {
            const item = repeater.itemAt(i) as ToastWrapper;
            if (!item.modelData.closed && !item.previewHidden)
                h += item.implicitHeight + spacing;
        }
        return h;
    }

    Repeater {
        id: repeater

        model: ScriptModel {
            values: {
                const toasts = [];
                let count = 0;
                for (const toast of Toaster.toasts) {
                    if (!root.shouldShowToast(toast))
                        continue;
                    toasts.push(toast);
                    if (!toast.closed) {
                        count++;
                        if (count > root.Config.utilities.maxToasts)
                            break;
                    }
                }
                return toasts;
            }
            onValuesChanged: root.flagChanged()
        }

        ToastWrapper {}
    }

    component ToastWrapper: MouseArea {
        id: toast

        required property int index
        required property Toast modelData

        readonly property bool previewHidden: {
            let extraHidden = 0;
            for (let i = 0; i < index; i++)
                if (Toaster.toasts[i].closed)
                    extraHidden++;
            return index >= Config.utilities.maxToasts + extraHidden;
        }

        onPreviewHiddenChanged: {
            if (initAnim.running && previewHidden)
                initAnim.stop();
        }

        opacity: modelData.closed || previewHidden ? 0 : 1
        scale: modelData.closed || previewHidden ? 0.7 : 1

        anchors.bottomMargin: {
            root.flag; // Force update
            let y = 0;
            for (let i = 0; i < index; i++) {
                const item = repeater.itemAt(i) as ToastWrapper;
                if (item && !item.modelData.closed && !item.previewHidden)
                    y += item.implicitHeight + root.spacing;
            }
            return y;
        }

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        implicitHeight: toastInner.implicitHeight

        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        readonly property bool actionable: !!modelData.issue.stamp
        enabled: !previewHidden && !modelData.closed
        cursorShape: actionable ? Qt.PointingHandCursor : Qt.ArrowCursor
        Accessible.role: Accessible.Button
        Accessible.name: modelData.title + " " + modelData.message
        Accessible.onPressAction: activate()
        function activate(): void {
            if (!enabled) return;
            if (modelData.issue.healingId) WindowFactory.openPage("self-healing");
            else if (actionable) LaunchIssues.open(modelData.issue);
            modelData.close();
        }
        onClicked: event => {
            if (event.button === Qt.LeftButton) activate();
            else modelData.close();
        }

        readonly property Region hit: Region {
            x: root.parent.x + root.x + toast.x + (toast.width - width) / 2
            y: root.parent.y + root.y + toast.y + (toast.height - height) / 2
            width: toast.actionable && toast.enabled && toast.visible && toast.opacity > 0 ? toast.width * toast.scale : 0
            height: width ? toast.height * toast.scale : 0
            radius: toastInner.radius * toast.scale
        }
        Component.onCompleted: {
            modelData.lock(this);
            if (actionable) root.issueInput.regions.push(hit);
        }

        Anim {
            id: initAnim

            Component.onCompleted: running = !toast.previewHidden

            target: toast
            properties: "opacity,scale"
            from: 0
            to: 1
        }

        ParallelAnimation {
            running: toast.modelData.closed
            onStarted: toast.anchors.bottomMargin = toast.anchors.bottomMargin
            onFinished: toast.modelData.unlock(toast)

            Anim {
                type: Anim.DefaultEffects
                target: toast
                property: "opacity"
                to: 0
            }
            Anim {
                target: toast
                property: "scale"
                to: 0.7
            }
        }

        ToastItem {
            id: toastInner

            modelData: toast.modelData
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }

        Behavior on anchors.bottomMargin {
            Anim {}
        }
    }
}
