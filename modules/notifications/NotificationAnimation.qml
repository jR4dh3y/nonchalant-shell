import QtQuick
import qs.modules.theme

ParallelAnimation {
    id: root
    required property Item targetItem
    signal destroyFinished()

    function startDestroy(): void {
        if (!running)
            start();
    }

    NumberAnimation {
        target: root.targetItem
        property: "scale"
        to: 0.965
        duration: Motion.collapseDuration
        easing.type: Easing.OutCubic
    }
    NumberAnimation {
        target: root.targetItem
        property: "opacity"
        to: 0
        duration: Motion.collapseDuration
        easing.type: Easing.OutQuad
    }
    onFinished: root.destroyFinished()
}
