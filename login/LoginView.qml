import QtQuick
import QtQuick.Controls
import QtQuick.Effects

FocusScope {
    id: view
    property string userName: "Veyra"
    property date now: new Date()
    property bool reveal: false
    property bool demoDone: false
    readonly property real unit: Math.max(0.65, Math.min(1.3, height / 720))
    focus: true
    clip: true
    Keys.onEscapePressed: {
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
    onRevealChanged: if (reveal) submit.forceActiveFocus()
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: view.now = new Date()
    }
    Image {
        id: earth
        anchors.fill: parent
        source: "../Earth-Starlink.png"
        fillMode: Image.PreserveAspectCrop
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: earth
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
        spacing: 13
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
                source: "../boot/veyra.svg"
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.userName
            font.pixelSize: 22
            font.weight: Font.Medium
            color: "white"
        }
        // Preview only. No editable field, password collection or PAM calls.
        Rectangle {
            width: 266; height: 40; radius: 20
            color: "#65202a41"; border.color: "#60ffffff"
            Text {
                anchors.centerIn: parent
                text: view.demoDone ? "Демонстрация завершена" : "Пароль · демо"
                color: "#edf0ff"; font.pixelSize: 15
            }
        }
        Button {
            id: submit
            anchors.horizontalCenter: parent.horizontalCenter
            text: view.demoDone ? "Назад" : "Войти"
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
            onClicked: view.demoDone = !view.demoDone
            Keys.onReturnPressed: clicked()
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        text: view.reveal ? "Предпросмотр    ·    Esc — к часам" : "Нажми любую клавишу"
        color: "#dce2f7"; font.pixelSize: 14
    }
}
