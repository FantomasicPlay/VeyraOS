import QtQuick
import QtQuick.Controls
import QtQuick.Effects

FocusScope {
    id: view
    property string userName: "Veyra"
    property date now: new Date()
    property bool reveal: false
    property bool demoDone: false
    property bool live: false
    property bool busy: false
    property string problem: ""
    property url wallpaper: "../Earth-Starlink.png"
    readonly property string faceFont: Qt.fontFamilies().includes("Inter") ? "Inter" : Qt.application.font.family
    readonly property string accountName: account.text.trim()
    property url portrait: ""
    property string layoutLabel: "EN"
    property bool canSwitch: true
    property bool allowSleep: true
    property bool allowRestart: true
    property bool allowOff: true
    signal nextLayout()
    signal powerRequested(string action)
    onNextLayout: if (!live) layoutLabel = layoutLabel === "EN" ? "RU" : "EN"
    onPowerRequested: if (!live) problem = "Демо · действие не выполняется"
    function refocus() {
        if (reveal && live) password.forceActiveFocus()
        else view.forceActiveFocus()
    }
    signal authenticate(string account, string secret)
    function failed(reason) {
        busy = false
        problem = reason
        password.clear()
        password.forceActiveFocus()
    }
    function send() {
        if (!live) { demoDone = !demoDone; return }
        if (busy || !account.text.trim()) return
        busy = true
        problem = ""
        authenticate(account.text.trim(), password.text)
        password.clear()
    }
    readonly property real unit: Math.max(0.65, Math.min(1.16, height / 800))
    focus: true
    clip: true
    Keys.onEscapePressed: {
        if (busy) return
        password.clear()
        problem = ""
        reveal = false
        demoDone = false
        view.forceActiveFocus()
    }
    Keys.onPressed: event => {
        if (!reveal && event.key !== Qt.Key_Escape) {
            reveal = true
            event.accepted = true
        }
    }
    onRevealChanged: if (reveal) {
        if (!live) submit.forceActiveFocus()
        else if (account.text.length) password.forceActiveFocus()
        else account.forceActiveFocus()
    }
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: view.now = new Date()
    }
    Image {
        id: earth
        anchors.fill: parent
        source: view.wallpaper
        fillMode: Image.PreserveAspectCrop
        visible: true
    }
    MultiEffect {
        anchors.fill: parent
        source: earth
        visible: GraphicsInfo.api !== GraphicsInfo.Software
        blurEnabled: true
        blurMax: 72
        blur: view.reveal ? 1.0 : 0.34
        autoPaddingEnabled: false
        Behavior on blur { NumberAnimation { duration: 300 } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#89050a1b" }
            GradientStop { position: 0.52; color: "#ac070b1c" }
            GradientStop { position: 1; color: "#c5040819" }
        }
        TapHandler { onTapped: { view.reveal = true; view.refocus() } }
    }
    Rectangle {
        anchors.fill: parent
        color: "#38070b18"
        opacity: view.reveal ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: view.reveal ? -169 * view.unit : -0.15 * view.height
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        scale: view.unit * (view.reveal ? 0.72 : 1)
        Behavior on scale { NumberAnimation { duration: 300 } }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            color: "white"
            text: Qt.formatTime(view.now, "HH:mm")
            font.family: view.faceFont
            font.pixelSize: 88
            font.letterSpacing: -3
            font.weight: Font.Light
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property string dateLabel: view.now.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM")
            text: dateLabel.charAt(0).toUpperCase() + dateLabel.slice(1)
            color: "#ebedff"
            font.family: view.faceFont
            font.pixelSize: 17
        }
    }
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 49 * view.unit
        spacing: 11
        scale: view.unit
        opacity: view.reveal ? 1 : 0
        enabled: view.reveal
        Behavior on opacity { NumberAnimation { duration: 260 } }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 86; height: 86; radius: 43
            gradient: Gradient {
                GradientStop { position: 0; color: "#b151658c" }
                GradientStop { position: 1; color: "#b6251d46" }
            }
            border.color: "#56ffffff"
            Text {
                anchors.centerIn: parent
                text: (view.accountName || "V").charAt(0).toUpperCase()
                color: "white"
                font.family: view.faceFont
                font.pixelSize: 34
                font.weight: Font.Light
            }
            Image {
                id: portraitImage
                anchors.fill: parent
                anchors.margins: 1
                visible: false
                source: view.portrait
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(192,192)
                layer.enabled: true
            }
            Rectangle {
                id: disk
                anchors.fill: portraitImage
                radius: width / 2
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                anchors.fill: portraitImage
                visible: portraitImage.status === Image.Ready && GraphicsInfo.api !== GraphicsInfo.Software
                source: portraitImage
                maskEnabled: true
                maskSource: disk
                autoPaddingEnabled: false
            }
        }
        TextField {
            id: account
            width: 266; height: 34
            text: view.userName
            readOnly: !view.live || view.busy
            placeholderText: "Имя пользователя"
            horizontalAlignment: TextInput.AlignHCenter
            color: "white"; placeholderTextColor: "#dcdfef"
            font.family: view.faceFont
            font.pixelSize: 20
            font.weight: Font.Medium
            background: Rectangle { radius: 16; color: account.activeFocus ? "#51202a41" : "transparent" }
            onAccepted: if (view.live) password.forceActiveFocus()
        }
        TextField {
            id: password
            width: 266; height: 40
            readOnly: !view.live || view.busy
            echoMode: TextInput.Password
            passwordMaskDelay: 0
            inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
            Accessible.name: "Пароль"
            Text {
                anchors.centerIn: parent
                visible: !password.length
                text: view.live ? "Пароль" : view.demoDone ? "Демонстрация завершена" : "Пароль · демо"
                color: "#b9c9de"
                font.family: view.faceFont
                font.pixelSize: 14
            }
            horizontalAlignment: password.length ? TextInput.AlignHCenter : TextInput.AlignLeft
            leftPadding: 17; rightPadding: 17
            color: "white"; placeholderTextColor: "#edf0ff"
            font.family: view.faceFont
            font.pixelSize: 15
            background: Rectangle {
                radius: 20; color: "#a710182e"
                border.color: password.activeFocus ? "#7297b6df" : "#38ffffff"
            }
            onAccepted: view.send()
        }
        Button {
            id: submit
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.busy ? "Вход…" : view.demoDone ? "Назад" : "Войти"
            enabled: !view.busy
            implicitWidth: 118; implicitHeight: 36
            hoverEnabled: true
            background: Rectangle {
                radius: 18
                color: submit.down ? "#ba36415c" : submit.hovered ? "#a7627096" : "#8646577c"
                border.color: "#50ffffff"
                Behavior on color { ColorAnimation { duration: 130 } }
            }
            contentItem: Text {
                text: submit.text; color: "white"; font.family: view.faceFont; font.pixelSize: 15
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: view.send()
            Keys.onReturnPressed: view.send()
        }
    }
    Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: view.unit * 205
        width: Math.min(view.width - 40, 440)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: view.problem
        color: "#ffdadc"; font.family: view.faceFont; font.pixelSize: 14
    }

    component GlassAction: Button {
        id: actionButton
        implicitWidth: 46
        implicitHeight: 38
        hoverEnabled: true
        opacity: enabled ? 1 : 0.48
        background: Rectangle {
            radius: 16
            color: actionButton.down ? "#99647991" : actionButton.hovered ? "#724f6286" : "#65101a30"
            border.color: actionButton.visualFocus ? "#91cfff" : "#35ffffff"
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        contentItem: Text {
            text: actionButton.text
            color: "white"
            font.family: view.faceFont
            font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        Keys.onReturnPressed: clicked()
    }
    Row {
        id: controls
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        spacing: 9
        enabled: !view.busy
        GlassAction {
            objectName: "layout"
            text: view.layoutLabel
            enabled: view.canSwitch
            Accessible.name: "Сменить раскладку"
            onClicked: { view.nextLayout(); view.refocus() }
        }
        GlassAction {
            objectName: "power"
            Accessible.name: "Питание"
            onClicked: { password.clear(); power.open() }
            Canvas {
                anchors.centerIn: parent
                width: 20; height: 20
                onPaint: {
                    const c = getContext("2d")
                    c.strokeStyle = "white"
                    c.lineWidth = 1.6
                    c.lineCap = "round"
                    c.beginPath()
                    c.arc(10,11,7,-0.96,Math.PI + 0.96)
                    c.moveTo(10,2)
                    c.lineTo(10,10)
                    c.stroke()
                }
            }
        }
    }
    Popup {
        id: power
        objectName: "powerMenu"
        property string pending: ""
        x: view.width - width - 24
        y: controls.y - height - 12
        width: 186
        padding: 8
        modal: true
        focus: true
        onClosed: { pending = ""; view.refocus() }
        background: Rectangle { radius: 19; color: "#f011192c"; border.color: "#38ffffff" }
        contentItem: Column {
            spacing: 4
            Repeater {
                model: [
                    { label: "Сон", key: "sleep", available: view.allowSleep },
                    { label: "Перезагрузка", key: "restart", available: view.allowRestart },
                    { label: "Выключение", key: "off", available: view.allowOff }
                ]
                delegate: GlassAction {
                    required property var modelData
                    objectName: modelData.key
                    width: 170
                    enabled: modelData.available
                    text: power.pending === modelData.key ? "Подтвердить?" : modelData.label
                    onClicked: {
                        if (power.pending !== modelData.key) {
                            power.pending = modelData.key
                            return
                        }
                        power.close()
                        view.powerRequested(modelData.key)
                    }
                }
            }
        }
    }
}
