pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.components
import qs.modules.services
import qs.modules.theme

Button {
    id: root

    property bool filled: false
    property bool standalone: false
    property Item edgeItem: root
    property real controlSize: Styling.fontSize(0) * 2.5
    readonly property bool popupOpen: popupLoader.popupOpen
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)

    objectName: "agentUsageButton"
    visible: AgentUsage.enabled
    implicitWidth: Math.max(controlSize, implicitContentWidth + horizontalPadding * 2)
    implicitHeight: controlSize
    horizontalPadding: Styling.fontSize(0) * 0.45
    verticalPadding: 0
    hoverEnabled: true
    Accessible.name: AgentUsage.description
    scale: pressed ? 0.94 : 1
    PressBehavior on scale { pressed: root.pressed }

    background: StyledRect {
        variant: "pane"
        radius: Styling.pillRadius(height)
        backgroundOpacity: root.filled || root.popupOpen || root.visualFocus ? 1 : 0
        enableBorder: root.visualFocus
        HoverTint { hovered: root.hovered; pressed: root.pressed }
    }

    contentItem: RowLayout {
        spacing: root.horizontalPadding / 2
        StyledText {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
            text: Icons.gauge
            font.family: Icons.font
            font.pixelSize: Styling.fontSize(2)
            color: root.shellPalette.overBackground
        }
        StyledText {
            Layout.alignment: Qt.AlignVCenter
            visible: text !== ""
            text: AgentUsage.badgeText
            font.pixelSize: Styling.fontSize(-1)
            font.weight: Font.DemiBold
            color: root.shellPalette.overBackground
        }
    }

    StyledToolTip { show: root.hovered; tooltipText: AgentUsage.description }

    onClicked: if (root.standalone) popupLoader.toggle()

    AgentUsagePopupLoader {
        id: popupLoader
        anchorItem: root
        edgeItem: root.edgeItem
    }
}
