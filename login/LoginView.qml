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
    property url wing: "../boot/veyra.svg"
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
    readonly property real unit: Math.max(0.65, Math.min(1.3, height / 720))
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
        blurMax: 48
        blur: view.reveal ? 0.78 : 0.32
        autoPaddingEnabled: false
        Behavior on blur { NumberAnimation { duration: 300 } }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#55050a1b" }
            GradientStop { position: 0.52; color: "#87070b1c" }
            GradientStop { position: 1; color: "#ac040819" }
        }
        TapHandler { onTapped: view.reveal = true }
    }
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: view.reveal ? -151 * view.unit : -35 * view.unit
        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
        scale: view.unit * (view.reveal ? 0.72 : 1)
        Behavior on scale { NumberAnimation { duration: 300 } }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            color: "white"
            text: Qt.formatTime(view.now, "HH:mm")
            font.pixelSize: 84
            font.weight: Font.Medium
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.now.toLocaleDateString(Qt.locale("ru_RU"), "dddd, d MMMM")
            color: "#ebedff"
            font.pixelSize: 19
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
            width: 80; height: 80; radius: 40
            color: "#66212e46"
            border.color: "#54ffffff"
            Image {
                anchors.centerIn: parent
                width: 58; height: 48
                fillMode: Image.PreserveAspectFit
                source: view.wing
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
            font.pixelSize: 21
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
            placeholderText: view.live ? "Пароль" : view.demoDone ? "Демонстрация завершена" : "Пароль · демо"
            horizontalAlignment: TextInput.AlignHCenter
            color: "white"; placeholderTextColor: "#edf0ff"
            font.pixelSize: 15
            background: Rectangle {
                radius: 20; color: "#88202a41"
                border.color: password.activeFocus ? "#c6bbff" : "#60ffffff"
            }
            onAccepted: view.send()
        }
        Button {
            id: submit
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.busy ? "Вход…" : view.demoDone ? "Назад" : "Войти"
            enabled: !view.busy
            implicitWidth: 130; implicitHeight: 38
            background: Rectangle {
                radius: 19
                color: submit.down ? "#9d90df" : submit.hovered ? "#d1c9ff" : "#b9acff"
            }
            contentItem: Text {
                text: submit.text; color: "#111527"; font.pixelSize: 15
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: view.send()
            Keys.onReturnPressed: view.send()
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        text: view.problem || (!view.reveal ? "Нажми любую клавишу" :
              view.live ? "Enter — войти    ·    Esc — к часам" : "Предпросмотр    ·    Esc — к часам")
        color: "#dce2f7"; font.pixelSize: 14
    }
}
