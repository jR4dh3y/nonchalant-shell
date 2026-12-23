import QtQuick
import qs.modules.components

// Center the painted glyphs, including descenders, inside the layout line.
StyledText {
    id: root
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    TextMetrics {
        id: ink
        font: root.font
        text: root.text
        elide: root.elide
        elideWidth: root.width
        renderType: root.renderType
    }
    transform: Translate {
        y: Math.round(root.height / 2 - root.baselineOffset - ink.tightBoundingRect.y - ink.tightBoundingRect.height / 2)
    }
}
