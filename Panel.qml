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
        ListView {
            id: strip
            width: Math.min(count * 51, Math.max(51, bar.width - 420))
            height: 46
            orientation: ListView.Horizontal
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: tasks.groups.length
            WheelHandler {
                onWheel: event => strip.contentX = Math.max(0, Math.min(strip.contentWidth-strip.width,
                    strip.contentX - Math.sign(event.angleDelta.y) * 51))
            }
            delegate: Item {
                required property int index
                width: 51; height: 46
                property var entry: tasks.groups[index] || ({rows:[]})
                function open(context) {
                    tasks.showGroup(entry.group, context, Math.round(button.mapToItem(bar,23,0).x))
                }
                function launchApp() {
                    if(entry.key) {
                        let error=backend.launch(entry.key)
                        if(error) console.warn(error)
                    }
                }
                Timer {
                    id: showTimer; interval: 360
                    onTriggered: if(button.hovered && entry.rows.length) open(false)
                }
                Tile {
                    id: button
                    taskButton: true
                    label: entry.name || ""
                    iconName: entry.icon || "application-x-executable"
                    onHoveredChanged: {
                        if(hovered) showTimer.restart()
                        else { showTimer.stop(); tasks.leave() }
                    }
                    onClicked: {
                        showTimer.stop()
                        tasks.hide()
                        if(entry.rows.length) tasks.act(entry.recent,"toggle")
                        else launchApp()
                    }
                    onAlternate: mouseButton => {
                        showTimer.stop()
                        if(mouseButton === Qt.RightButton) open(true)
                        else { tasks.hide(); if(entry.key) backend.newWindow(entry.key) }
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        width: entry.active ? 23 : (entry.rows.length>1 ? 11 : 5)
                        height: 4; radius: 2
                        visible: entry.rows.length>0
                        color: entry.active ? "#49dbff" : "#b9c9e6"
                        Behavior on width { NumberAnimation { duration: 130 } }
                    }
                }
            }
        }
    }
    Text {
        anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
        text: (bar.width>660 ? bar.power+"    " : "")+bar.clock
        color: "white"; font.pixelSize: 16
    }
}
