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
    property real fontZoom: 1.0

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
    function addCurrentTask() {
        modelBridge.addTask(newTask.text)
        newTask.clear()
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

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.collapsed ? 50 : 142
            color: root.panel
            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: 100
                onPressed: root.startSystemMove()
                onDoubleClicked: root.visibility = root.visibility === Window.Maximized ? Window.Windowed : Window.Maximized
            }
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
                    text: "v2.0.0"
                    color: "#a9b1bb"
                    font.pixelSize: 10 * root.fontZoom
                    Layout.fillWidth: true
                }
            }
            RowLayout {
                visible: !root.collapsed
                anchors.left: parent.left
                anchors.leftMargin: 174
                anchors.right: parent.right
                anchors.rightMargin: 98
                anchors.top: parent.top
                anchors.topMargin: 62
                height: 26
                spacing: 8
                Label {
                    text: root.windowTitle
                    color: "#e8eaed"
                    font.pixelSize: 13 * root.fontZoom
                    font.bold: true
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Label {
                    text: root.modelBridge ? root.modelBridge.completed + "/" + root.modelBridge.count : "0/0"
                    color: root.accent
                    font.pixelSize: 11 * root.fontZoom
                    font.bold: true
                }
                Label {
                    text: root.sessionTag ? "#" + root.sessionTag : ""
                    color: "#4c9aff"
                    font.pixelSize: 10 * root.fontZoom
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
                        Label { anchors.centerIn: parent; text: parent.modelData; color: "#e8eaed"; font.pixelSize: 17 * root.fontZoom }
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
                            color: root.activeTab === parent.index ? root.accent : "#a9b1bb"
                            font.pixelSize: 12 * root.fontZoom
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
                font.pixelSize: 12 * root.fontZoom
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: "#363b43" }
            Label { text: "规划 / 待办"; color: "#70767f"; font.pixelSize: 11 * root.fontZoom }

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
                        id: statusBar
                        width: 3
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        visible: taskRow.status === "doing" || taskRow.level > 1
                        color: taskRow.status === "doing" ? taskRow.levelColors[taskRow.level - 1] : Qt.darker(taskRow.levelColors[taskRow.level - 1], 2.2)
                        SequentialAnimation on opacity {
                            running: taskRow.status === "doing"
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.45; duration: 750 }
                            NumberAnimation { to: 1; duration: 750 }
                        }
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: taskRow.parentId ? 26 : 8
                        anchors.rightMargin: 4
                        spacing: 5
                        ToolButton {
                            text: taskRow.status === "done" ? "✓" : taskRow.status === "doing" ? "◉" : "○"
                            palette.buttonText: taskRow.status === "done" ? "#34d399" : taskRow.status === "doing" ? taskRow.levelColors[taskRow.level - 1] : "#70767f"
                            font.pixelSize: 15 * root.fontZoom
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
                            font.pixelSize: (taskRow.parentId ? 11 : 13) * root.fontZoom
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
                        MenuItem {
                            text: "添加子项"
                            enabled: !taskRow.parentId
                            onTriggered: { subtaskDialog.parentId = taskRow.taskId; subtaskDialog.open() }
                        }
                        MenuItem { text: "完成"; onTriggered: root.modelBridge.setStatus(taskRow.taskId, "done") }
                        MenuItem { text: "退回待办"; onTriggered: root.modelBridge.setStatus(taskRow.taskId, "todo") }
                        Menu {
                            title: "设置分级"
                            Repeater {
                                model: ["一般", "中度", "核心", "重构"]
                                delegate: MenuItem {
                                    required property int index
                                    required property string modelData
                                    text: modelData
                                    onTriggered: root.modelBridge.setLevel(taskRow.taskId, index + 1)
                                }
                            }
                        }
                        MenuItem { text: "删除"; onTriggered: root.modelBridge.removeTask(taskRow.taskId) }
                    }
                }
                Label {
                    anchors.centerIn: parent
                    visible: root.modelBridge.count === 0
                    text: "把当前问题的排查步骤写进来"
                    color: "#70767f"
                    font.pixelSize: 12 * root.fontZoom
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

            Label { text: "速记"; color: "#70767f"; font.pixelSize: 11 * root.fontZoom }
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
                        font.pixelSize: 11 * root.fontZoom
                        palette.button: root.panel
                        palette.buttonText: root.accent
                        onClicked: {
                            if (modelData === "复制全部") root.modelBridge.copyAll()
                            else if (modelData === "清空已完成") root.modelBridge.clearDone()
                            else root.modelBridge.clearAll()
                        }
                    }
                }
                Label { text: "Ctrl +/- 字号"; color: "#70767f"; font.pixelSize: 10 * root.fontZoom }
            }
        }

        Item {
            visible: !root.collapsed && root.activeTab === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 30
                anchors.rightMargin: 26
                anchors.topMargin: 12
                anchors.bottomMargin: 18
                spacing: 7
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "快捷命令 · 标签|指令"; color: "#70767f"; font.pixelSize: 11 * root.fontZoom; Layout.fillWidth: true }
                    Label { text: "Enter 收藏 · Shift+Enter 换行 · ▶ 复制指令"; color: "#70767f"; font.pixelSize: 10 * root.fontZoom }
                }
                ListView {
                    id: commandList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    model: root.quickCommands
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    delegate: Rectangle {
                        id: commandRow
                        required property string commandId
                        required property string label
                        required property string commandText
                        required property int uses
                        property bool editingText: false
                        property bool editingLabel: false
                        width: commandList.width
                        height: Math.max(58, commandBody.implicitHeight + 38)
                        color: mouse.containsMouse ? "#2b2f35" : "transparent"
                        radius: 2
                        RowLayout {
                            id: commandBody
                            anchors.fill: parent
                            anchors.margins: 4
                            spacing: 7
                            ToolButton {
                                text: "▶"
                                palette.buttonText: root.accent
                                onClicked: root.quickCommands.useCommand(commandRow.commandId)
                                ToolTip.visible: hovered
                                ToolTip.text: "复制指令到剪贴板"
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                Label {
                                    visible: !commandRow.editingLabel
                                    text: commandRow.label
                                    color: "#e8eaed"
                                    font.pixelSize: 13 * root.fontZoom
                                    elide: Text.ElideRight
                                    TapHandler { onDoubleTapped: { root.quickCommands.setEditing(true); labelEdit.text = commandRow.label; commandRow.editingLabel = true; labelEdit.forceActiveFocus(); labelEdit.selectAll() } }
                                }
                                TextField {
                                    id: labelEdit
                                    visible: commandRow.editingLabel
                                    Layout.fillWidth: true
                                    text: commandRow.label
                                    onAccepted: { const value = text; commandRow.editingLabel = false; root.quickCommands.setEditing(false); root.quickCommands.updateCommandLabel(commandRow.commandId, value) }
                                    Keys.onEscapePressed: { commandRow.editingLabel = false; root.quickCommands.setEditing(false) }
                                }
                                Label {
                                    visible: !commandRow.editingText
                                    Layout.fillWidth: true
                                    text: commandRow.commandText.replace(/\n/g, " ")
                                    color: "#a9b1bb"
                                    font.pixelSize: 11 * root.fontZoom
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    TapHandler { onDoubleTapped: { root.quickCommands.setEditing(true); commandEdit.text = commandRow.commandText; commandRow.editingText = true; commandEdit.forceActiveFocus(); commandEdit.selectAll() } }
                                }
                                TextArea {
                                    id: commandEdit
                                    visible: commandRow.editingText
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 72
                                    text: commandRow.commandText
                                    wrapMode: TextEdit.Wrap
                                    Keys.onReturnPressed: (event) => { const value = text; commandRow.editingText = false; root.quickCommands.setEditing(false); root.quickCommands.updateCommandText(commandRow.commandId, value); event.accepted = true }
                                    Keys.onEscapePressed: { commandRow.editingText = false; root.quickCommands.setEditing(false) }
                                }
                            }
                            Label { text: "×" + commandRow.uses; color: "#70767f"; font.pixelSize: 10 * root.fontZoom }
                            ToolButton {
                                text: "×"
                                palette.buttonText: "#70767f"
                                onClicked: root.quickCommands.removeCommand(commandRow.commandId)
                                ToolTip.visible: hovered
                                ToolTip.text: "删除收藏"
                            }
                        }
                        MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; z: -1 }
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: root.quickCommands.count === 0
                        text: "格式：标签|指令（指令可多行）。点击 ▶ 复制到剪贴板"
                        color: "#70767f"
                        wrapMode: Text.Wrap
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    TextArea {
                        id: newCommand
                        Layout.fillWidth: true
                        Layout.preferredHeight: 78
                        placeholderText: "标签|指令内容（Shift+Enter 换行）"
                        wrapMode: TextEdit.Wrap
                        background: Rectangle { color: "#1a1c20"; border.color: "#363b43"; radius: 2 }
                        Keys.onPressed: function(event) {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                root.addQuickCommand()
                                event.accepted = true
                            }
                        }
                    }
                    ToolButton {
                        text: "+"
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 78
                        palette.button: root.panel
                        palette.buttonText: root.accent
                        onClicked: root.addQuickCommand()
                        ToolTip.visible: hovered
                        ToolTip.text: "收藏快捷命令"
                    }
                }
            }
        }
    }

    Canvas {
        id: chromeCanvas
        anchors.fill: parent
        z: 1
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.lineWidth = 5
            ctx.lineCap = "round"
            ctx.strokeStyle = root.doingLevel === 1 ? "#34453a" : root.doingLevel === 2 ? "#444837" : root.doingLevel === 3 ? "#493b38" : "#44394f"
            ctx.beginPath()
            ctx.moveTo(158, 48)
            ctx.lineTo(28, 48)
            ctx.bezierCurveTo(15, 48, 15, 48, 15, 62)
            ctx.lineTo(15, height - 16)
            ctx.stroke()
            ctx.fillStyle = ctx.strokeStyle
            ctx.beginPath()
            ctx.moveTo(15, height - 16)
            ctx.lineTo(2, height - 4)
            ctx.lineTo(28, height - 4)
            ctx.closePath()
            ctx.fill()
            if (!root.collapsed) {
                ctx.fillStyle = "#1a1c20"
                ctx.strokeStyle = "#526657"
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.roundRect(38, 60, 118, 37, 8)
                ctx.fill()
                ctx.stroke()
                const lamps = ["#40bf59", "#dfc044", "#e36d53"]
                const dimLamps = ["#35503b", "#554b2d", "#583730"]
                for (let i = 0; i < 3; ++i) {
                    const x = 57 + i * 37
                    ctx.fillStyle = "#22252a"
                    ctx.beginPath(); ctx.arc(x, 78, 13, 0, Math.PI * 2); ctx.fill()
                    ctx.strokeStyle = "#526657"
                    ctx.stroke()
                    ctx.fillStyle = ((i === 0 && root.doingLevel === 1) || (i === 1 && root.doingLevel === 2) || (i === 2 && root.doingLevel >= 3)) ? lamps[i] : dimLamps[i]
                    ctx.beginPath(); ctx.arc(x, 78, 10, 0, Math.PI * 2); ctx.fill()
                    if ((i === 0 && root.doingLevel === 1) || (i === 1 && root.doingLevel === 2) || (i === 2 && root.doingLevel >= 3)) {
                        ctx.fillStyle = i === 0 ? "#a4f1ae" : i === 1 ? "#fff0a5" : "#ffc0a0"
                        ctx.beginPath(); ctx.arc(x, 78, 5, 0, Math.PI * 2); ctx.fill()
                    }
                }
            }
        }
        Connections {
            target: root
            function onDoingLevelChanged() { chromeCanvas.requestPaint() }
            function onCollapsedChanged() { chromeCanvas.requestPaint() }
            function onHeightChanged() { chromeCanvas.requestPaint() }
        }
    }

    MouseArea {
        visible: !root.collapsed
        z: 3
        width: 8
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.bottom: bottomResize.top
        cursorShape: Qt.SizeHorCursor
        onPressed: root.startSystemResize(Qt.RightEdge)
    }
    MouseArea {
        id: bottomResize
        visible: !root.collapsed
        z: 3
        height: 8
        anchors.left: parent.left
        anchors.right: cornerResize.left
        anchors.bottom: parent.bottom
        cursorShape: Qt.SizeVerCursor
        onPressed: root.startSystemResize(Qt.BottomEdge)
    }
    MouseArea {
        id: cornerResize
        visible: !root.collapsed
        z: 4
        width: 12
        height: 12
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        cursorShape: Qt.SizeFDiagCursor
        onPressed: root.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
        Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 8
            height: 8
            color: "transparent"
            border.color: "#70767f"
            opacity: 0.45
        }
    }

    Timer { id: noteSave; interval: 300; onTriggered: root.modelBridge.setNotes(notesField.text) }
    Shortcut { sequence: "Escape"; onActivated: root.collapsed = !root.collapsed }
    Shortcut { sequence: "Ctrl++"; onActivated: root.setZoom(root.fontZoom + 0.1) }
    Shortcut { sequence: "Ctrl+-"; onActivated: root.setZoom(root.fontZoom - 0.1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: root.setZoom(1.0) }
    Dialog {
        id: subtaskDialog
        property string parentId: ""
        title: "添加二级待办"
        standardButtons: Dialog.Ok | Dialog.Cancel
        modal: true
        anchors.centerIn: parent
        width: Math.min(360, root.width - 48)
        contentItem: TextField {
            id: subtaskText
            placeholderText: "输入子任务"
            onAccepted: subtaskDialog.accept()
        }
        onOpened: { subtaskText.clear(); subtaskText.forceActiveFocus() }
        onAccepted: root.modelBridge.addSubtask(parentId, subtaskText.text)
    }
    function addQuickCommand() {
        const raw = newCommand.text.trim()
        if (!raw) return
        const split = raw.indexOf("|")
        const label = split >= 0 ? raw.slice(0, split).trim() : raw.split("\n")[0].slice(0, 18)
        const body = split >= 0 ? raw.slice(split + 1).trim() : raw
        if (!body) return
        root.quickCommands.addCommand(label, body)
        newCommand.clear()
    }
    Component.onCompleted: { contentItem.forceActiveFocus(); updateSkin() }
}
