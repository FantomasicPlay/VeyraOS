import QtQuick
import QtQuick.Controls
Rectangle {
    id: tile
    property string label
    property string iconName
    property bool caption: false
    signal clicked()
    signal alternate(int button)
    property bool taskButton: false
    readonly property bool hovered: mouse.containsMouse
    width: 46; height: 46; radius: 6
    color: mouse.pressed ? "#35ffffff" : mouse.containsMouse ? "#1fffffff" : "transparent"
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
        textFormat: Text.PlainText; text: tile.label; color: "white"; font.pixelSize: 13
    }
    MouseArea {
        id: mouse; anchors.fill: parent; hoverEnabled: true
        acceptedButtons: tile.taskButton ? (Qt.LeftButton | Qt.MiddleButton | Qt.RightButton) : Qt.LeftButton
        onClicked: event => {
            if (event.button === Qt.LeftButton) tile.clicked()
            else tile.alternate(event.button)
        }
        cursorShape: Qt.PointingHandCursor
    }
}
