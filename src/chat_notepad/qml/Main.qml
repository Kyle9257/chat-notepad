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
    property var modelBridge
    property int doingLevel: 1
    property color accent: ["#48c661", "#e6c653", "#f0846b", "#c084fc"][doingLevel - 1]
    property color panel: ["#2a352d", "#33352b", "#362d2c", "#322d38"][doingLevel - 1]
    property int activeTab: 0
    property bool collapsed: false

    function updateSkin() {
        let level = 1
        for (let i = 0; i < modelBridge.count; ++i) {
            if (modelBridge.statusAt(i) === "doing") {
                level = modelBridge.levelAt(i)
                break
            }
        }
        doingLevel = level
    }
    function addCurrentTask() {
        modelBridge.addTask(newTask.text)
        newTask.clear()
    }

    Connections {
        target: root.modelBridge
        function onChanged() { root.updateSkin() }
        function onFieldsChanged() { root.updateSkin() }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.collapsed ? 50 : 98
            color: root.panel
            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: 100
                onPressed: root.startSystemMove()
                onDoubleClicked: root.showNormal()
            }
            RowLayout {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.right: chrome.left
                anchors.rightMargin: 8
                anchors.top: parent.top
                height: 50
                spacing: 10
                Rectangle {
                    Layout.preferredWidth: 4
                    Layout.preferredHeight: 34
                    radius: 2
                    color: root.accent
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Label {
                        text: "对话记事本"
                        color: "#e8eaed"
                        font.pixelSize: 16
                        font.bold: true
                    }
                    Label {
                        text: "PYTHON  ·  QML"
                        color: "#a9b1bb"
                        font.pixelSize: 9
                    }
                }
                Label {
                    text: root.modelBridge.completed + "/" + root.modelBridge.count
                    color: root.accent
                    font.pixelSize: 12
                    font.bold: true
                }
                Label {
                    text: root.windowTitle
                    color: "#a9b1bb"
                    elide: Text.ElideRight
                    Layout.maximumWidth: 180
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
                        color: chromeMouse.containsMouse ? (modelData === "×" ? "#b83b42" : "#465052") : "transparent"
                        Label { anchors.centerIn: parent; text: parent.modelData; color: "#e8eaed"; font.pixelSize: 17 }
                        MouseArea {
                            id: chromeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                if (parent.modelData === "×") root.close()
                                else if (parent.modelData === "−") root.showMinimized()
                                else root.visibility = root.visibility === Window.Maximized ? Window.Windowed : Window.Maximized
                            }
                        }
                    }
                }
            }
            Row {
                visible: !root.collapsed
                anchors.left: parent.left
                anchors.leftMargin: 30
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.bottom: parent.bottom
                height: 38
                spacing: 4
                Repeater {
                    model: ["规划 / 待办", "快捷命令"]
                    delegate: Item {
                        required property int index
                        required property string modelData
                        width: 118
                        height: 38
                        Label {
                            anchors.centerIn: parent
                            text: parent.modelData
                            color: root.activeTab === parent.index ? root.accent : "#a9b1bb"
                            font.pixelSize: 12
                            font.bold: root.activeTab === parent.index
                        }
                        Rectangle {
                            visible: root.activeTab === parent.index
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 2
                            color: root.accent
                        }
                        MouseArea { anchors.fill: parent; onClicked: root.activeTab = parent.index }
                    }
                }
                Item { Layout.fillWidth: true }
                ToolButton {
                    text: root.collapsed ? "⌄" : "⌃"
                    onClicked: root.collapsed = !root.collapsed
                    palette.buttonText: "#a9b1bb"
                    ToolTip.visible: hovered
                    ToolTip.text: root.collapsed ? "展开" : "折叠"
                }
            }
        }

        ColumnLayout {
            visible: !root.collapsed && root.activeTab === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: 30
            Layout.rightMargin: 26
            Layout.topMargin: 12
            Layout.bottomMargin: 18
            spacing: 7

            Label {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                text: root.modelBridge.goal || "（未设定目标）"
                color: root.modelBridge.goal ? root.accent : "#70767f"
                font.pixelSize: 12
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: "#363b43" }
            Label { text: "规划 / 待办"; color: "#70767f"; font.pixelSize: 11 }

            ListView {
                id: taskList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.modelBridge
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                delegate: Rectangle {
                    id: taskRow
                    required property string taskId
                    required property string text
                    required property string status
                    required property int level
                    required property string parentId
                    property bool editing: false
                    property var levelColors: ["#22d3ee", "#fbbf24", "#f87171", "#c084fc"]
                    width: taskList.width - (taskRow.parentId ? 20 : 0)
                    x: taskRow.parentId ? 20 : 0
                    height: Math.max(32, rowText.implicitHeight + 12)
                    radius: 2
                    color: taskRow.status === "doing" ? "#262b36" : "transparent"
                    Rectangle {
                        width: 3
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        visible: taskRow.status === "doing" || taskRow.level > 1
                        color: taskRow.status === "doing" ? taskRow.levelColors[taskRow.level - 1] : Qt.darker(taskRow.levelColors[taskRow.level - 1], 2.2)
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: taskRow.parentId ? 26 : 8
                        anchors.rightMargin: 4
                        spacing: 5
                        ToolButton {
                            text: taskRow.status === "done" ? "✓" : taskRow.status === "doing" ? "◉" : "○"
                            palette.buttonText: taskRow.status === "done" ? "#34d399" : taskRow.status === "doing" ? taskRow.levelColors[taskRow.level - 1] : "#70767f"
                            font.pixelSize: 15
                            Layout.preferredWidth: 22
                            onClicked: root.modelBridge.cycleStatus(taskRow.taskId)
                            ToolTip.visible: hovered
                            ToolTip.text: "切换状态"
                        }
                        Label {
                            id: rowText
                            visible: !taskRow.editing
                            Layout.fillWidth: true
                            text: taskRow.text
                            color: taskRow.status === "done" ? "#70767f" : taskRow.level > 1 ? taskRow.levelColors[taskRow.level - 1] : taskRow.status === "doing" ? "#22d3ee" : "#a9b1bb"
                            wrapMode: Text.Wrap
                            font.pixelSize: taskRow.parentId ? 11 : 13
                            font.strikeout: taskRow.status === "done"
                            TapHandler { onDoubleTapped: { taskEdit.text = taskRow.text; taskRow.editing = true; taskEdit.forceActiveFocus(); taskEdit.selectAll() } }
                        }
                        ToolButton {
                            text: "×"
                            palette.buttonText: "#70767f"
                            onClicked: root.modelBridge.removeTask(taskRow.taskId)
                            ToolTip.visible: hovered
                            ToolTip.text: "删除待办"
                        }
                        TextField {
                            id: taskEdit
                            visible: taskRow.editing
                            Layout.fillWidth: true
                            text: taskRow.text
                            onAccepted: { root.modelBridge.setTaskText(taskRow.taskId, text); taskRow.editing = false }
                            Keys.onEscapePressed: taskRow.editing = false
                        }
                    }
                    TapHandler { acceptedButtons: Qt.RightButton; onTapped: rowMenu.popup() }
                    Menu {
                        id: rowMenu
                        MenuItem { text: "完成"; onTriggered: root.modelBridge.setStatus(taskRow.taskId, "done") }
                        MenuItem { text: "退回待办"; onTriggered: root.modelBridge.setStatus(taskRow.taskId, "todo") }
                        MenuItem { text: "删除"; onTriggered: root.modelBridge.removeTask(taskRow.taskId) }
                    }
                }
                Label {
                    anchors.centerIn: parent
                    visible: root.modelBridge.count === 0
                    text: "把当前问题的排查步骤写进来"
                    color: "#70767f"
                    font.pixelSize: 12
                }
            }

            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: newTask
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    placeholderText: "添加待办，前缀 ! / !! / !!! 设置级别"
                    onAccepted: root.addCurrentTask()
                    background: Rectangle { color: "#1a1c20"; border.color: "#363b43"; radius: 2 }
                }
                ToolButton {
                    text: "+"
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    palette.button: root.panel
                    palette.buttonText: root.accent
                    onClicked: root.addCurrentTask()
                }
            }

            Label { text: "速记"; color: "#70767f"; font.pixelSize: 11 }
            TextArea {
                id: notesField
                Layout.fillWidth: true
                Layout.preferredHeight: 92
                placeholderText: "记录临时信息"
                text: root.modelBridge.notes
                wrapMode: TextEdit.Wrap
                background: Rectangle { color: "#1a1c20"; border.color: "#363b43"; radius: 2 }
                onTextChanged: noteSave.restart()
            }

            Rectangle {
                Layout.fillWidth: true
                height: 4
                color: "#1a1c20"
                Rectangle {
                    width: root.modelBridge.count ? parent.width * root.modelBridge.completed / root.modelBridge.count : 0
                    height: parent.height
                    color: root.modelBridge.count && root.modelBridge.completed === root.modelBridge.count ? "#fbbf24" : root.accent
                    Behavior on width { NumberAnimation { duration: 260 } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                spacing: 6
                Repeater {
                    model: ["复制全部", "清空已完成", "重置"]
                    delegate: Button {
                        required property string modelData
                        text: modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        font.pixelSize: 11
                        palette.button: root.panel
                        palette.buttonText: root.accent
                        onClicked: {
                            if (modelData === "复制全部") root.modelBridge.copyAll()
                            else if (modelData === "清空已完成") root.modelBridge.clearDone()
                            else root.modelBridge.clearAll()
                        }
                    }
                }
                Label { text: "Ctrl +/- 字号"; color: "#70767f"; font.pixelSize: 10 }
            }
        }

        Item {
            visible: !root.collapsed && root.activeTab === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            Label {
                anchors.centerIn: parent
                text: "快捷命令页尚未迁移完成"
                color: "#a9b1bb"
                font.pixelSize: 13
            }
        }
    }

    Timer { id: noteSave; interval: 300; onTriggered: root.modelBridge.setNotes(notesField.text) }
    Component.onCompleted: { contentItem.forceActiveFocus(); updateSkin() }
}
