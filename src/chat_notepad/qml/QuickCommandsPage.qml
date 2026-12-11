pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page

    property var quickCommands
    property real fontZoom: 1.15
    property color accent: "#48c661"
    property color panel: "#2a352d"
    property color mutedText: "#70767f"
    property color primaryText: "#e8eaed"
    property color secondaryText: "#a9b1bb"
    property color borderColor: "#363b43"
    property color inputColor: "#1a1c20"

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
            Label {
                text: "快捷命令 · 标签|指令"
                color: page.mutedText
                font.pixelSize: 11 * page.fontZoom
                Layout.fillWidth: true
            }
            Label {
                text: "Enter 收藏 · Shift+Enter 换行 · ▶ 复制指令"
                color: page.mutedText
                font.pixelSize: 10 * page.fontZoom
            }
        }
        ListView {
            id: commandList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: page.quickCommands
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
                color: mouse.containsMouse ? page.panel : "transparent"
                radius: 2

                RowLayout {
                    id: commandBody
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 7

                    ToolButton {
                        text: "▶"
                        palette.buttonText: page.accent
                        font.pixelSize: 18 * page.fontZoom
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        padding: 0
                        background: Rectangle {
                            color: parent.hovered ? page.panel : "transparent"
                            radius: 2
                        }
                        onClicked: page.quickCommands.useCommand(commandRow.commandId)
                        ToolTip.visible: hovered
                        ToolTip.text: "复制指令到剪贴板"
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            visible: !commandRow.editingLabel
                            text: commandRow.label
                            color: page.primaryText
                            font.pixelSize: 13 * page.fontZoom
                            elide: Text.ElideRight
                            TapHandler {
                                onDoubleTapped: {
                                    page.quickCommands.setEditing(true)
                                    labelEdit.text = commandRow.label
                                    commandRow.editingLabel = true
                                    labelEdit.forceActiveFocus()
                                    labelEdit.selectAll()
                                }
                            }
                        }
                        TextField {
                            id: labelEdit
                            visible: commandRow.editingLabel
                            Layout.fillWidth: true
                            text: commandRow.label
                            color: page.primaryText
                            background: Rectangle { color: page.inputColor; border.color: page.borderColor; radius: 6 }
                            onAccepted: {
                                const value = text
                                commandRow.editingLabel = false
                                page.quickCommands.setEditing(false)
                                page.quickCommands.updateCommandLabel(commandRow.commandId, value)
                            }
                            Keys.onEscapePressed: {
                                commandRow.editingLabel = false
                                page.quickCommands.setEditing(false)
                            }
                        }
                        Label {
                            visible: !commandRow.editingText
                            Layout.fillWidth: true
                            text: commandRow.commandText.replace(/\n/g, " ")
                            color: page.secondaryText
                            font.pixelSize: 11 * page.fontZoom
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            TapHandler {
                                onDoubleTapped: {
                                    page.quickCommands.setEditing(true)
                                    commandEdit.text = commandRow.commandText
                                    commandRow.editingText = true
                                    commandEdit.forceActiveFocus()
                                    commandEdit.selectAll()
                                }
                            }
                        }
                        TextArea {
                            id: commandEdit
                            visible: commandRow.editingText
                            Layout.fillWidth: true
                            Layout.preferredHeight: 72
                            text: commandRow.commandText
                            wrapMode: TextEdit.Wrap
                            color: page.primaryText
                            background: Rectangle { color: page.inputColor; border.color: page.borderColor; radius: 6 }
                            Keys.onReturnPressed: (event) => {
                                const value = text
                                commandRow.editingText = false
                                page.quickCommands.setEditing(false)
                                page.quickCommands.updateCommandText(commandRow.commandId, value)
                                event.accepted = true
                            }
                            Keys.onEscapePressed: {
                                commandRow.editingText = false
                                page.quickCommands.setEditing(false)
                            }
                        }
                    }
                    Label { text: "×" + commandRow.uses; color: page.mutedText; font.pixelSize: 10 * page.fontZoom }
                    ToolButton {
                        text: "×"
                        palette.buttonText: page.mutedText
                        font.pixelSize: 16 * page.fontZoom
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 30
                        padding: 0
                        background: Rectangle {
                            color: parent.hovered ? page.panel : "transparent"
                            radius: 2
                        }
                        onClicked: page.quickCommands.removeCommand(commandRow.commandId)
                        ToolTip.visible: hovered
                        ToolTip.text: "删除收藏"
                    }
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; z: -1 }
            }
            Label {
                anchors.centerIn: parent
                visible: page.quickCommands.count === 0
                text: "格式：标签|指令（指令可多行）。点击 ▶ 复制到剪贴板"
                color: page.mutedText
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
                color: page.primaryText
                background: Rectangle { color: page.inputColor; border.color: page.borderColor; radius: 6 }
                Keys.onPressed: function(event) {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        page.addQuickCommand()
                        event.accepted = true
                    }
                }
            }
            ToolButton {
                text: "+"
                Layout.preferredWidth: 36
                Layout.preferredHeight: 78
                palette.button: page.panel
                palette.buttonText: page.accent
                onClicked: page.addQuickCommand()
                ToolTip.visible: hovered
                ToolTip.text: "收藏快捷命令"
            }
        }
    }

    function addQuickCommand() {
        const raw = newCommand.text.trim()
        if (!raw) return
        const split = raw.indexOf("|")
        const label = split >= 0 ? raw.slice(0, split).trim() : raw.split("\n")[0].slice(0, 18)
        const body = split >= 0 ? raw.slice(split + 1).trim() : raw
        if (!body) return
        quickCommands.addCommand(label, body)
        newCommand.clear()
    }
}
