import QtQuick
import QtQuick.Controls
Rectangle {
    id: tile
    property string label
    property string iconName
    property bool caption: false
    signal clicked()
    width: 46; height: 46; radius: 13
    color: mouse.pressed ? "#557898ff" : mouse.containsMouse ? "#28bccaff" : "transparent"
    Behavior on color { ColorAnimation { duration: 130 } }
    Image {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: tile.caption ? -10 : 0
        width: tile.caption ? 40 : 32; height: width
        source: tile.iconName ? "image://theme/"+encodeURIComponent(tile.iconName) : ""
        fillMode: Image.PreserveAspectFit
        mipmap: true
    }
    Text {
        visible: tile.caption
        anchors { bottom: parent.bottom; bottomMargin: 5; horizontalCenter: parent.horizontalCenter }
        width: parent.width-6; elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        text: tile.label; color: "white"; font.pixelSize: 13
    }
    MouseArea {
        id: mouse; anchors.fill: parent; hoverEnabled: true
        onClicked: tile.clicked()
        cursorShape: Qt.PointingHandCursor
    }
}
