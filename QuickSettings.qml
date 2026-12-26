import "Labels.js" as Labels
import QtQuick
import QtQuick.Controls

Item {
    id: root
    readonly property var labels: Labels.catalog(panelPrefs.values.english)
    property string page: "main"
    onPageChanged: {
        prefError=false
        if (page === "alerts") feed.open(false)
        else feed.clear()
    }
    property bool fromMenu: false
    property bool prefError: false
    property string pending: ""
    property string actionTitle: ""
    property date month: new Date()
    readonly property bool connected: systemInfo.strength>=0
    readonly property bool online: systemInfo.radio===1
    readonly property bool hasAudio: systemInfo.volume>=0
    readonly property bool charging: systemInfo.powerState==="Charging"
    readonly property string batteryText: systemInfo.charge<0 ? root.labels.noData :
        systemInfo.powerState==="Full" ? root.labels.full :
        charging ? root.labels.charging :
        systemInfo.powerState==="Discharging" ? root.labels.onBattery : root.labels.power
    function details(pageName) {
        devices.open(pageName)
        root.page = "devices"
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (root.page === "panel" || root.page === "about") root.page="main"
            else if (root.page === "alerts") root.page = "calendar"
            else if (root.page === "devices") devices.goBack()
            else if (root.page === "power") backend.backFromPower()
            else backend.closeQuick()
        }
    }
    MouseArea { anchors.fill: parent; onClicked: backend.closeQuick() }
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
        color: selected ? (pointer.containsMouse ? "#805d6790" : "#6655648a") :
               (pointer.containsMouse ? "#1fffffff" : "#0effffff")
        border.color: selected ? "#65ffffff" : "#1affffff"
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
        animateOpening: true
        width: Math.min(382,root.width-24); height: 454
        transformOrigin: Item.Bottom
        scale: Math.min(1, Math.max(0.1, (root.height-90)/height))
        radius: 13
        x: root.fromMenu ? Math.round((root.width-width)/2) : root.width-width-12
        anchors { bottom: parent.bottom; bottomMargin: 80 }
        MouseArea { anchors.fill: parent }
        Caption {
            x: devices.visible || alerts.visible || prefs.visible || about.visible ? 60 : 20; y: 17; width: parent.width-x-52
            text: about.visible ? root.labels.about : prefs.visible ? root.labels.panel : alerts.visible ? root.labels.notifications : devices.visible ? devices.title : root.page==="calendar" ? root.labels.calendar : root.page==="power" ? root.labels.power : root.labels.quick
            font.pixelSize: 18; font.weight: Font.DemiBold
        }
        ControlButton {
            anchors.right: parent.right; anchors.rightMargin: 16
            y: 12; width: 32; height: 32
            onInvoked: backend.closeQuick()
            Caption { anchors.centerIn: parent; text: "×"; font.pixelSize: 22 }
        }
        ControlButton {
            visible: devices.visible || alerts.visible || prefs.visible || about.visible
            x: 16; y: 12; width: 32; height: 32
            hint: root.labels.back
            onInvoked: if (prefs.visible || about.visible) root.page="main"; else if (alerts.visible) root.page="calendar"; else devices.goBack()
            Caption { anchors.centerIn: parent; text: "‹"; font.pixelSize: 22 }
        }
        ControlButton {
            visible: root.page==="main"
            anchors.right: parent.right; anchors.rightMargin: 56
            y: 12; width: 32; height: 32
            hint: root.labels.panel
            onInvoked: root.page="panel"
            Rectangle {
                anchors.centerIn: parent; width: 18; height: 14; radius: 3
                color: "transparent"; border.color: "#eff5ff"
                Rectangle { x: 3; y: 9; width: 12; height: 2; color: "#eff5ff" }
            }
        }
        Column {
            id: prefs
            visible: root.page==="panel"
            x: 16; y: 62; width: card.width-32; spacing: 9
            Repeater {
                model: [
                    { key: "clock24", label: root.labels.clock24 },
                    { key: "seconds", label: root.labels.seconds },
                    { key: "battery", label: root.labels.battery },
                    { key: "layout", label: root.labels.layout }
                ]
                delegate: ControlButton {
                    id: option
                    required property var modelData
                    width: prefs.width; height: 40
                    selected: !!panelPrefs.values[modelData.key]
                    onInvoked: root.prefError=!panelPrefs.toggle(modelData.key)
                    Caption {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 14; width: parent.width-83; text: option.modelData.label
                    }
                    Rectangle {
                        x: parent.width-56; anchors.verticalCenter: parent.verticalCenter
                        width: 40; height: 22; radius: 11
                        color: option.selected ? "#bda4ff" : "#596378"
                        Rectangle {
                            x: option.selected ? 21 : 3; y: 3; radius: 8
                            width: 16; height: 16; color: option.selected ? "#261c40" : "#f1f5ff"
                        }
                    }
                }
            }
            Row {
                height: 40; width: prefs.width; spacing: 6
                Caption {
                    text: root.labels.language
                    leftPadding: 14; width: parent.width-136
                    anchors.verticalCenter: parent.verticalCenter
                }
                Repeater {
                    model: ["RU", "EN"]
                    delegate: ControlButton {
                        id: langButton
                        required property string modelData
                        width: 62; height: 40
                        selected: (modelData==="EN")===!!panelPrefs.values.english
                        hint: modelData==="EN" ? "English" : "Русский"
                        onInvoked: if(!selected) root.prefError=!panelPrefs.toggle("english")
                        Caption { anchors.centerIn: parent; text: langButton.modelData }
                    }
                }
            }
            Caption {
                width: parent.width; height: 48; wrapMode: Text.WordWrap
                font.pixelSize: 13; color: root.prefError ? "#ffbfba" : "#b9c9e6"
                text: root.prefError ? root.labels.prefsError :
                    root.labels.compact
            }
            ControlButton {
                width: parent.width; height: 42
                onInvoked: root.prefError=!panelPrefs.reset()
                Caption { anchors.centerIn: parent; text: root.labels.reset }
            }
        }
        Item {
            id: about
            visible: root.page==="about"
            x: 16; y: 58; width: card.width-32; height: 352
            readonly property int passed: systemInfo.checks.filter(row=>row.state==="ok").length
            Caption { text: "Orbita OS"; font.pixelSize: 21; font.weight: Font.DemiBold }
            Caption {
                anchors.right: parent.right; y: 7; color: "#bca9f9"
                visible: systemInfo.checks.length>0
                text: root.labels.checkResult+"  "+about.passed+" / "+systemInfo.checks.length
            }
            Caption {
                y: 34; width: parent.width; text: systemInfo.platformInfo
                font.pixelSize: 12; color: "#c5d6ef"
            }
            ListView {
                id: checksList
                y: 64; width: parent.width; height: 231; clip: true; spacing: 5
                model: systemInfo.checks
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: Rectangle {
                    id: result
                    required property var modelData
                    readonly property bool ok: modelData.state==="ok"
                    width: checksList.width-8; height: 38+(hintLine.text ? hintLine.implicitHeight+8 : 0)
                    radius: 8; color: "#12ffffff"
                    Caption {
                        x: 11; y: 10; width: verdict.x-16
                        text: Labels.message(root.labels,result.modelData.name)
                    }
                    Caption {
                        id: verdict
                        anchors.right: parent.right; anchors.rightMargin: 10; y: 11
                        font.pixelSize: 12; color: result.ok ? "#87e8cc" : "#ffd298"
                        text: result.ok ? "OK" : result.modelData.state==="missing" ? root.labels.checkMissing :
                            result.modelData.state==="timeout" ? root.labels.checkTimeout : root.labels.checkOff
                    }
                    Caption {
                        id: hintLine
                        x: 11; y: 34; width: parent.width-22; wrapMode: Text.Wrap
                        font.pixelSize: 12; color: "#c5d6ef"
                        text: Labels.message(root.labels,result.modelData.hint)
                    }
                }
            }
            Caption {
                visible: !checksList.count
                anchors.centerIn: parent; width: parent.width-24
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                color: systemInfo.checkError ? "#ffbfba" : "#c5d6ef"
                text: systemInfo.checking ? root.labels.runningChecks :
                      systemInfo.checkError ? root.labels.failedChecks : root.labels.checkHint
            }
            ControlButton {
                width: parent.width; y: 309; height: 43
                enabled: !systemInfo.checking
                onInvoked: { checksList.positionViewAtBeginning(); systemInfo.diagnose() }
                Caption { anchors.centerIn: parent; text: root.labels.runChecks }
            }
        }
        DevicePage {
            id: devices
            visible: root.page==="devices"
            x: 16; y: 60; width: card.width-32; height: 349
            onBack: root.page="main"
        }
        Item {
            anchors.fill: parent
            visible: root.page==="main"
        ControlButton {
            x: 16; y: 58; width: card.width-88; height: 66
            selected: root.online
            enabled: systemInfo.radio>=0 && !systemInfo.wifiBusy
            hint: root.online ? root.labels.wifiOff : root.labels.wifiOn
            onInvoked: {
                if (root.online) {
                    devices.askDisableWifi()
                    root.page="devices"
                } else systemInfo.setWifi(true)
            }
            StatusIcon {
                x: 13; anchors.verticalCenter: parent.verticalCenter
                kind: "wifi"; value: systemInfo.strength; off: !root.online
                ink: root.online ? "#e2ccff" : "#bdcde8"; width: 27; height: 27
            }
            Caption {
                x: 52; y: 11; width: parent.width-64
                font.weight: Font.DemiBold
                text: systemInfo.wifiBusy ? root.labels.switching :
                      systemInfo.radio<0 ? root.labels.noWifi :
                      root.online ? root.labels.wifiEnabled : root.labels.wifiDisabled
            }
            Caption {
                x: 52; y: 34; width: parent.width-64
                color: "#c5d6ef"; font.pixelSize: 13
                text: root.connected ? (systemInfo.ssid || root.labels.hiddenNetwork) + "  ·  "+systemInfo.strength+"%" :
                      root.online ? root.labels.offline : root.labels.wireless
            }
        }
        ControlButton {
            x: card.width-66; y: 58; width: 50; height: 66
            hint: root.labels.wifiNetworks
            onInvoked: root.details("wifi")
            Caption { anchors.centerIn: parent; font.pixelSize: 25; text: "›" }
        }
        ControlButton {
            x: 16; y: 145; height: 42; width: 42
            selected: root.hasAudio && !systemInfo.muted
            enabled: root.hasAudio
            hint: systemInfo.muted ? root.labels.unmute : root.labels.mute
            onInvoked: systemInfo.mute()
            StatusIcon {
                anchors.centerIn: parent; kind: "audio"
                value: systemInfo.volume; off: systemInfo.muted
            }
        }
        Caption {
            x: 73; y: 141; font.pixelSize: 13; width: card.width-200
            text: !root.hasAudio ? root.labels.noAudio :
                  systemInfo.muted ? root.labels.muted : root.labels.volume
        }
        Caption {
            y: 140; anchors.right: parent.right; anchors.rightMargin: 72
            visible: root.hasAudio
            text: (gain.pressed ? Math.round(gain.value) : systemInfo.volume)+"%"
        }
        ControlButton {
            x: card.width-58; y: 145; height: 42; width: 42
            enabled: systemInfo.microphone>=0 && !systemInfo.micBusy
            selected: systemInfo.microphone===1
            hint: systemInfo.microphone===1 ? root.labels.muteMic : root.labels.unmuteMic
            Accessible.name: hint
            onInvoked: systemInfo.toggleMic()
            StatusIcon {
                anchors.centerIn: parent; kind: "mic"
                off: systemInfo.microphone!==1
            }
        }
        Slider {
            id: gain
            x: 66; y: 160; width: card.width-133; height: 34
            from: 0; to: 100; stepSize: 1
            enabled: root.hasAudio
            value: Math.max(0,systemInfo.volume)
            onMoved: systemInfo.setVolume(Math.round(value))
            background: Rectangle {
                x: gain.leftPadding; y: (gain.height-height)/2
                width: gain.availableWidth; height: 5; radius: 2.5
                color: "#36ffffff"
                Rectangle {
                    width: parent.width*gain.visualPosition; height: parent.height
                    radius: 2.5; color: systemInfo.muted ? "#8f9db6" : "#c7a3ff"
                }
            }
            handle: Rectangle {
                x: gain.leftPadding + gain.visualPosition*(gain.availableWidth-width)
                y: (gain.height-height)/2; width: 16; height: 16; radius: 8
                color: gain.pressed ? "#dfc3ff" : "#eff9ff"
            }
        }
        Caption { x: 18; y: 207; text: root.labels.brightness; font.pixelSize: 13 }
        Caption {
            anchors.right: parent.right; anchors.rightMargin: 20; y: 207
            text: systemInfo.brightness<0 ? root.labels.unavailable : Math.round(lightSlider.value)+"%"
        }
        Slider {
            id: lightSlider
            x: 10; y: 226; width: card.width-20; height: 34
            from: 5; to: 100; stepSize: 1
            enabled: systemInfo.brightness>=0
            value: Math.max(5,systemInfo.brightness)
            onMoved: systemInfo.setBrightness(Math.round(value))
            background: Rectangle {
                x: lightSlider.leftPadding; y: (lightSlider.height-height)/2
                width: lightSlider.availableWidth; height: 5; radius: 3; color: "#36ffffff"
                Rectangle { width: parent.width*lightSlider.visualPosition; height: 5; radius: 3; color: "#d2b6ff" }
            }
            handle: Rectangle {
                x: lightSlider.leftPadding+lightSlider.visualPosition*(lightSlider.availableWidth-width)
                y: (lightSlider.height-height)/2; width: 16; height: 16; radius: 8; color: "#eff9ff"
            }
        }
        Rectangle { x: 16; y: 271; width: parent.width-32; height: 1; color: "#30ffffff" }
        StatusIcon { x: 18; y: 284; kind: "keyboard"; ink: "#d3c4ef" }
        Caption { x: 50; y: 286; text: root.labels.keyboard }
        Caption { y: 286; anchors.right: parent.right; anchors.rightMargin: 20; text: tasks.layoutCode }
        ControlButton {
            x: 16; y: 309; width: parent.width-32; height: 36
            hint: root.labels.profile
            onInvoked: root.details("profiles")
            StatusIcon {
            x: 9; y: 7; kind: "battery"; charging: root.charging
            value: Math.max(0,systemInfo.charge); ink: "#d3c4ef"
        }
        Caption { x: 40; y: 9; width: parent.width-125; text: systemInfo.charge<0 ? root.labels.profile : root.batteryText }
        Caption {
            y: 9; anchors.right: parent.right; anchors.rightMargin: 36
            text: systemInfo.charge<0 ? "" : systemInfo.charge+"%"
        }
        Caption { anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: "›"; font.pixelSize: 20 }
        }
        Row {
            x: 16; y: 355; spacing: 10
            ControlButton {
                width: (card.width-52)/3; height: 48
                Caption { anchors.centerIn: parent; width: parent.width-8; horizontalAlignment: Text.AlignHCenter; text: root.labels.sound }
                onInvoked: root.details("sound")
            }
            ControlButton {
                width: (card.width-52)/3; height: 48
                Caption { anchors.centerIn: parent; width: parent.width-8; horizontalAlignment: Text.AlignHCenter; text: "Bluetooth" }
                onInvoked: root.details("bluetooth")
            }
            ControlButton {
                width: (card.width-52)/3; height: 48
                Caption { anchors.centerIn: parent; width: parent.width-8; horizontalAlignment: Text.AlignHCenter; text: root.labels.power }
                onInvoked: { root.pending=""; systemInfo.checkPower(); root.page="power" }
            }
        }
        }
        Column {
            x: 16; y: 62; width: card.width-32; spacing: 10
            visible: root.page==="power"
            Repeater {
                model: [
                    { key: "suspend", label: root.labels.sleep },
                    { key: "reboot", label: root.labels.restart },
                    { key: "poweroff", label: root.labels.shutdown },
                    { key: "logout", label: root.labels.logout },
                    { key: "hibernate", label: root.labels.hibernate }
                ]
                delegate: ControlButton {
                    required property var modelData
                    width: parent.width; height: 40
                    readonly property bool available: systemInfo.allowedActions.indexOf(modelData.key)>=0
                    opacity: modelData.key==="hibernate" && !available ? 0 : enabled ? 1 : 0.6
                    enabled: available && !systemInfo.powerBusy
                    selected: root.pending===modelData.key
                    Caption { anchors.centerIn: parent; text: parent.modelData.label }
                    onInvoked: {
                        root.pending=modelData.key
                        root.actionTitle=modelData.label
                    }
                }
            }
            Caption { text: systemInfo.powerBusy ? root.labels.working : root.pending ? root.actionTitle+"?" : root.labels.choose; font.pixelSize: 16 }
            Row {
                spacing: 10
                ControlButton {
                    width: (card.width-42)/2; height: 46
                    Caption { anchors.centerIn: parent; text: root.labels.back }
                    onInvoked: backend.backFromPower()
                }
                ControlButton {
                    width: (card.width-42)/2; height: 46; enabled: !systemInfo.powerBusy && systemInfo.allowedActions.indexOf(root.pending)>=0
                    selected: true
                    Caption { anchors.centerIn: parent; text: root.labels.confirm }
                    onInvoked: { systemInfo.powerAction(root.pending); root.pending="" }
                }
            }
        }
        Item {
            anchors.fill: parent; visible: root.page==="calendar"
            readonly property int first: (new Date(root.month.getFullYear(),root.month.getMonth(),1).getDay()+6)%7
            readonly property int days: new Date(root.month.getFullYear(),root.month.getMonth()+1,0).getDate()
            id: cal
            Caption {
                anchors.horizontalCenter: parent.horizontalCenter; y: 64
                text: Qt.locale(panelPrefs.values.english ? "en_US" : "ru_RU").standaloneMonthName(root.month.getMonth())+" "+root.month.getFullYear()
                font.pixelSize: 17; font.capitalization: Font.Capitalize
            }
            Repeater {
                model: 2
                delegate: ControlButton {
                    required property int index
                    x: index===0 ? 16 : card.width-54; y: 56; width: 38; height: 36
                    Caption { anchors.centerIn: parent; text: parent.index===0 ? "‹" : "›"; font.pixelSize: 22 }
                    onInvoked: root.month=new Date(root.month.getFullYear(),root.month.getMonth()+(index===0?-1:1),1)
                }
            }
            Grid {
                x: 16; y: 102; columns: 7
                Repeater {
                    model: 49
                    delegate: Rectangle {
                        required property int index
                        readonly property int day: index-6-cal.first
                        readonly property bool today: day>0 && day<=cal.days &&
                            new Date(root.month.getFullYear(),root.month.getMonth(),day).toDateString()===new Date().toDateString()
                        width: (card.width-32)/7; height: 37; radius: 8
                        color: today ? "#6948a4" : "transparent"
                        Caption {
                            anchors.centerIn: parent
                            text: parent.index<7 ? [root.labels.mon,root.labels.tue,root.labels.wed,root.labels.thu,root.labels.fri,root.labels.sat,root.labels.sun][parent.index] :
                                  parent.day>0 && parent.day<=cal.days ? parent.day : ""
                            color: parent.index<7 ? "#d3baff" : parent.index%7>4 ? "#b9adff" : "#eef6ff"
                        }
                    }
                }
            }
            ControlButton {
                x: 16; y: 372; height: 38; width: (parent.width-42)*0.4
                Caption { anchors.centerIn: parent; text: root.labels.today }
                onInvoked: root.month=new Date()
            }
            ControlButton {
                anchors.right: parent.right; anchors.rightMargin: 16
                y: 372; height: 38; width: (parent.width-42)*0.6
                Caption { anchors.centerIn: parent; text: root.labels.goAlerts }
                onInvoked: root.page="alerts"
            }
        }
        Item {
            id: alerts
            property string expandedId: ""
            onVisibleChanged: expandedId=""
            visible: root.page==="alerts"
            x: 16; y: 60; width: card.width-32; height: 350
            Row {
                width: parent.width; spacing: 8
                Repeater {
                    model: [root.labels.current,root.labels.history]
                    delegate: ControlButton {
                        required property int index
                        required property string modelData
                        selected: feed.history === (index===1)
                        width: (alerts.width-8)/2; height: 38
                        Caption { anchors.centerIn: parent; text: parent.modelData }
                        onInvoked: if (!selected) feed.open(index===1)
                    }
                }
            }
            ListView {
                id: messages
                width: parent.width; y: 48; height: 254
                clip: true; spacing: 7
                model: feed.items
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                delegate: ControlButton {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property string uid: (feed.history ? "h" : "c") + (modelData.uid || ("i"+index))
                    readonly property bool expanded: alerts.expandedId===uid
                    width: messages.width-6; height: content.height+22
                    onInvoked: alerts.expandedId=expanded ? "" : uid
                    Column {
                        id: content
                        x: 12; y: 11; width: entry.width-24; spacing: 4
                        Caption {
                            width: parent.width
                            color: "#cdb6ff"; font.pixelSize: 12
                            maximumLineCount: 1
                            text: entry.modelData.app || root.labels.system
                        }
                        Caption {
                            width: parent.width; visible: !!text
                            text: entry.modelData.title
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                            maximumLineCount: entry.expanded ? 1000 : 1
                        }
                        Caption {
                            width: parent.width; visible: !!text
                            text: entry.modelData.body
                            color: "#c5d6ef"; font.pixelSize: 13
                            wrapMode: Text.Wrap
                            maximumLineCount: entry.expanded ? 4096 : 2
                        }
                    }
                }
            }
            Caption {
                anchors.centerIn: parent; width: parent.width-16
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                visible: !messages.count
                color: "#c5d6ef"
                text: feed.loading ? root.labels.loading : feed.failed ? root.labels.noMako :
                      feed.history ? root.labels.emptyHistory : root.labels.emptyAlerts
            }
            ControlButton {
                width: parent.width; y: 312; height: 38
                enabled: !feed.loading
                Caption { anchors.centerIn: parent; text: root.labels.refresh }
                onInvoked: feed.open(feed.history)
            }
        }
        ControlButton {
            id: aboutLink
            visible: root.page==="main" && !systemInfo.notice
            width: 110; height: 30; y: 416; x: parent.width-width-16
            onInvoked: root.page="about"
            Caption { anchors.centerIn: parent; text: root.labels.about+"  ›"; font.pixelSize: 13 }
        }
        Caption {
            x: 18; y: 414; height: 34; width: aboutLink.visible ? aboutLink.x-24 : parent.width-36
            verticalAlignment: Text.AlignVCenter
            maximumLineCount: 2; wrapMode: Text.Wrap
            font.pixelSize: 12
            color: systemInfo.notice ? "#ffb9b1" : "#a9bcdb"
            text: Labels.message(root.labels,systemInfo.notice) || (systemInfo.powerTest && root.page==="power" ? root.labels.testMode : systemInfo.preview ? root.labels.previewMode : "Orbita OS")
        }
    }
}
