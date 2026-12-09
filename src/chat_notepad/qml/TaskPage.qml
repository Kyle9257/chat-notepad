pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: page

    property var modelBridge
    property real fontZoom: 1.15
    property color accent: "#48c661"
    property color panel: "#2a352d"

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
        text: page.modelBridge.goal || "（未设定目标）"
        color: page.modelBridge.goal ? page.accent : "#70767f"
        font.pixelSize: 12 * page.fontZoom
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    Rectangle { Layout.fillWidth: true; height: 1; color: "#363b43" }
    Label { text: "规划 / 待办"; color: "#70767f"; font.pixelSize: 11 * page.fontZoom }

    ListView {
        id: taskList
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: 2
        model: page.modelBridge
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Rectangle {
            id: taskRow
            required property string taskId
            required property int index
            required property string text
            required property string status
            required property int level
            required property string parentId
            property bool editing: false
            property var levelColors: ["#48c661", "#e6c653", "#f0846b", "#f0846b"]

            width: taskList.width - (taskRow.parentId ? 20 : 0)
            x: taskRow.parentId ? 20 : 0
            height: Math.max(
                40,
                rowText.implicitHeight + 12,
                statusIndicator.implicitHeight + 8,
                removeButton.implicitHeight + 8,
                taskRow.editing ? taskEdit.implicitHeight + 8 : 0
            )
            radius: 2
            color: taskRow.status === "doing" ? "#262b36" : "transparent"
            border.width: ListView.isCurrentItem ? 1 : 0
            border.color: page.accent

            Rectangle {
                id: statusBar
                width: 5
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                visible: true
                color: taskRow.levelColors[taskRow.level - 1]
                SequentialAnimation on opacity {
                    running: taskRow.status === "doing"
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.45; duration: 750 }
                    NumberAnimation { to: 1; duration: 750 }
                }
            }

            //具体每一个待办项
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: taskRow.parentId ? 26 : 8
                anchors.rightMargin: 4
                anchors.topMargin: 4
                anchors.bottomMargin: 4
                spacing: 8

                //状态指示
                Label {
                    id: statusIndicator
                    text: taskRow.status === "done" ? "✓" : taskRow.status === "doing" ? "◉" : "○"
                    color: taskRow.status === "done" ? "#34d399" : taskRow.status === "doing" ? taskRow.levelColors[taskRow.level - 1] : "#70767f"
                    font.pixelSize: 25 * page.fontZoom
                    Layout.preferredWidth: 22
                    Layout.alignment: Qt.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                //具体待办内容
                Label {
                    id: rowText
                    visible: !taskRow.editing
                    Layout.fillWidth: true
                    text: taskRow.text
                    color: taskRow.status === "done" ? "#70767f" : taskRow.levelColors[taskRow.level - 1]
                    wrapMode: Text.Wrap
                    verticalAlignment: Text.AlignVCenter
                    Layout.alignment: Qt.AlignVCenter
                    font.pixelSize: (taskRow.parentId ? 11 : 13) * page.fontZoom
                    font.strikeout: taskRow.status === "done"
                }
                //右侧删除按钮
                ToolButton {
                    id: removeButton
                    text: "x"
                    palette.buttonText: "#70767f"
                    onClicked: page.modelBridge.removeTask(taskRow.taskId)
                    font.pixelSize: 15 * page.fontZoom
                    Layout.alignment: Qt.AlignVCenter
                    ToolTip.visible: hovered
                    ToolTip.text: "删除待办"
                    background: Rectangle { color: "transparent" }
                }
                TextField {
                    id: taskEdit
                    visible: taskRow.editing
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: taskRow.text
                    onAccepted: {
                        page.modelBridge.setTaskText(taskRow.taskId, text)
                        taskRow.editing = false
                    }
                    Keys.onEscapePressed: taskRow.editing = false
                }
            }
            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    if (!taskRow.editing) {
                        taskList.currentIndex = taskRow.index
                        page.modelBridge.setStatus(taskRow.taskId, "doing")
                    }
                }
                onDoubleTapped: {
                    if (!taskRow.editing) {
                        taskList.currentIndex = taskRow.index
                        page.modelBridge.setStatus(taskRow.taskId, "done")
                    }
                }
            }
            TapHandler { acceptedButtons: Qt.RightButton; onTapped: rowMenu.popup() }
            Menu {
                id: rowMenu
                MenuItem { text: "编辑文字"; onTriggered: taskRow.startEditing() }
                MenuItem {
                    text: "添加子项"
                    enabled: !taskRow.parentId
                    onTriggered: {
                        subtaskDialog.parentId = taskRow.taskId
                        subtaskDialog.open()
                    }
                }
                MenuItem { text: "完成"; onTriggered: page.modelBridge.setStatus(taskRow.taskId, "done") }
                MenuItem { text: "退回待办"; onTriggered: page.modelBridge.setStatus(taskRow.taskId, "todo") }
                Menu {
                    title: "设置分级"
                    Repeater {
                        model: ["一般", "中度", "核心", "重构"]
                        delegate: MenuItem {
                            required property int index
                            required property string modelData
                            text: modelData
                            onTriggered: page.modelBridge.setLevel(taskRow.taskId, index + 1)
                        }
                    }
                }
                MenuItem { text: "删除"; onTriggered: page.modelBridge.removeTask(taskRow.taskId) }
            }
            Drag.source: taskRow
            Drag.active: reorderHandler.active
            Drag.keys: ["chat-notepad-task"]
            DropArea {
                anchors.fill: parent
                keys: ["chat-notepad-task"]
                onDropped: (drop) => {
                    if (drop.source && drop.source.taskId)
                        page.modelBridge.moveTask(drop.source.taskId, taskRow.taskId)
                }
            }

            function startEditing() {
                taskEdit.text = taskRow.text
                taskRow.editing = true
                taskEdit.forceActiveFocus()
                taskEdit.selectAll()
            }
        }
        Label {
            anchors.centerIn: parent
            visible: page.modelBridge.count === 0
            text: "把当前问题的排查步骤写进来"
            color: "#70767f"
            font.pixelSize: 12 * page.fontZoom
        }
    }

    RowLayout {
        Layout.fillWidth: true
        TextField {
            id: newTask
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            placeholderText: "添加待办，前缀 ! 绿色 / !! 黄色 / !!! 红色"
            onAccepted: page.addCurrentTask()
            background: Rectangle { color: "#1a1c20"; border.color: "#363b43"; radius: 2 }
        }
        ToolButton {
            text: "+"
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            palette.button: page.panel
            palette.buttonText: page.accent
            onClicked: page.addCurrentTask()
        }
    }

    Label { text: "速记"; color: "#70767f"; font.pixelSize: 11 * page.fontZoom }
    TextArea {
        id: notesField
        Layout.fillWidth: true
        Layout.preferredHeight: 92
        placeholderText: "记录临时信息"
        text: page.modelBridge.notes
        wrapMode: TextEdit.Wrap
        background: Rectangle { color: "#1a1c20"; border.color: "#363b43"; radius: 2 }
        onTextChanged: noteSave.restart()
    }

    Rectangle {
        Layout.fillWidth: true
        height: 4
        color: "#1a1c20"
        Rectangle {
            width: page.modelBridge.count ? parent.width * page.modelBridge.completed / page.modelBridge.count : 0
            height: parent.height
            color: page.modelBridge.count && page.modelBridge.completed === page.modelBridge.count ? "#fbbf24" : page.accent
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
                id: bottomAction
                required property string modelData
                text: modelData
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                Layout.maximumHeight: 24
                font.pixelSize: 10 * page.fontZoom
                padding: 2
                leftPadding: 5
                rightPadding: 5
                palette.buttonText: modelData === "复制全部" ? "#8de39a" : modelData === "清空已完成" ? "#f5d778" : "#f29a8a"
                background: Rectangle {
                    radius: 2
                    color: bottomAction.modelData === "复制全部" ? "#263d2b" : bottomAction.modelData === "清空已完成" ? "#403b25" : "#432b2b"
                    border.color: bottomAction.modelData === "复制全部" ? "#48c661" : bottomAction.modelData === "清空已完成" ? "#e6c653" : "#f0846b"
                    border.width: 1
                }
                onClicked: {
                    if (modelData === "复制全部") page.modelBridge.copyAll()
                    else if (modelData === "清空已完成") page.modelBridge.clearDone()
                    else page.modelBridge.clearAll()
                }
            }
        }
        Label { text: "Ctrl +/- 字号"; color: "#70767f"; font.pixelSize: 10 * page.fontZoom }
    }

    Dialog {
        id: subtaskDialog
        property string parentId: ""
        title: "添加二级待办"
        standardButtons: Dialog.Ok | Dialog.Cancel
        modal: true
        anchors.centerIn: Overlay.overlay
        width: Math.min(360, page.width - 48)
        contentItem: TextField {
            id: subtaskText
            placeholderText: "输入子任务"
            onAccepted: subtaskDialog.accept()
        }
        onOpened: { subtaskText.clear(); subtaskText.forceActiveFocus() }
        onAccepted: page.modelBridge.addSubtask(parentId, subtaskText.text)
    }

    Timer {
        id: noteSave
        interval: 300
        onTriggered: page.modelBridge.setNotes(notesField.text)
    }

    Component.onCompleted: {
        for (let row = 0; row < modelBridge.count; ++row) {
            if (modelBridge.statusAt(row) === "doing") {
                taskList.currentIndex = row
                break
            }
        }
    }

    function addCurrentTask() {
        modelBridge.addTask(newTask.text)
        newTask.clear()
    }
}
