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
    property color surfaceColor: "#25292e"
    property bool darkAppearance: true
    property color mutedText: "#70767f"
    property color primaryText: "#e8eaed"
    property color secondaryText: "#b0b5bc"
    property color borderColor: "#363b43"
    property color inputColor: "#1a1c20"
    property color activeTaskColor: "#262b36"
    property var riskColors: ["#58bd78", "#e5b94f", "#f0846b"]
    property string actionNotice: ""
    property int newTaskLevel: 1
    property string subtaskParentId: ""
    property int subtaskLevel: 1
    property string draggedTaskId: ""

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
        color: page.modelBridge.goal ? page.accent : page.mutedText
        font.pixelSize: 12 * page.fontZoom
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }
    Rectangle { Layout.fillWidth: true; height: 1; color: page.borderColor }
    Label { text: "规划 / 待办"; color: page.mutedText; font.pixelSize: 11 * page.fontZoom }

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
            property var levelColors: page.riskColors
            property real dragStartX: 0
            property real dragStartY: 0
            readonly property int riskColorIndex: Math.max(0, Math.min(2, taskRow.level - 1))

            width: taskList.width - (taskRow.parentId ? 20 : 0)
            x: taskRow.parentId ? 20 : 0
            height: Math.max(
                40,
                rowText.implicitHeight + 12,
                statusIndicator.implicitHeight + 8,
                removeButton.implicitHeight + 8
            )
            radius: 2
            color: taskRow.status === "doing" ? page.activeTaskColor : "transparent"
            border.width: ListView.isCurrentItem ? 1 : 0
            border.color: page.accent

            Rectangle {
                id: statusBar
                width: 5
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                visible: true
                color: taskRow.levelColors[taskRow.riskColorIndex]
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
                    color: taskRow.status === "done" ? (page.darkAppearance ? "#34d399" : "#26834a") : taskRow.status === "doing" ? taskRow.levelColors[taskRow.riskColorIndex] : page.mutedText
                    font.pixelSize: 25 * page.fontZoom
                    Layout.preferredWidth: 22
                    Layout.alignment: Qt.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                //具体待办内容
                Label {
                    id: rowText
                    Layout.fillWidth: true
                    text: taskRow.text
                    color: taskRow.status === "done" ? page.mutedText : taskRow.levelColors[taskRow.riskColorIndex]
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
                    palette.buttonText: page.mutedText
                    onClicked: page.modelBridge.removeTask(taskRow.taskId)
                    font.pixelSize: 15 * page.fontZoom
                    Layout.alignment: Qt.AlignVCenter
                    ToolTip.visible: hovered
                    ToolTip.text: "删除待办"
                    background: Rectangle { color: "transparent" }
                }
            }
            TapHandler {
                acceptedButtons: Qt.LeftButton
                onTapped: {
                    taskList.currentIndex = taskRow.index
                    page.modelBridge.setStatus(taskRow.taskId, "doing")
                }
                onDoubleTapped: {
                    taskList.currentIndex = taskRow.index
                    page.modelBridge.setStatus(taskRow.taskId, "done")
                }
            }
            MouseArea {
                anchors.fill: parent
                z: 10
                acceptedButtons: Qt.RightButton
                onClicked: {
                    taskList.currentIndex = taskRow.index
                    rowMenu.popup()
                }
            }
            DragHandler {
                id: reorderHandler
                acceptedButtons: Qt.LeftButton
                xAxis.enabled: false
                onActiveChanged: {
                    if (active) {
                        taskRow.dragStartX = taskRow.x
                        taskRow.dragStartY = taskRow.y
                        page.draggedTaskId = taskRow.taskId
                    } else {
                        const scenePosition = reorderHandler.centroid.scenePosition
                        const listPosition = taskList.mapFromItem(
                            null, scenePosition.x, scenePosition.y)
                        const sourceId = taskRow.taskId
                        taskRow.x = taskRow.dragStartX
                        taskRow.y = taskRow.dragStartY
                        page.draggedTaskId = ""
                        taskList.forceLayout()
                        const targetIndex = taskList.indexAt(
                            listPosition.x + taskList.contentX,
                            listPosition.y + taskList.contentY)
                        const targetId = page.modelBridge.idAt(targetIndex)
                        if (targetId && targetId !== sourceId)
                            page.modelBridge.moveTask(sourceId, targetId)
                    }
                }
            }
            Menu {
                id: rowMenu
                implicitWidth: 176
                padding: 5
                background: Rectangle {
                    color: page.surfaceColor
                    radius: 6
                    border.width: 1
                    border.color: page.borderColor
                }
                MenuItem {
                    text: "新增子项"
                    enabled: !taskRow.parentId
                    onTriggered: page.openSubtaskDialog(taskRow.taskId, taskRow.level)
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? page.primaryText : page.mutedText
                        font.pixelSize: 12 * page.fontZoom
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 4
                        color: parent.highlighted ? page.panel : "transparent"
                    }
                }
                MenuSeparator {
                    contentItem: Rectangle {
                        implicitHeight: 1
                        color: page.borderColor
                    }
                }
                MenuItem {
                    text: "置顶"
                    enabled: page.modelBridge.canMoveTaskUp(taskRow.taskId)
                    onTriggered: page.modelBridge.moveTaskToTop(taskRow.taskId)
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? page.primaryText : page.mutedText
                        font.pixelSize: 12 * page.fontZoom
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle { radius: 4; color: parent.highlighted ? page.panel : "transparent" }
                }
                MenuItem {
                    text: "上移"
                    enabled: page.modelBridge.canMoveTaskUp(taskRow.taskId)
                    onTriggered: page.modelBridge.moveTaskUp(taskRow.taskId)
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? page.primaryText : page.mutedText
                        font.pixelSize: 12 * page.fontZoom
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle { radius: 4; color: parent.highlighted ? page.panel : "transparent" }
                }
                MenuItem {
                    text: "下移"
                    enabled: page.modelBridge.canMoveTaskDown(taskRow.taskId)
                    onTriggered: page.modelBridge.moveTaskDown(taskRow.taskId)
                    contentItem: Text {
                        text: parent.text
                        color: parent.enabled ? page.primaryText : page.mutedText
                        font.pixelSize: 12 * page.fontZoom
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle { radius: 4; color: parent.highlighted ? page.panel : "transparent" }
                }
            }
        }
        Label {
            anchors.centerIn: parent
            visible: page.modelBridge.count === 0
            text: "把当前问题的排查步骤写进来"
            color: page.mutedText
            font.pixelSize: 12 * page.fontZoom
        }
    }

    RowLayout {
        Layout.fillWidth: true
        TextField {
            id: newTask
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            placeholderText: "添加待办事项"
            color: page.primaryText
            placeholderTextColor: page.mutedText
            onAccepted: page.addCurrentTask()
            background: Rectangle { color: page.inputColor; border.color: page.borderColor; radius: 6 }
        }
        RowLayout {
            spacing: 2
            ButtonGroup { id: newTaskLevelGroup }
            Repeater {
                model: ["一般", "中度", "高风险"]
                delegate: ToolButton {
                    id: levelButton
                    required property int index
                    required property string modelData
                    checkable: true
                    checked: index + 1 === page.newTaskLevel
                    ButtonGroup.group: newTaskLevelGroup
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 34
                    onClicked: page.newTaskLevel = index + 1
                    ToolTip.visible: hovered
                    ToolTip.text: modelData
                    contentItem: Item {
                        Rectangle {
                            width: 10
                            height: 10
                            radius: 5
                            anchors.centerIn: parent
                            color: page.riskColors[levelButton.index]
                            border.width: levelButton.checked ? 2 : 0
                            border.color: page.primaryText
                        }
                    }
                    background: Rectangle {
                        radius: 4
                        color: levelButton.checked ? page.panel : "transparent"
                        border.width: levelButton.checked ? 1 : 0
                        border.color: page.riskColors[levelButton.index]
                    }
                }
            }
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

    Label { text: "速记"; color: page.mutedText; font.pixelSize: 11 * page.fontZoom }
    TextArea {
        id: notesField
        Layout.fillWidth: true
        Layout.preferredHeight: 92
        placeholderText: "记录临时信息"
        text: page.modelBridge.notes
        wrapMode: TextEdit.Wrap
        color: page.primaryText
        placeholderTextColor: page.mutedText
        background: Rectangle { color: page.inputColor; border.color: page.borderColor; radius: 6 }
        onTextChanged: noteSave.restart()
    }

    Rectangle {
        Layout.fillWidth: true
        height: 4
        color: page.borderColor
        Rectangle {
            width: page.modelBridge.count ? parent.width * page.modelBridge.completed / page.modelBridge.count : 0
            height: parent.height
            color: page.modelBridge.count && page.modelBridge.completed === page.modelBridge.count
                ? (page.darkAppearance ? "#fbbf24" : "#a36a00") : page.accent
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
                contentItem: Text {
                    text: bottomAction.text
                    color: bottomAction.modelData === "复制全部" ? page.accent : page.secondaryText
                    font: bottomAction.font
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                background: Rectangle {
                    radius: 7
                    color: bottomAction.down ? page.borderColor : bottomAction.hovered ? page.panel : page.surfaceColor
                    border.color: bottomAction.hovered ? page.secondaryText : page.borderColor
                    border.width: 1
                }
                onClicked: {
                    if (modelData === "复制全部") {
                        page.modelBridge.copyAll()
                        page.showActionNotice(page.modelBridge.count ? "已复制全部待办" : "当前没有待办可复制")
                    } else if (modelData === "清空已完成") {
                        let hasDone = false
                        for (let row = 0; row < page.modelBridge.count; ++row)
                            hasDone = hasDone || page.modelBridge.statusAt(row) === "done"
                        page.modelBridge.clearDone()
                        page.showActionNotice(hasDone ? "已清空已完成" : "没有已完成的待办")
                    } else {
                        const hadTasks = page.modelBridge.count > 0
                        page.modelBridge.clearAll()
                        page.showActionNotice(hadTasks ? "待办已重置" : "待办列表已经是空的")
                    }
                }
            }
        }
        Label {
            text: page.actionNotice || "Ctrl +/- 字号"
            color: page.actionNotice ? page.accent : page.mutedText
            font.pixelSize: 10 * page.fontZoom
            elide: Text.ElideRight
            Layout.maximumWidth: 124
        }
    }

    Timer {
        id: actionNoticeTimer
        interval: 2200
        onTriggered: page.actionNotice = ""
    }

    Dialog {
        id: subtaskDialog
        anchors.centerIn: parent
        modal: true
        title: "新增子项"
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: {
            if (subtaskText.text.trim()) {
                page.modelBridge.addSubtask(page.subtaskParentId, subtaskText.text, page.subtaskLevel)
                page.showActionNotice("已新增子项")
            }
            subtaskText.clear()
        }
        onRejected: subtaskText.clear()

        contentItem: ColumnLayout {
            spacing: 10
            TextField {
                id: subtaskText
                Layout.preferredWidth: 300
                placeholderText: "子项内容"
                color: page.primaryText
                placeholderTextColor: page.mutedText
                background: Rectangle { color: page.inputColor; border.color: page.borderColor; radius: 6 }
                onAccepted: subtaskDialog.accept()
            }
            RowLayout {
                spacing: 6
                Repeater {
                    model: ["一般", "中度", "高风险"]
                    delegate: Button {
                        id: subtaskLevelButton
                        required property int index
                        required property string modelData
                        text: modelData
                        checkable: true
                        checked: index + 1 === page.subtaskLevel
                        onClicked: page.subtaskLevel = index + 1
                        palette.buttonText: page.riskColors[index]
                        background: Rectangle {
                            radius: 4
                            color: subtaskLevelButton.checked ? page.panel : page.surfaceColor
                            border.width: 1
                            border.color: subtaskLevelButton.checked
                                ? page.riskColors[subtaskLevelButton.index] : page.borderColor
                        }
                    }
                }
            }
        }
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
        modelBridge.addTask(newTask.text, newTaskLevel)
        newTask.clear()
        newTask.forceActiveFocus()
    }

    function openSubtaskDialog(parentId, level) {
        subtaskParentId = parentId
        subtaskLevel = level
        subtaskDialog.open()
        subtaskText.forceActiveFocus()
    }

    function showActionNotice(message) {
        actionNotice = message
        actionNoticeTimer.restart()
    }
}
