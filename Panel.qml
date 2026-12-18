import QtQuick
Glass {
    id: bar
    property string clock
    property string power
    Timer {
        interval: 10000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: { bar.clock=Qt.formatTime(new Date(),"HH:mm"); bar.power=backend.battery() }
    }
    Row {
        anchors.centerIn: parent; spacing: 5
        Tile {
            label: "Veyra"; onClicked: backend.toggle()
            Canvas {
                anchors.centerIn: parent; width: 40; height: 34
                onPaint: {
                    var c=getContext("2d"), g=c.createLinearGradient(2,30,38,2)
                    g.addColorStop(0,"#39ffe9"); g.addColorStop(0.54,"#57aaff"); g.addColorStop(1,"#e8a7ff")
                    c.fillStyle=g; c.beginPath(); c.moveTo(1,33)
                    c.bezierCurveTo(8,3,28,14,39,1)
                    c.bezierCurveTo(32,23,13,13,1,33); c.fill()
                    c.beginPath(); c.moveTo(4,33); c.bezierCurveTo(14,19,24,24,34,17)
                    c.bezierCurveTo(26,31,16,24,4,33); c.fill()
                }
            }
        }
        Tile {
            label: "Поиск"; onClicked: backend.toggle()
            Rectangle {
                anchors.centerIn: parent; width: 17; height: 17; radius: 9
                color: "transparent"; border.width: 2; border.color: "white"
                Rectangle { x: 13; y: 17; width: 9; height: 2; rotation: 45; color: "white" }
            }
        }
        Rectangle { width: 1; height: 30; y: 8; color: "#66bccaff" }
        Repeater {
            model: pinned
            Tile {
                required property var modelData
                label: modelData.name; iconName: modelData.icon
                onClicked: { let e=backend.launch(modelData.key); if(e) console.warn(e) }
            }
        }
    }
    Text {
        anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
        text: (bar.width>660 ? bar.power+"    " : "")+bar.clock
        color: "white"; font.pixelSize: 16
    }
}
