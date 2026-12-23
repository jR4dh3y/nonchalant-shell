pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.theme

DeckCard {
    Layout.fillWidth: false
    Layout.preferredWidth: Styling.fontSize(0) * 5.4
    Layout.fillHeight: true
    padding: Styling.fontSize(0) * 0.5
    default property alias channel: slot.data

    Item {
        id: slot
        Layout.fillWidth: true
        Layout.fillHeight: true
    }
}
