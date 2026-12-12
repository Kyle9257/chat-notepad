pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.settings

ApplicationWindow {
    id: root

    width: 576
    height: 816
    minimumWidth: 432
    minimumHeight: 552
    visible: true
    flags: Qt.Window | Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint
    color: backgroundColor
    title: windowTitle

    property string windowTitle: "对话记事本"
    property string sessionTag: ""
    property var modelBridge
    property var quickCommands: null
    property int doingLevel: 1
    property bool darkAppearance: appearanceSettings.appearance === "dark"
    property color backgroundColor: darkAppearance ? "#191c20" : "#f4f5f7"
    property color surfaceColor: darkAppearance ? "#25292e" : "#ffffff"
    property color panel: darkAppearance ? "#30353a" : "#f6f7f8"
    property color primaryText: darkAppearance ? "#eef0f2" : "#202124"
    property color secondaryText: darkAppearance ? "#b0b5bc" : "#686d75"
    property color mutedText: darkAppearance ? "#90969e" : "#858a91"
    property color borderColor: darkAppearance ? "#41474f" : "#d8dade"
    property color inputColor: darkAppearance ? "#25292e" : "#ffffff"
    property color activeTaskColor: darkAppearance
        ? ["#293a2f", "#3b3527", "#3d2e2c", "#382e42"][doingLevel - 1]
        : ["#edf6f0", "#fbf4e6", "#fbefed", "#f3ecf9"][doingLevel - 1]
    property var riskColors: darkAppearance
        ? ["#58bd78", "#e5b94f", "#f0846b", "#c084fc"]
        : ["#26834a", "#a36a00", "#c44f3b", "#7e3bb5"]
    property color accent: riskColors[Math.max(0, Math.min(3, doingLevel - 1))]
    property int activeTab: 0
    property bool collapsed: false
    property int expandedHeight: 816
    property real fontZoom: 1.15

    Settings {
        id: appearanceSettings
        category: "Appearance"
        property string appearance: "dark"
    }

    function toggleAppearance() {
        appearanceSettings.appearance = darkAppearance ? "light" : "dark"
    }

    onCollapsedChanged: {
        if (collapsed) {
            expandedHeight = height
            minimumHeight = 0
            height = 50
        } else {
            minimumHeight = 552
            height = Math.max(552, expandedHeight)
        }
    }

    function updateSkin() {
        if (!modelBridge) return
        let level = 1
        for (let i = 0; i < modelBridge.count; ++i) {
            if (modelBridge.statusAt(i) === "doing") {
                level = modelBridge.levelAt(i)
                break
            }
        }
        doingLevel = Math.min(4, level)
    }

    function setZoom(target) {
        const next = Math.max(0.8, Math.min(1.8, target))
        if (Math.abs(next - fontZoom) < 0.001) return
        const ratio = next / fontZoom
        fontZoom = next
        width = Math.max(432, Math.round(width * ratio))
        if (collapsed) expandedHeight = Math.round(expandedHeight * ratio)
        else height = Math.max(552, Math.round(height * ratio))
    }

    Connections {
        target: root.modelBridge
        function onChanged() { root.updateSkin() }
        function onFieldsChanged() { root.updateSkin() }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        WindowHeader {
            windowRoot: root
            windowTitle: root.windowTitle
            sessionTag: root.sessionTag
            modelBridge: root.modelBridge
            doingLevel: root.doingLevel
            accent: root.accent
            panel: root.panel
            surface: root.surfaceColor
            darkAppearance: root.darkAppearance
            primaryText: root.primaryText
            secondaryText: root.secondaryText
            riskColors: root.riskColors
            collapsed: root.collapsed
            fontZoom: root.fontZoom
            activeTab: root.activeTab
            onTabSelected: (index) => root.activeTab = index
        }

        TaskPage {
            visible: !root.collapsed && root.activeTab === 0
            modelBridge: root.modelBridge
            fontZoom: root.fontZoom
            accent: root.accent
            panel: root.panel
            darkAppearance: root.darkAppearance
            mutedText: root.mutedText
            primaryText: root.primaryText
            secondaryText: root.secondaryText
            borderColor: root.borderColor
            inputColor: root.inputColor
            activeTaskColor: root.activeTaskColor
            surfaceColor: root.surfaceColor
            riskColors: root.riskColors
        }

        QuickCommandsPage {
            visible: !root.collapsed && root.activeTab === 1
            quickCommands: root.quickCommands
            fontZoom: root.fontZoom
            accent: root.accent
            panel: root.panel
            mutedText: root.mutedText
            primaryText: root.primaryText
            secondaryText: root.secondaryText
            borderColor: root.borderColor
            inputColor: root.inputColor
        }
    }

    WindowChrome {
        anchors.fill: parent
        z: 1
        windowRoot: root
        doingLevel: root.doingLevel
        darkAppearance: root.darkAppearance
        collapsed: root.collapsed
    }

    Shortcut { sequence: "Escape"; onActivated: root.collapsed = !root.collapsed }
    Shortcut { sequence: "Ctrl++"; onActivated: root.setZoom(root.fontZoom + 0.1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: root.setZoom(root.fontZoom - 0.1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: root.setZoom(1.15) }

    Component.onCompleted: {
        contentItem.forceActiveFocus()
        updateSkin()
    }
}
