pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: frame

    property var windowRoot
    property int doingLevel: 1
    property bool darkAppearance: true
    property bool collapsed: false

    Canvas {
        id: chromeCanvas
        anchors.fill: parent
        z: 1
        enabled: false
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.lineWidth = 5
            ctx.lineCap = "round"
            ctx.strokeStyle = frame.darkAppearance ? "#748078" : "#8b9690"
            ctx.beginPath()
            ctx.moveTo(158, 48)
            ctx.lineTo(28, 48)
            ctx.bezierCurveTo(15, 48, 15, 48, 15, 62)
            ctx.lineTo(15, height - 16)
            ctx.stroke()
            ctx.lineWidth = 4
            ctx.beginPath()
            ctx.moveTo(97, 48)
            ctx.lineTo(97, 60)
            ctx.stroke()
            ctx.fillStyle = ctx.strokeStyle
            ctx.beginPath()
            ctx.moveTo(15, height - 16)
            ctx.lineTo(2, height - 4)
            ctx.lineTo(28, height - 4)
            ctx.closePath()
            ctx.fill()
        }
        Connections {
            target: frame
            function onDoingLevelChanged() { chromeCanvas.requestPaint() }
            function onDarkAppearanceChanged() { chromeCanvas.requestPaint() }
            function onCollapsedChanged() { chromeCanvas.requestPaint() }
            function onHeightChanged() { chromeCanvas.requestPaint() }
        }
    }

    MouseArea {
        visible: !frame.collapsed
        z: 3
        width: 8
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.bottom: bottomResize.top
        cursorShape: Qt.SizeHorCursor
        onPressed: frame.windowRoot.startSystemResize(Qt.RightEdge)
    }
    MouseArea {
        id: bottomResize
        visible: !frame.collapsed
        z: 3
        height: 8
        anchors.left: parent.left
        anchors.right: cornerResize.left
        anchors.bottom: parent.bottom
        cursorShape: Qt.SizeVerCursor
        onPressed: frame.windowRoot.startSystemResize(Qt.BottomEdge)
    }
    MouseArea {
        id: cornerResize
        visible: !frame.collapsed
        z: 4
        width: 12
        height: 12
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        cursorShape: Qt.SizeFDiagCursor
        onPressed: frame.windowRoot.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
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
}
