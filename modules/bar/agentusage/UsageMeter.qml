pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.components
import qs.modules.services
import qs.modules.theme

Item {
    id: root

    required property string name
    required property int accent
    required property real used
    required property real reset
    required property real observed
    required property string providerKey
    required property string providerLabel
    required property string windowLabel
    property bool pinned: false
    property bool pinnable: false
    property bool showIdentity: true
    signal pinToggleRequested()

    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)
    readonly property real em: Styling.fontSize(0)
    readonly property real corner: Styling.scaledRadius(5)
    readonly property real seconds: reset > 0 ? reset - AgentUsage.now / 1000 : 0
    readonly property bool ended: reset > 0 && seconds <= 0
    readonly property real remaining: Math.max(0, Math.min(1, 1 - used / 100))
    readonly property string percent: ended ? "Ended" : Math.round(remaining * 100) + "%"
    readonly property string countdown: {
        if (seconds <= 0)
            return "";
        const minutes = Math.ceil(seconds / 60);
        if (minutes >= 1440)
            return Math.floor(minutes / 1440) + "d " + Math.floor((minutes % 1440) / 60) + "h";
        if (minutes >= 60)
            return Math.floor(minutes / 60) + "h " + minutes % 60 + "m";
        return minutes + "m";
    }
    readonly property string logo: ({
        codex: "openai", claude: "anthropic", grok: "xai", agy: "gemini"
    })[providerKey] ?? ""
    readonly property string identityTitle: {
        if (providerLabel && name && name !== providerLabel)
            return providerLabel + " · " + name;
        return name || providerLabel;
    }
    readonly property color avatarColor: [
        root.shellPalette.blue,
        root.shellPalette.magenta,
        root.shellPalette.red,
        root.shellPalette.cyan,
        root.shellPalette.green
    ][Math.abs(root.accent) % 5]
    objectName: "agentUsageMeter"
    implicitHeight: Math.round(em * 2.35)
    activeFocusOnTab: pinnable
    scale: rightTap.pressed ? 0.97 : 1
    PressBehavior on scale { pressed: rightTap.pressed }
    onActiveFocusChanged: chart.requestPaint()

    Accessible.role: pinnable ? Accessible.Button : Accessible.Indicator
    Accessible.name: (identityTitle ? identityTitle + ", " : "")
        + (windowLabel ? windowLabel + ", " : "")
        + (ended ? "window ended" : percent + " remaining")
        + (countdown ? ", resets in " + countdown : "")
        + (pinned ? ", pinned to bar" : "")
    Accessible.description: pinnable
        ? (pinned ? "Right-click or press Space to unpin from the bar."
            : "Right-click or press Space to pin to the bar.")
        : ""
    Accessible.onPressAction: if (root.pinnable) root.pinToggleRequested()

    Keys.onSpacePressed: event => {
        if (!root.pinnable)
            return;
        root.pinToggleRequested();
        event.accepted = true;
    }
    Keys.onReturnPressed: event => {
        if (!root.pinnable)
            return;
        root.pinToggleRequested();
        event.accepted = true;
    }
    Keys.onEnterPressed: event => {
        if (!root.pinnable)
            return;
        root.pinToggleRequested();
        event.accepted = true;
    }

    Canvas {
        id: chart
        anchors.fill: parent

        readonly property color trackColor: root.shellPalette.surfaceContainerHigh
        readonly property color ink: root.shellPalette.overSurface
        readonly property color focusColor: root.shellPalette.primary
        readonly property real fill: root.ended ? 0 : root.remaining
        readonly property bool highlighted: hover.hovered || root.activeFocus
        onTrackColorChanged: requestPaint()
        onInkChanged: requestPaint()
        onFocusColorChanged: requestPaint()
        onFillChanged: requestPaint()
        onHighlightedChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0)
                return;
            const r = Math.min(root.corner, w / 2, h / 2);
            ctx.reset();
            ctx.clearRect(0, 0, w, h);
            ctx.save();
            ctx.beginPath();
            ctx.moveTo(r, 0);
            ctx.lineTo(w - r, 0);
            ctx.quadraticCurveTo(w, 0, w, r);
            ctx.lineTo(w, h - r);
            ctx.quadraticCurveTo(w, h, w - r, h);
            ctx.lineTo(r, h);
            ctx.quadraticCurveTo(0, h, 0, h - r);
            ctx.lineTo(0, r);
            ctx.quadraticCurveTo(0, 0, r, 0);
            ctx.closePath();
            ctx.clip();

            ctx.fillStyle = trackColor;
            ctx.fillRect(0, 0, w, h);

            const fillWidth = Math.max(0, Math.min(w, w * fill));
            ctx.save();
            ctx.beginPath();
            ctx.rect(fillWidth, 0, w - fillWidth, h);
            ctx.clip();
            ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.2);
            ctx.lineWidth = 1;
            ctx.beginPath();
            const pitch = Math.max(4, root.em * 0.52);
            for (let x = fillWidth - h; x < w; x += pitch) {
                ctx.moveTo(x, h);
                ctx.lineTo(x + h, 0);
            }
            ctx.stroke();
            ctx.restore();

            if (fillWidth > 0) {
                const fr = Math.min(r, fillWidth / 2, h / 2);
                ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.31);
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(Math.max(0, fillWidth - fr), 0);
                ctx.quadraticCurveTo(fillWidth, 0, fillWidth, fr);
                ctx.lineTo(fillWidth, h - fr);
                ctx.quadraticCurveTo(fillWidth, h, Math.max(0, fillWidth - fr), h);
                ctx.lineTo(0, h);
                ctx.closePath();
                ctx.fill();
            }

            if (highlighted) {
                ctx.fillStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.06);
                ctx.fillRect(0, 0, w, h);
            }

            ctx.restore();

            if (root.activeFocus) {
                ctx.save();
                ctx.strokeStyle = focusColor;
                ctx.lineWidth = 1.5;
                const inset = 0.75;
                const sr = Math.max(0, r - inset);
                ctx.beginPath();
                ctx.moveTo(inset + sr, inset);
                ctx.lineTo(w - inset - sr, inset);
                ctx.quadraticCurveTo(w - inset, inset, w - inset, inset + sr);
                ctx.lineTo(w - inset, h - inset - sr);
                ctx.quadraticCurveTo(w - inset, h - inset, w - inset - sr, h - inset);
                ctx.lineTo(inset + sr, h - inset);
                ctx.quadraticCurveTo(inset, h - inset, inset, h - inset - sr);
                ctx.lineTo(inset, inset + sr);
                ctx.quadraticCurveTo(inset, inset, inset + sr, inset);
                ctx.closePath();
                ctx.stroke();
                ctx.restore();
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.em * 0.45
        anchors.rightMargin: anchors.leftMargin
        spacing: root.em * 0.35

        RowLayout {
            id: leftGroup
            spacing: root.em * 0.35

            StyledRect {
                visible: root.showIdentity
                Layout.preferredWidth: root.em * 1.45
                Layout.preferredHeight: Layout.preferredWidth
                radius: width / 2
                variant: "primary"
                color: root.avatarColor
                enableBorder: false

                Image {
                    anchors.centerIn: parent
                    width: root.em
                    height: width
                    sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    source: root.logo === "" ? "" : Qt.resolvedUrl("../../../assets/aiproviders/" + root.logo + ".svg")
                    fillMode: Image.PreserveAspectFit
                }

                StyledText {
                    visible: root.logo === ""
                    anchors.centerIn: parent
                    text: Icons.terminal
                    font.family: Icons.font
                    font.pixelSize: Styling.fontSize(-1)
                    color: root.shellPalette.surfaceContainerLowest
                }
            }

            StyledText {
                text: root.percent
                textFormat: Text.PlainText
                font.weight: Font.DemiBold
                font.pixelSize: Styling.fontSize(0)
                color: root.shellPalette.overSurface
            }

            StyledText {
                visible: root.pinned && root.showIdentity
                text: Icons.pin
                textFormat: Text.PlainText
                font.family: Icons.font
                font.pixelSize: Styling.fontSize(-3)
                color: root.shellPalette.primary
            }
        }

        Item { Layout.fillWidth: true; Layout.minimumWidth: 0 }

        StyledRect {
            visible: root.countdown !== ""
            Layout.preferredWidth: Math.min(
                timer.implicitWidth + root.em * 0.65,
                Math.max(0, root.width - leftGroup.implicitWidth - root.em * 1.25)
            )
            Layout.preferredHeight: root.em * 1.45
            radius: Math.min(root.corner, height / 2)
            variant: "pane"
            color: root.shellPalette.surfaceContainerLowest
            enableBorder: false

            StyledText {
                id: timer
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: root.em * 0.32
                anchors.rightMargin: anchors.leftMargin
                horizontalAlignment: Text.AlignHCenter
                text: root.countdown
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Styling.fontSize(-2)
                color: root.shellPalette.overSurface
            }
        }
    }

    HoverHandler { id: hover }
    TapHandler {
        id: rightTap
        acceptedButtons: Qt.RightButton
        enabled: root.pinnable
        onTapped: root.pinToggleRequested()
    }

    StyledToolTip {
        show: hover.hovered
        tooltipText: root.identityTitle
        description: {
            const parts = [];
            if (root.windowLabel)
                parts.push(root.windowLabel + " · " + (root.ended ? "Ended" : root.percent + " left"));
            if (root.reset > 0)
                parts.push((root.ended ? "Reset " : "Resets ")
                    + Qt.formatDateTime(new Date(root.reset * 1000), "MMM d, hh:mm"));
            if (root.observed > 0)
                parts.push("Seen " + Qt.formatDateTime(new Date(root.observed * 1000), "MMM d, hh:mm"));
            if (root.pinnable)
                parts.push(root.pinned ? "Pinned · Right-click to unpin" : "Right-click to pin to bar");
            return parts.join("\n");
        }
    }
}
