import QtQuick
import "../../utils/scripts/wheel.js" as WheelSteps

MouseArea {
    readonly property var wheelState: ({})

    function onWheel(event: WheelEvent): void {
    }

    onWheel: event => {
        if (WheelSteps.step(wheelState, event.angleDelta.y, "vertical"))
            onWheel(event);
    }
}
