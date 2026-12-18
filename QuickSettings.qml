import QtQuick
import QtQuick.Controls

Item {
    id: root
    readonly property bool connected: systemInfo.strength>=0
    readonly property bool online: systemInfo.radio===1
    readonly property bool hasAudio: systemInfo.volume>=0
    readonly property bool charging: systemInfo.powerState==="Charging"
    readonly property string batteryText: systemInfo.charge<0 ? "Нет данных" :
        systemInfo.powerState==="Full" ? "Заряжено" :
        charging ? "Заряжается" :
        systemInfo.powerState==="Discharging" ? "От батареи" : "Питание"
    Shortcut { sequence: "Escape"; onActivated: backend.toggleQuick() }
    MouseArea { anchors.fill: parent; onClicked: backend.toggleQuick() }
    component Caption: Text {
        color: "#eff5ff"; font.pixelSize: 14
        elide: Text.ElideRight; textFormat: Text.PlainText
    }
    component ControlButton: Rectangle {
        id: control
        property bool selected: false
        property string hint: ""
        signal invoked()
        radius: 9
        opacity: enabled ? 1 : 0.60
        color: selected ? (pointer.containsMouse ? "#245778" : "#1d455f") :
               (pointer.containsMouse ? "#344765" : "#253452")
        border.color: selected ? "#6571dcff" : "#263e6389"
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea {
            id: pointer; anchors.fill: parent; hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.invoked()
        }
        ToolTip.visible: pointer.containsMouse && hint.length>0
        ToolTip.text: hint
        ToolTip.delay: 650
    }
    Glass {
        id: card
        width: Math.min(382,root.width-24); height: 322
        radius: 13
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 12; bottomMargin: 80 }
        MouseArea { anchors.fill: parent }
        Caption {
            x: 20; y: 17; text: "Быстрые настройки"
            font.pixelSize: 18; font.weight: Font.DemiBold
        }
        ControlButton {
            anchors.right: parent.right; anchors.rightMargin: 16
            y: 12; width: 32; height: 32
            onInvoked: backend.toggleQuick()
            Caption { anchors.centerIn: parent; text: "×"; font.pixelSize: 22 }
        }
        ControlButton {
            x: 16; y: 58; width: card.width-88; height: 66
            selected: root.online
            enabled: systemInfo.radio>=0 && !systemInfo.wifiBusy
            hint: root.online ? "Выключить Wi-Fi" : "Включить Wi-Fi"
            onInvoked: systemInfo.toggleWifi()
            StatusIcon {
                x: 13; anchors.verticalCenter: parent.verticalCenter
                kind: "wifi"; value: systemInfo.strength; off: !root.online
                ink: root.online ? "#73dffd" : "#bdcde8"; width: 27; height: 27
            }
            Caption {
                x: 52; y: 11; width: parent.width-64
                font.weight: Font.DemiBold
                text: systemInfo.wifiBusy ? "Переключение…" :
                      systemInfo.radio<0 ? "Wi-Fi недоступен" :
                      root.online ? "Wi-Fi включён" : "Wi-Fi выключен"
            }
            Caption {
                x: 52; y: 34; width: parent.width-64
                color: "#c5d6ef"; font.pixelSize: 13
                text: root.connected ? systemInfo.ssid + "  ·  "+systemInfo.strength+"%" :
                      root.online ? "Нет подключения" : "Беспроводная сеть"
            }
        }
        ControlButton {
            x: card.width-66; y: 58; width: 50; height: 66
            hint: "Выбрать сеть в nmtui"
            onInvoked: { if(systemInfo.networks()) backend.toggleQuick() }
            Caption { anchors.centerIn: parent; font.pixelSize: 25; text: "›" }
        }
        ControlButton {
            x: 16; y: 145; height: 42; width: 42
            selected: root.hasAudio && !systemInfo.muted
            enabled: root.hasAudio
            hint: systemInfo.muted ? "Включить звук" : "Выключить звук"
            onInvoked: systemInfo.mute()
            StatusIcon {
                anchors.centerIn: parent; kind: "audio"
                value: systemInfo.volume; off: systemInfo.muted
            }
        }
        Caption {
            x: 73; y: 141; font.pixelSize: 13
            text: !root.hasAudio ? "Нет звука · проверь wpctl" :
                  systemInfo.muted ? "Звук выключен" : "Громкость"
        }
        Caption {
            y: 140; anchors.right: parent.right; anchors.rightMargin: 20
            visible: root.hasAudio
            text: (gain.pressed ? Math.round(gain.value) : systemInfo.volume)+"%"
        }
        Slider {
            id: gain
            x: 66; y: 160; width: card.width-81; height: 34
            from: 0; to: 100; stepSize: 1
            enabled: root.hasAudio
            value: Math.max(0,systemInfo.volume)
            onMoved: systemInfo.setVolume(Math.round(value))
            background: Rectangle {
                x: gain.leftPadding; y: (gain.height-height)/2
                width: gain.availableWidth; height: 5; radius: 2.5
                color: "#405170"
                Rectangle {
                    width: parent.width*gain.visualPosition; height: parent.height
                    radius: 2.5; color: systemInfo.muted ? "#8f9db6" : "#5ddcff"
                }
            }
            handle: Rectangle {
                x: gain.leftPadding + gain.visualPosition*(gain.availableWidth-width)
                y: (gain.height-height)/2; width: 16; height: 16; radius: 8
                color: gain.pressed ? "#69eaff" : "#eff9ff"
            }
        }
        Rectangle { x: 16; y: 207; width: parent.width-32; height: 1; color: "#385a729a" }
        StatusIcon { x: 18; y: 223; kind: "keyboard"; ink: "#a9c5e8" }
        Caption { x: 50; y: 225; text: "Раскладка" }
        Caption { y: 225; anchors.right: parent.right; anchors.rightMargin: 20; text: tasks.layoutCode }
        StatusIcon {
            x: 18; y: 256; kind: "battery"; charging: root.charging
            value: Math.max(0,systemInfo.charge); ink: "#a9c5e8"
        }
        Caption { x: 50; y: 258; text: root.batteryText }
        Caption {
            y: 258; anchors.right: parent.right; anchors.rightMargin: 20
            text: systemInfo.charge<0 ? "—" : systemInfo.charge+"%"
        }
        Caption {
            x: 18; y: 289; width: parent.width-36; font.pixelSize: 12
            color: systemInfo.notice ? "#ffb9b1" : "#a9bcdb"
            text: systemInfo.notice || "Veyra  0.4"
        }
    }
}
