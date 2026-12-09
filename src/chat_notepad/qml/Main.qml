pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ApplicationWindow {
    id: root

    width: 576
    height: 816
    minimumWidth: 432
    minimumHeight: 552
    visible: true
    flags: Qt.Window | Qt.WindowStaysOnTopHint | Qt.FramelessWindowHint
    color: "#22252a"
    title: windowTitle

    property string windowTitle: "对话记事本"
    property string sessionTag: ""
    property var modelBridge
    property var quickCommands: null
    property int doingLevel: 1
    property color accent: ["#48c661", "#e6c653", "#f0846b", "#c084fc"][doingLevel - 1]
    property color panel: ["#2a352d", "#33352b", "#362d2c", "#322d38"][doingLevel - 1]
    property int activeTab: 0
    property bool collapsed: false
    property int expandedHeight: 816
    property real fontZoom: 1.15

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
        doingLevel = level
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
        }

        QuickCommandsPage {
            visible: !root.collapsed && root.activeTab === 1
            quickCommands: root.quickCommands
            fontZoom: root.fontZoom
            accent: root.accent
            panel: root.panel
        }
    }

    WindowChrome {
        anchors.fill: parent
        z: 1
        windowRoot: root
        doingLevel: root.doingLevel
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
