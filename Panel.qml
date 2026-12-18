import QtQuick
Glass {
    id: bar
    property string clock
    Timer {
        interval: 1000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: { bar.clock=Qt.formatTime(new Date(),"HH:mm") }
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
            width: Math.min(count * 51, Math.max(51, bar.width - 2*(tray.width + powerButton.width + 4) - 185))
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
    Rectangle {
        id: tray
        anchors { right: powerButton.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: statusRow.width + 24; height: 44; radius: 8
        color: hit.pressed ? "#45538bd0" : hit.containsMouse ? "#267c9bcc" : "transparent"
        Behavior on color { ColorAnimation { duration: 130 } }
        Row {
            id: statusRow
            anchors.centerIn: parent; spacing: 12
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: tasks.layoutCode; visible: bar.width>640
                color: "#deebff"; font.pixelSize: 13; font.weight: Font.DemiBold
            }
            StatusIcon {
                kind: "wifi"; value: systemInfo.strength
                off: systemInfo.radio!==1; visible: bar.width>535
            }
            StatusIcon {
                kind: "audio"; value: systemInfo.volume
                off: systemInfo.muted; visible: bar.width>535
                ink: value<0 ? "#889abc" : "#eef6ff"
            }
            Row {
                spacing: 5; visible: systemInfo.charge>=0 && bar.width>440
                StatusIcon {
                    kind: "battery"; value: systemInfo.charge
                    charging: systemInfo.powerState==="Charging"
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: systemInfo.charge+"%"; color: "white"; font.pixelSize: 14
                    visible: bar.width>780
                }
            }
            Rectangle {
                height: 20; width: 1; color: "#54a3b8df"
                anchors.verticalCenter: parent.verticalCenter; visible: bar.width>640
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                id: clockText; text: bar.clock; color: "white"; font.pixelSize: 16
            }
        }
        MouseArea {
            id: hit; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: event => {
                if(event.button===Qt.MiddleButton) systemInfo.mute()
                else if(event.x >= clockText.mapToItem(hit,0,0).x-8) backend.calendar()
                else backend.toggleQuick()
            }
            onWheel: event => {
                if(systemInfo.volume>=0 && event.angleDelta.y)
                    systemInfo.setVolume(systemInfo.volume + 3*Math.sign(event.angleDelta.y))
            }
        }
    }
    Rectangle {
        id: powerButton
        anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
        width: 40; height: 44; radius: 8
        color: powerHit.pressed ? "#45538bd0" : powerHit.containsMouse ? "#267c9bcc" : "transparent"
        Accessible.role: Accessible.Button
        Accessible.name: "Питание"
        Accessible.onPressAction: backend.togglePower()
        StatusIcon {
            anchors.centerIn: parent
            kind: "power"
        }
        MouseArea {
            id: powerHit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: backend.togglePower()
        }
    }
}
