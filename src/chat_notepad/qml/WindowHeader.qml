pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: header

    property var windowRoot
    property string windowTitle: "对话记事本"
    property string sessionTag: ""
    property var modelBridge
    property int doingLevel: 1
    property color accent: "#48c661"
    property color panel: "#2a352d"
    property color surface: "#2a2d33"
    property bool darkAppearance: true
    property color primaryText: "#e8eaed"
    property color secondaryText: "#a9b1bb"
    property var riskColors: ["#58bd78", "#e5b94f", "#f0846b"]
    property bool collapsed: false
    property real fontZoom: 1.15
    property int activeTab: 0

    signal tabSelected(int index)

    Layout.fillWidth: true
    Layout.preferredHeight: collapsed ? 50 : 142
    color: surface

    MouseArea {
        anchors.fill: parent
        anchors.rightMargin: 100
        onPressed: header.windowRoot.startSystemMove()
        onDoubleClicked: header.windowRoot.visibility =
            header.windowRoot.visibility === Window.Maximized ? Window.Windowed : Window.Maximized
    }

//标题位置
    RowLayout {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: chrome.left
        anchors.rightMargin: 8
        anchors.top: parent.top
        height: 42
        spacing: 8

        Image {
            Layout.preferredWidth: 132
            Layout.preferredHeight: 42
            source: "icon-titlebar.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
        Label {
            text: "v2.2.0"
            color: header.secondaryText
            font.pixelSize: 14 * header.fontZoom
            Layout.fillWidth: true
        }
    }

    RowLayout {
        visible: !header.collapsed
        anchors.left: parent.left
        anchors.leftMargin: 174
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.top: parent.top
        anchors.topMargin: 91
        height: 20
        spacing: 6

        Rectangle {
            Layout.preferredWidth: 7
            Layout.preferredHeight: 7
            radius: 4
            color: !header.modelBridge || header.modelBridge.runtimeStatus === "idle"
                ? header.secondaryText
                : header.modelBridge.runtimeStatus === "attention" ? "#f0846b" : header.accent
        }
        Label {
            text: header.modelBridge ? header.modelBridge.bindingLabel : "未绑定当前对话"
            color: header.secondaryText
            font.pixelSize: 10 * header.fontZoom
            elide: Text.ElideRight
            Layout.preferredWidth: Math.min(120 * header.fontZoom, implicitWidth)
        }
        Label {
            visible: text.length > 0
            text: header.modelBridge ? header.modelBridge.workspaceLabel : ""
            color: header.secondaryText
            font.pixelSize: 10 * header.fontZoom
            elide: Text.ElideRight
            Layout.preferredWidth: Math.min(90 * header.fontZoom, implicitWidth)
        }
        Label {
            text: header.modelBridge ? header.modelBridge.currentActivity : ""
            color: header.primaryText
            font.pixelSize: 10 * header.fontZoom
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

//信号灯外壳
    Rectangle {
        visible: !header.collapsed
        z: 1
        anchors.left: parent.left
        anchors.leftMargin: 30
        anchors.top: parent.top
        anchors.topMargin: 60
        width: 134
        height: 37
        radius: 8
        color: header.darkAppearance ? "#1a1c20" : "#f7f8f9"
        border.width: 1
        border.color: header.darkAppearance ? "#526657" : "#cbd3ce"

        Row {
        visible: !header.collapsed
        z: 2
        anchors.centerIn: parent
        spacing: 14

        Repeater {
            model: [header.riskColors[0], header.riskColors[1], header.riskColors[2]]
            delegate: Rectangle {
                id: signalLamp
                required property int index
                required property color modelData
                readonly property bool active: (index === 0 && header.doingLevel === 1)
                    || (index === 1 && header.doingLevel === 2)
                    || (index === 2 && header.doingLevel >= 3)

                width: 28
                height: 28
                radius: width / 2
                color: active ? modelData : header.darkAppearance
                    ? Qt.darker(modelData, 2.4)
                    : ["#dce6df", "#ebe4d5", "#eee0de"][index]
                border.width: 2
                border.color: "#59605d"

                Rectangle {
                    id: lampPulse
                    anchors.fill: parent
                    anchors.margins: 10
                    z: 2
                    radius: parent.radius - 2
                    color: Qt.lighter(signalLamp.modelData, 1.6)
                    opacity: 0
                }

                Rectangle {
                    id: lampGlow
                    anchors.fill: parent
                    anchors.margins:5
                    z: 1
                    radius: width / 2 + 5
                    color: "transparent"
                    border.color: signalLamp.modelData
                    border.width: 2
                    opacity: 0
                }
                SequentialAnimation {
                    running: signalLamp.active
                    loops: Animation.Infinite
                    ParallelAnimation {
                        NumberAnimation { target: signalLamp; property: "opacity"; to: 0.4; duration: 220; easing.type: Easing.InQuad }
                        NumberAnimation { target: lampGlow; property: "opacity"; to: 0.02; duration: 220; easing.type: Easing.InQuad }
                        NumberAnimation { target: lampHighlight; property: "opacity"; to: 0.45; duration: 220; easing.type: Easing.InQuad }
                        NumberAnimation { target: lampPulse; property: "opacity"; to: 0; duration: 220; easing.type: Easing.InQuad }
                    }
                    ParallelAnimation {
                        NumberAnimation { target: signalLamp; property: "opacity"; to: 1; duration: 1100; easing.type: Easing.OutCubic }
                        NumberAnimation { target: lampGlow; property: "opacity"; to: 0.38; duration: 1100; easing.type: Easing.OutCubic }
                        NumberAnimation { target: lampHighlight; property: "opacity"; to: 1; duration: 800; easing.type: Easing.OutCubic }
                        NumberAnimation { target: lampPulse; property: "opacity"; to: 0.28; duration: 1100; easing.type: Easing.OutCubic }
                    }
                    PauseAnimation { duration: 120 }
                    ParallelAnimation {
                        NumberAnimation { target: lampPulse; property: "opacity"; to: 0.95; duration: 55; easing.type: Easing.OutQuad }
                        NumberAnimation { target: lampGlow; property: "opacity"; to: 0.72; duration: 55; easing.type: Easing.OutQuad }
                    }
                    ParallelAnimation {
                        NumberAnimation { target: lampPulse; property: "opacity"; to: 0.28; duration: 130; easing.type: Easing.InOutSine }
                        NumberAnimation { target: lampGlow; property: "opacity"; to: 0.38; duration: 130; easing.type: Easing.InOutSine }
                    }
                    PauseAnimation { duration: 100 }
                    ParallelAnimation {
                        NumberAnimation { target: signalLamp; property: "opacity"; to: 0.4; duration: 650; easing.type: Easing.InOutSine }
                        NumberAnimation { target: lampGlow; property: "opacity"; to: 0.02; duration: 650; easing.type: Easing.InOutSine }
                        NumberAnimation { target: lampHighlight; property: "opacity"; to: 0.45; duration: 650; easing.type: Easing.InOutSine }
                        NumberAnimation { target: lampPulse; property: "opacity"; to: 0; duration: 650; easing.type: Easing.InOutSine }
                    }
                    onStopped: {
                        signalLamp.opacity = 1
                        lampGlow.opacity = 0
                        lampPulse.opacity = 0
                        lampHighlight.opacity = signalLamp.active ? 0.9 : 0.28
                    }
                }
                Rectangle {
                    id: lampHighlight
                    anchors.centerIn: parent
                    z: 3
                    width: 8
                    height: width
                    radius: width / 2
                    color: header.darkAppearance ? "#f4f7f0" : "#ffffff"
                    opacity: parent.color === parent.modelData ? 0.9 : 0.28
                }
            }
        }
    }
    }


    RowLayout {
        visible: !header.collapsed
        anchors.left: parent.left
        anchors.leftMargin: 174
        anchors.right: parent.right
        anchors.rightMargin: 98
        anchors.top: parent.top
        anchors.topMargin: 62
        height: 26
        spacing: 8

        Label {
            text: header.windowTitle
            color: header.primaryText
            font.pixelSize: 13 * header.fontZoom
            font.bold: true
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Label {
            text: header.modelBridge ? header.modelBridge.completed + "/" + header.modelBridge.count : "0/0"
            color: header.accent
            font.pixelSize: 11 * header.fontZoom
            font.bold: true
        }
        Label {
            text: header.sessionTag ? "#" + header.sessionTag : ""
            color: header.darkAppearance ? "#79aef2" : "#2867ad"
            font.pixelSize: 10 * header.fontZoom
        }
    }

    Row {
        id: chrome
        anchors.right: parent.right
        anchors.top: parent.top
        height: 42
        spacing: 0

        Repeater {
            model: ["−", "□", "×"]
            delegate: Rectangle {
                required property string modelData
                width: 34
                height: 36
                color: "transparent"

                Label {
                    anchors.centerIn: parent
                    text: parent.modelData
                    color: chromeMouse.containsMouse && parent.modelData === "×" ? "#f0846b" : header.primaryText
                    font.pixelSize: 17 * header.fontZoom
                }
                MouseArea {
                    id: chromeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        if (parent.modelData === "×") header.windowRoot.close()
                        else if (parent.modelData === "−") header.windowRoot.showMinimized()
                        else header.windowRoot.visibility =
                            header.windowRoot.visibility === Window.Maximized ? Window.Windowed : Window.Maximized
                    }
                }
            }
        }
    }

    Row {
        visible: !header.collapsed
        anchors.left: parent.left
        anchors.leftMargin: 30
        anchors.right: parent.right
        anchors.rightMargin: 58
        anchors.bottom: parent.bottom
        height: 30
        spacing: 4

        Repeater {
            model: ["规划 / 待办", "快捷命令"]
            delegate: Item {
                required property int index
                required property string modelData
                width: 118
                height: 30

                Label {
                    anchors.centerIn: parent
                    text: parent.modelData
                    color: header.activeTab === parent.index ? header.accent : header.secondaryText
                    font.pixelSize: 12 * header.fontZoom
                    font.bold: header.activeTab === parent.index
                }
                Rectangle {
                    visible: header.activeTab === parent.index
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 2
                    color: header.accent
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: header.tabSelected(parent.index)
                }
            }
        }
        Item { Layout.fillWidth: true }
    }

    ToolButton {
        id: appearanceButton
        visible: !header.collapsed
        anchors.right: parent.right
        anchors.rightMargin: 17
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        width: 28
        height: 28
        text: header.darkAppearance ? "☀" : "☾"
        palette.buttonText: header.secondaryText
        font.pixelSize: 16 * header.fontZoom
        padding: 0
        Accessible.name: header.darkAppearance ? "切换到浅色背景" : "切换到深色背景"
        ToolTip.visible: hovered
        ToolTip.text: header.darkAppearance ? "切换到浅色背景" : "切换到深色背景"
        background: Rectangle {
            radius: 6
            color: appearanceButton.hovered ? header.panel : "transparent"
        }
        onClicked: header.windowRoot.toggleAppearance()
    }
}
