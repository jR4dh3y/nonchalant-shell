pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.modules.theme
import qs.modules.services
import qs.modules.components
import qs.config

Item {
    id: root
    readonly property ShellPalette shellPalette: DisplayPalettes.forItem(root)

    property int maxContentWidth: 480
    readonly property int contentWidth: Math.min(width, maxContentWidth)
    readonly property real sideMargin: (width - contentWidth) / 2

    function resetScroll(): void {
        mainFlickable.contentY = 0
    }

    // Available color names for color picker
    readonly property var colorNames: root.shellPalette.availableColorNames

    // Color picker state
    property bool colorPickerActive: false
    property var colorPickerColorNames: []
    property string colorPickerCurrentColor: ""
    property string colorPickerDialogTitle: ""
    property var colorPickerCallback: null

    function openColorPicker(colorNames, currentColor, dialogTitle, callback) {
        colorPickerColorNames = colorNames;
        colorPickerCurrentColor = currentColor;
        colorPickerDialogTitle = dialogTitle;
        colorPickerCallback = callback;
        colorPickerActive = true;
    }

    function closeColorPicker() {
        colorPickerActive = false;
        colorPickerCallback = null;
    }

    function handleColorSelected(color) {
        if (colorPickerCallback) {
            colorPickerCallback(color);
        }
        colorPickerCurrentColor = color;
    }

    property string currentSection: "bar"

    component ActionButton: StyledRect {
        id: actionBtn
        required property string text
        property string icon: ""
        signal clicked

        property bool isHovered: false

        variant: isHovered ? "focus" : "pane"
        Layout.fillWidth: true
        Layout.preferredHeight: 56
        radius: Styling.radius(0)

        RowLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 16

            Text {
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferFullHinting
                text: actionBtn.icon
                font.family: Icons.font
                font.pixelSize: 20
                color: root.shellPalette.overSurfaceVariant
                visible: actionBtn.icon !== ""
            }

            Text {
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferFullHinting
                text: actionBtn.text
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(0)
                font.bold: true
                color: root.shellPalette.overBackground
                Layout.fillWidth: true
            }

            Text {
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferFullHinting
                text: Icons.arrowSquareOut
                font.family: Icons.font
                font.pixelSize: 18
                color: root.shellPalette.overSurfaceVariant
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: actionBtn.isHovered = true
            onExited: actionBtn.isHovered = false
            onClicked: actionBtn.clicked()
        }
    }

    // Inline component for toggle rows
    component ToggleRow: RowLayout {
        id: toggleRowRoot
        property string label: ""
        property bool checked: false
        signal toggled(bool value)

        // Track if we're updating from external binding
        property bool _updating: false

        onCheckedChanged: {
            if (!_updating && toggleSwitch.checked !== checked) {
                _updating = true;
                toggleSwitch.checked = checked;
                _updating = false;
            }
        }

        Layout.fillWidth: true
        spacing: 8

        Text {
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferFullHinting
            text: toggleRowRoot.label
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(0)
            color: root.shellPalette.overBackground
            Layout.fillWidth: true
        }

        Switch {
            id: toggleSwitch
            checked: toggleRowRoot.checked

            onCheckedChanged: {
                if (!toggleRowRoot._updating && checked !== toggleRowRoot.checked) {
                    toggleRowRoot.toggled(checked);
                }
            }

            indicator: Rectangle {
                implicitWidth: 40
                implicitHeight: 20
                x: toggleSwitch.leftPadding
                y: parent.height / 2 - height / 2
                radius: Styling.pillRadius(height)
                color: toggleSwitch.checked ? Styling.srItem("overprimary", root.shellPalette) : root.shellPalette.surfaceBright
                border.color: toggleSwitch.checked ? Styling.srItem("overprimary", root.shellPalette) : root.shellPalette.outline

                Behavior on color {
                    enabled: Config.animDuration > 0
                    ColorAnimation {
                        duration: Config.animDuration / 2
                    }
                }

                Rectangle {
                    x: toggleSwitch.checked ? parent.width - width - 2 : 2
                    y: 2
                    width: parent.height - 4
                    height: width
                    radius: Styling.pillRadius(width)
                    color: toggleSwitch.checked ? Styling.srItem("primary", root.shellPalette) : root.shellPalette.overSurfaceVariant

                    Behavior on x {
                        enabled: Config.animDuration > 0
                        NumberAnimation {
                            duration: Config.animDuration / 2
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
            background: null
        }
    }

    // Inline component for number input rows
    component NumberInputRow: RowLayout {
        id: numberInputRowRoot
        property string label: ""
        property int value: 0
        property int minValue: 0
        property int maxValue: 100
        property string suffix: ""
        signal valueEdited(int newValue)

        Layout.fillWidth: true
        spacing: 8

        Text {
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferFullHinting
            text: numberInputRowRoot.label
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(0)
            color: root.shellPalette.overBackground
            Layout.fillWidth: true
        }

        StyledRect {
            variant: "common"
            Layout.preferredWidth: 60
            Layout.preferredHeight: 32
            radius: Styling.radius(-2)

            TextInput {
                renderType: Text.NativeRendering
                font.hintingPreference: Font.PreferFullHinting
                id: numberTextInput
                anchors.fill: parent
                anchors.margins: 8
                font.family: Config.theme.font
                font.pixelSize: Styling.fontSize(0)
                color: root.shellPalette.overBackground
                selectByMouse: true
                clip: true
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                validator: IntValidator {
                    bottom: numberInputRowRoot.minValue
                    top: numberInputRowRoot.maxValue
                }

                // Sync text when external value changes
                readonly property int configValue: numberInputRowRoot.value
                onConfigValueChanged: {
                    if (!activeFocus && text !== configValue.toString()) {
                        text = configValue.toString();
                    }
                }
                Component.onCompleted: text = configValue.toString()

                onEditingFinished: {
                    let newVal = parseInt(text);
                    if (!isNaN(newVal)) {
                        newVal = Math.max(numberInputRowRoot.minValue, Math.min(numberInputRowRoot.maxValue, newVal));
                        numberInputRowRoot.valueEdited(newVal);
                    }
                }
            }
        }

        Text {
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferFullHinting
            text: numberInputRowRoot.suffix
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(0)
            color: root.shellPalette.overSurfaceVariant
            visible: suffix !== ""
        }
    }

    component AgentSettingsButton: Button {
        id: settingsButton
        property bool primary: false
        padding: Styling.fontSize(0) * 0.75
        hoverEnabled: true
        scale: pressed ? 0.96 : 1
        PressBehavior on scale { pressed: settingsButton.pressed }
        background: StyledRect {
            variant: settingsButton.primary && settingsButton.enabled ? "primary" : "common"
            radius: Styling.radius(-2)
            enableBorder: settingsButton.visualFocus
            HoverTint { hovered: settingsButton.hovered; pressed: settingsButton.pressed }
        }
        contentItem: StyledText {
            text: settingsButton.text
            color: settingsButton.primary && settingsButton.enabled
                ? root.shellPalette.overPrimary : root.shellPalette.overBackground
            opacity: settingsButton.enabled ? 1 : 0.5
            font.weight: settingsButton.primary ? Font.DemiBold : Font.Normal
        }
    }

    component UsageField: ColumnLayout {
        id: usageField
        required property string label
        property string value: ""
        property string placeholder: ""
        property bool secret: false
        property bool readOnly: false
        property alias input: field.text
        signal submitted()

        Layout.fillWidth: true
        spacing: Styling.fontSize(0) * 0.3

        StyledText {
            text: usageField.label
            font.pixelSize: Styling.fontSize(-1)
            font.weight: Font.DemiBold
            color: root.shellPalette.overSurfaceVariant
            Layout.fillWidth: true
        }

        TextField {
            id: field
            objectName: usageField.objectName + "Input"
            Layout.fillWidth: true
            implicitHeight: Styling.fontSize(0) * 2.6
            padding: Styling.fontSize(0) * 0.7
            echoMode: usageField.secret ? TextInput.Password : TextInput.Normal
            readOnly: usageField.readOnly
            selectByMouse: true
            Accessible.name: usageField.label
            placeholderText: usageField.placeholder
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(0)
            color: root.shellPalette.overBackground
            placeholderTextColor: root.shellPalette.overSurfaceVariant
            renderType: Text.NativeRendering
            background: StyledRect {
                variant: "common"
                radius: Styling.radius(-2)
                enableBorder: field.activeFocus
            }
            // A successful save can canonicalize the URL while the editor has focus.
            Component.onCompleted: text = usageField.value
            onAccepted: usageField.submitted()
        }
        onValueChanged: if (value !== field.text) field.text = value
    }

    // Inline component for segmented selector rows
    component SelectorRow: ColumnLayout {
        id: selectorRowRoot
        property string label: ""
        property var options: []  // Array of { label: "...", value: "...", icon: "..." (optional) }
        property string value: ""
        signal valueSelected(string newValue)

        function getIndexFromValue(val: string): int {
            for (let i = 0; i < options.length; i++) {
                if (options[i].value === val)
                    return i;
            }
            return 0;
        }

        Layout.fillWidth: true
        spacing: 4

        Text {
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferFullHinting
            text: selectorRowRoot.label
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            font.weight: Font.Medium
            color: root.shellPalette.overSurfaceVariant
            visible: selectorRowRoot.label !== ""
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: selectorRowRoot.options

                delegate: StyledRect {
                    id: optionButton
                    required property var modelData
                    required property int index

                    readonly property bool isSelected: selectorRowRoot.getIndexFromValue(selectorRowRoot.value) === index
                    property bool isHovered: false

                    variant: isSelected ? "primary" : (isHovered ? "focus" : "common")
                    enableShadow: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: isSelected ? Styling.radius(0) / 2 : Styling.radius(0)

                    Text {
                        renderType: Text.NativeRendering
                        font.hintingPreference: Font.PreferFullHinting
                        id: optionIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: optionButton.modelData.icon ?? ""
                        font.family: Icons.font
                        font.pixelSize: 14
                        color: optionButton.item
                        visible: (optionButton.modelData.icon ?? "") !== ""
                    }

                    Text {
                        renderType: Text.NativeRendering
                        font.hintingPreference: Font.PreferFullHinting
                        anchors.centerIn: parent
                        text: optionButton.modelData.label
                        font.family: Config.theme.font
                        font.pixelSize: Styling.fontSize(0)
                        font.bold: true
                        color: optionButton.item
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onEntered: optionButton.isHovered = true
                        onExited: optionButton.isHovered = false

                        onClicked: selectorRowRoot.valueSelected(optionButton.modelData.value)
                    }
                }
            }
        }
    }

    // Inline component for screen list selection
    component ScreenListRow: ColumnLayout {
        id: screenListRowRoot
        property string label: "Screens"
        property var selectedScreens: []  // Array of screen names
        signal screensChanged(var newList)

        Layout.fillWidth: true
        spacing: 4

        Text {
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferFullHinting
            text: screenListRowRoot.label
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-1)
            font.weight: Font.Medium
            color: root.shellPalette.overSurfaceVariant
        }

        Text {
            renderType: Text.NativeRendering
            font.hintingPreference: Font.PreferFullHinting
            text: "Empty = all screens"
            font.family: Config.theme.font
            font.pixelSize: Styling.fontSize(-2)
            color: root.shellPalette.outline
            Layout.bottomMargin: 4
        }

        Flow {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: Quickshell.screens

                delegate: StyledRect {
                    id: screenButton
                    required property var modelData
                    required property int index

                    readonly property string screenName: modelData.name
                    readonly property bool isSelected: {
                        const list = screenListRowRoot.selectedScreens;
                        return list && list.length > 0 && list.includes(screenName);
                    }
                    property bool isHovered: false

                    variant: isSelected ? "primary" : (isHovered ? "focus" : "common")
                    width: screenLabel.implicitWidth + 24
                    height: 32
                    radius: Styling.radius(-2)

                    Text {
                        renderType: Text.NativeRendering
                        font.hintingPreference: Font.PreferFullHinting
                        id: screenLabel
                        anchors.centerIn: parent
                        text: screenButton.screenName
                        font.family: Config.theme.font
                        font.pixelSize: Styling.fontSize(-1)
                        font.bold: screenButton.isSelected
                        color: screenButton.item
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor

                        onEntered: screenButton.isHovered = true
                        onExited: screenButton.isHovered = false

                        onClicked: {
                            let currentList = screenListRowRoot.selectedScreens ? [...screenListRowRoot.selectedScreens] : [];
                            const idx = currentList.indexOf(screenButton.screenName);
                            if (idx >= 0) {
                                currentList.splice(idx, 1);
                            } else {
                                currentList.push(screenButton.screenName);
                            }
                            screenListRowRoot.screensChanged(currentList);
                        }
                    }
                }
            }
        }
    }

    // Main content
    Flickable {
        id: mainFlickable
        objectName: "shellSettingsScroll"
        anchors.fill: parent
        contentHeight: mainColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: !root.colorPickerActive

        // Horizontal slide + fade animation
        opacity: root.colorPickerActive ? 0 : 1
        transform: Translate {
            x: root.colorPickerActive ? -30 : 0

            Behavior on x {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                    easing.type: Easing.OutQuart
                }
            }
        }

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration / 2
                easing.type: Easing.OutQuart
            }
        }

        ColumnLayout {
            id: mainColumn
            width: mainFlickable.width
            spacing: 8

            // Content wrapper - centered
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: contentColumn.implicitHeight

                ColumnLayout {
                    id: contentColumn
                    width: root.contentWidth
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 16

                    // ═══════════════════════════════════════════════════════════════
                    // BAR SECTION
                    // ═══════════════════════════════════════════════════════════════
                    ColumnLayout {
                        visible: root.currentSection === "bar"
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            text: "Bar"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: root.shellPalette.overSurfaceVariant
                            Layout.bottomMargin: -4
                        }

                        SelectorRow {
                            label: "Style"
                            options: [
                                {
                                    label: "Default",
                                    value: "default",
                                    icon: Icons.layout
                                },
                                {
                                    label: "Island",
                                    value: "island",
                                    icon: Icons.circle
                                },
                                {
                                    label: "Pills",
                                    value: "pills",
                                    icon: Icons.dotsThree
                                },
                                {
                                    label: "Left",
                                    value: "left",
                                    icon: Icons.arrowLeft
                                },
                                {
                                    label: "Deck",
                                    value: "deck",
                                    icon: Icons.waveform
                                }
                            ]
                            value: Config.bar?.style ?? "default"
                            onValueSelected: newValue => {
                                if (newValue !== Config.bar?.style) {
                                    Config.bar.style = newValue;
                                }
                            }
                        }

                        SelectorRow {
                            visible: ["default", "deck"].indexOf(Config.bar?.style ?? "default") !== -1
                            label: "Position"
                            options: [
                                {
                                    label: "Top",
                                    value: "top",
                                    icon: Icons.arrowUp
                                },
                                {
                                    label: "Bottom",
                                    value: "bottom",
                                    icon: Icons.arrowDown
                                }
                            ]
                            value: Config.bar.position ?? "top"
                            onValueSelected: newValue => {
                                if (newValue !== Config.bar.position) {
                                    Config.bar.position = newValue;
                                }
                            }
                        }

                        ToggleRow {
                            visible: Config.bar?.style === "deck"
                            label: "Icons only in Deck sidebar"
                            checked: Config.bar?.deckIconsOnly ?? false
                            onToggled: value => Config.bar.deckIconsOnly = value
                        }

                        ToggleRow {
                            label: "Use 12h Format"
                            checked: Config.bar.use12hFormat ?? false
                            onToggled: value => {
                                if (value !== Config.bar.use12hFormat) {
                                    Config.bar.use12hFormat = value;
                                }
                            }
                        }

                        ToggleRow {
                            label: "Enable Firefox Player"
                            checked: Config.bar.enableFirefoxPlayer ?? false
                            onToggled: value => {
                                if (value !== Config.bar.enableFirefoxPlayer) {
                                    Config.bar.enableFirefoxPlayer = value;
                                }
                            }
                        }
                        ToggleRow {
                            label: "Show lyrics in the bar"
                            checked: Config.bar.lyricsEnabled ?? true
                            onToggled: value => {
                                if (value !== Config.bar.lyricsEnabled) {
                                    Config.bar.lyricsEnabled = value;
                                }
                            }
                        }

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            text: "When enabled, Nonchalant sends track metadata such as artist and title to LRCLIB to find matching lyrics."
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-2)
                            color: root.shellPalette.overSurfaceVariant
                            wrapMode: Text.Wrap
                        }

                        ToggleRow {
                            visible: (Config.bar?.style === "island" || Config.bar?.style === "pills")
                            label: (Config.bar?.style === "pills") ? "Pin Floating Bar" : "Pin Dynamic Island"
                            checked: Config.bar.pinned ?? false
                            onToggled: value => {
                                if (value !== Config.bar.pinned) {
                                    Config.bar.pinned = value;
                                }
                            }
                        }

                        ScreenListRow {
                            label: "Screens"
                            selectedScreens: Config.bar.screenList ?? []
                            onScreensChanged: newList => {
                                Config.bar.screenList = newList;
                            }
                        }
                    }

                    ColumnLayout {
                        id: agentUsageSettings
                        objectName: "agentUsageSettings"
                        visible: root.currentSection === "agent-usage"
                        Layout.fillWidth: true
                        spacing: Styling.fontSize(0) * 0.65
                        onVisibleChanged: if (!visible) managementKey.input = ""

                        ToggleRow {
                            label: "Show Agent Usage in the bar"
                            checked: AgentUsage.enabled
                            onToggled: value => {
                                const settings = Config.bar?.agentUsage;
                                if (settings)
                                    settings.enabled = value;
                            }
                        }

                        Separator { Layout.topMargin: Styling.fontSize(0) / 4 }

                        StyledText {
                            text: "Providers"
                            font.weight: Font.DemiBold
                            color: root.shellPalette.overSurfaceVariant
                        }

                        Repeater {
                            model: AgentUsage.sources
                            delegate: ToggleRow {
                                required property AgentUsage.UsageSource modelData
                                label: modelData.label
                                checked: AgentUsage.selected.includes(modelData.key)
                                onToggled: value => AgentUsage.chooseSource(modelData.key, value)
                            }
                        }

                        StyledText {
                            visible: AgentUsage.selected.includes("claude")
                            Layout.fillWidth: true
                            text: "Claude Code supplies limits through its status line. Set the status-line command in Claude Code settings. If you already use a status line, pipe a copy of its input to this command."
                            font.pixelSize: Styling.fontSize(-1)
                            color: root.shellPalette.overSurfaceVariant
                            wrapMode: Text.Wrap
                        }

                        UsageField {
                            visible: AgentUsage.selected.includes("claude")
                            label: "Status-line command"
                            value: AgentUsage.claudeCommand
                            readOnly: true
                        }

                        StyledRect {
                            visible: AgentUsage.selected.includes("proxy")
                            Layout.fillWidth: true
                            implicitHeight: proxyForm.implicitHeight + proxyForm.inset * 2
                            variant: "pane"
                            radius: Styling.radius(0)

                            ColumnLayout {
                                id: proxyForm
                                readonly property real inset: Styling.fontSize(0)
                                x: inset
                                y: inset
                                width: parent.width - inset * 2
                                spacing: inset * 0.75

                                StyledText {
                                    text: "CLIProxyAPI connection"
                                    font.weight: Font.DemiBold
                                    color: root.shellPalette.overBackground
                                }

                                UsageField {
                                    id: proxyUrl
                                    objectName: "agentUsageProxyUrl"
                                    label: "Base URL"
                                    value: AgentUsage.proxyUrl
                                    placeholder: "https://proxy.example"
                                    enabled: !AgentUsage.proxyBusy
                                }

                                UsageField {
                                    id: managementKey
                                    objectName: "agentUsageManagementKey"
                                    label: "Management key"
                                    placeholder: AgentUsage.proxyUrl ? "Enter a replacement key" : "Paste your management key"
                                    secret: true
                                    enabled: !AgentUsage.proxyBusy
                                    onVisibleChanged: if (!visible) input = ""
                                    onSubmitted: if (saveProxy.enabled) proxyForm.saveKey()
                                }

                                function saveKey(): void {
                                    AgentUsage.changeProxy("store", proxyUrl.input, managementKey.input);
                                }

                                Connections {
                                    target: AgentUsage
                                    function onProxyKeySaved() {
                                        managementKey.input = "";
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true

                                    AgentSettingsButton {
                                        id: saveProxy
                                        objectName: "agentUsageSaveProxy"
                                        text: "Save key"
                                        primary: true
                                        enabled: !AgentUsage.proxyBusy && proxyUrl.input.trim() !== "" && managementKey.input.trim() !== ""
                                        onClicked: proxyForm.saveKey()
                                    }

                                    AgentSettingsButton {
                                        objectName: "agentUsageClearProxy"
                                        text: "Remove key"
                                        visible: AgentUsage.proxyUrl !== ""
                                        enabled: !AgentUsage.proxyBusy
                                        onClicked: AgentUsage.changeProxy("clear", AgentUsage.proxyUrl, "")
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    text: AgentUsage.proxyBusy ? "Updating the desktop keyring…"
                                        : AgentUsage.proxyMessage || (AgentUsage.proxyUrl ? "Key saved in the desktop keyring."
                                                                                         : "The key is stored in your desktop keyring.")
                                    color: AgentUsage.proxyError ? root.shellPalette.danger : root.shellPalette.overSurfaceVariant
                                    font.pixelSize: Styling.fontSize(-1)
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                    }


                    Separator {
                        Layout.fillWidth: true
                        visible: false
                    }

                    // ═══════════════════════════════════════════════════════════════
                    // WORKSPACES SECTION
                    // LOCKSCREEN SECTION
                    // ═══════════════════════════════════════════════════════════════
                    ColumnLayout {
                        visible: root.currentSection === "lockscreen"
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            text: "Lockscreen"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: root.shellPalette.overSurfaceVariant
                            Layout.bottomMargin: -4
                        }

                        SelectorRow {
                            label: ""
                            options: [
                                {
                                    label: "Top",
                                    value: "top",
                                    icon: Icons.arrowUp
                                },
                                {
                                    label: "Bottom",
                                    value: "bottom",
                                    icon: Icons.arrowDown
                                }
                            ]
                            value: Config.lockscreen.position ?? "bottom"
                            onValueSelected: newValue => {
                                if (newValue !== Config.lockscreen.position) {
                                    Config.lockscreen.position = newValue;
                                }
                            }
                        }
                        ToggleRow {
                            label: "Show lyrics on the lockscreen"
                            checked: Config.lockscreen.lyricsEnabled ?? true
                            onToggled: value => {
                                if (value !== Config.lockscreen.lyricsEnabled) {
                                    Config.lockscreen.lyricsEnabled = value;
                                }
                            }
                        }

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            text: "When enabled, Nonchalant sends track metadata such as artist and title to LRCLIB to find matching lyrics."
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-2)
                            color: root.shellPalette.overSurfaceVariant
                            wrapMode: Text.Wrap
                        }
                    }

                    // SYSTEM SECTION
                    // ═══════════════════════════════════════════════════════════════
                    ColumnLayout {
                        visible: root.currentSection === "system"
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            text: "System"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: root.shellPalette.overSurfaceVariant
                            Layout.bottomMargin: -4
                        }

                        ActionButton {
                            text: "About Nonchalant " + Config.version
                            icon: Icons.info
                            onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/jR4dh3y/nonchalant-shell"])
                        }

                        ActionButton {
                            text: "Sponsor ❤️"
                            icon: Icons.heart
                            onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/sponsors/jR4dh3y"])
                        }

                    }

                    // ═══════════════════════════════════════════════════════════════
                    // SIDEBAR SECTION
                    // ═══════════════════════════════════════════════════════════════
                    ColumnLayout {
                        visible: root.currentSection === "sidebar"
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            renderType: Text.NativeRendering
                            font.hintingPreference: Font.PreferFullHinting
                            text: "Sidebar"
                            font.family: Config.theme.font
                            font.pixelSize: Styling.fontSize(-1)
                            font.weight: Font.Medium
                            color: root.shellPalette.overSurfaceVariant
                            Layout.bottomMargin: -4
                        }

                        ToggleRow {
                            label: "Enable Sidebar"
                            checked: Config.ai.sidebarEnabled ?? true
                            onToggled: value => {
                                if (value !== Config.ai.sidebarEnabled) {
                                    Config.ai.sidebarEnabled = value;
                                }
                            }
                        }

                        SelectorRow {
                            label: "Position"
                            enabled: Config.ai.sidebarEnabled ?? true
                            opacity: enabled ? 1 : 0.5
                            options: [
                                {
                                    label: "Left",
                                    value: "left",
                                    icon: Icons.arrowLeft
                                },
                                {
                                    label: "Right",
                                    value: "right",
                                    icon: Icons.arrowRight
                                }
                            ]
                            value: Config.ai.sidebarPosition ?? "right"
                            onValueSelected: newValue => {
                                if (newValue !== Config.ai.sidebarPosition) {
                                    Config.ai.sidebarPosition = newValue;
                                }
                            }
                        }

                        NumberInputRow {
                            label: "Width"
                            enabled: Config.ai.sidebarEnabled ?? true
                            opacity: enabled ? 1 : 0.5
                            value: Config.ai.sidebarWidth ?? 400
                            minValue: 300
                            maxValue: 800
                            suffix: "px"
                            onValueEdited: newValue => {
                                if (newValue !== Config.ai.sidebarWidth) {
                                    Config.ai.sidebarWidth = newValue;
                                }
                            }
                        }

                        ToggleRow {
                            label: "Pinned on Startup"
                            enabled: Config.ai.sidebarEnabled ?? true
                            opacity: enabled ? 1 : 0.5
                            checked: Config.ai.sidebarPinnedOnStartup ?? false
                            onToggled: value => {
                                if (value !== Config.ai.sidebarPinnedOnStartup) {
                                    Config.ai.sidebarPinnedOnStartup = value;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Color picker view (shown when colorPickerActive)
    Item {
        id: colorPickerContainer
        anchors.fill: parent
        clip: true

        // Horizontal slide + fade animation (enters from right)
        opacity: root.colorPickerActive ? 1 : 0
        transform: Translate {
            x: root.colorPickerActive ? 0 : 30

            Behavior on x {
                enabled: Config.animDuration > 0
                NumberAnimation {
                    duration: Config.animDuration / 2
                    easing.type: Easing.OutQuart
                }
            }
        }

        Behavior on opacity {
            enabled: Config.animDuration > 0
            NumberAnimation {
                duration: Config.animDuration / 2
                easing.type: Easing.OutQuart
            }
        }

        // Prevent interaction when hidden
        enabled: root.colorPickerActive

        // Block interaction with elements behind when active
        MouseArea {
            anchors.fill: parent
            enabled: root.colorPickerActive
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onPressed: event => event.accepted = true
            onReleased: event => event.accepted = true
            onWheel: event => event.accepted = true
        }

        ColorPickerView {
            id: colorPickerContent
            anchors.fill: parent
            anchors.leftMargin: root.sideMargin
            anchors.rightMargin: root.sideMargin
            colorNames: root.colorPickerColorNames
            currentColor: root.colorPickerCurrentColor
            dialogTitle: root.colorPickerDialogTitle

            onColorSelected: color => root.handleColorSelected(color)
            onClosed: root.closeColorPicker()
        }
    }
}
