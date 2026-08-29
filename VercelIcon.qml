import QtQuick

Item {
  id: root
  property real iconSize: 16
  property color color: "white"
  property color badgeColor: "#ef4444"
  property bool warning: false
  // Paints the mark itself in badgeColor instead of hanging a dot off it.
  property bool highlight: false
  property bool crossed: false
  property bool busy: false
  property real busyOpacity: 1

  readonly property color paintColor: highlight ? badgeColor : color

  implicitWidth: iconSize
  implicitHeight: iconSize
  opacity: crossed ? 0.45 : busyOpacity
  onPaintColorChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.centerIn: parent
    width: root.iconSize
    height: root.iconSize
    onPaint: {
      var context = getContext("2d")
      context.reset()
      context.fillStyle = root.paintColor
      context.beginPath()
      context.moveTo(width / 2, height * 0.08)
      context.lineTo(width * 0.96, height * 0.9)
      context.lineTo(width * 0.04, height * 0.9)
      context.closePath()
      context.fill()
    }
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
  }

  Rectangle {
    visible: root.warning
    width: Math.max(4, root.iconSize * 0.32)
    height: width
    radius: width / 2
    color: root.badgeColor
    anchors.right: parent.right
    anchors.top: parent.top
    border.width: 1
    border.color: root.color
  }

  SequentialAnimation {
    running: root.busy && !root.crossed
    loops: Animation.Infinite
    onStopped: root.busyOpacity = 1
    NumberAnimation { target: root; property: "busyOpacity"; to: 0.38; duration: 450; easing.type: Easing.InOutQuad }
    NumberAnimation { target: root; property: "busyOpacity"; to: 1; duration: 450; easing.type: Easing.InOutQuad }
  }
}
