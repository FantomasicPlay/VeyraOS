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
        onStatusChanged: if (status === Image.Error) console.warn("Veyra: обои недоступны", source)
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
        blur: view.reveal ? 0.65 : 0.34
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
        color: "#14070b18"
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
                GradientStop { position: 0; color: "#79e8eb" }
                GradientStop { position: 0.6; color: "#7b7ef7" }
                GradientStop { position: 1; color: "#c79cf5" }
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
                readonly property url fallback: Qt.resolvedUrl("astronaut.jpg")
                property bool useDefault: false
                source: useDefault || !view.portrait.toString() ? fallback : view.portrait
                onStatusChanged: {
                    if (status === Image.Error && source !== fallback) useDefault = true
                }
                Connections {
                    target: view
                    function onPortraitChanged() { portraitImage.useDefault = false }
                }
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(192,192)
                layer.enabled: true
            }
            Canvas {
                id: softwareFace
                anchors.fill: portraitImage
                visible: GraphicsInfo.api === GraphicsInfo.Software && portraitImage.status === Image.Ready
                readonly property url picture: portraitImage.source
                function refresh() {
                    if (!visible || !available) return
                    if (isImageLoaded(picture)) requestPaint()
                    else loadImage(picture)
                }
                onAvailableChanged: refresh()
                onVisibleChanged: refresh()
                onPictureChanged: refresh()
                onImageLoaded: requestPaint()
                onPaint: {
                    if (!visible || !isImageLoaded(picture)) return
                    const c = getContext("2d")
                    c.reset()
                    c.beginPath()
                    c.arc(width/2, height/2, width/2, 0, 2*Math.PI)
                    c.clip()
                    const w = portraitImage.paintedWidth
                    const h = portraitImage.paintedHeight
                    c.drawImage(picture, (width-w)/2, (height-h)/2, w, h)
                }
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
            width: 341; height: 34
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
        Rectangle {
            width: 341; height: 52; radius: 13
            color: "#23ffffff"
            border.color: password.activeFocus ? "#77c3e6fb" : "#3bffffff"
            TextField {
                id: password
                anchors.left: parent.left
                anchors.right: submit.left
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                leftPadding: 16; rightPadding: 8
                topPadding: 0; bottomPadding: 0
                verticalAlignment: TextInput.AlignVCenter
                readOnly: !view.live || view.busy
                echoMode: TextInput.Password
                passwordMaskDelay: 0
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                Accessible.name: "Пароль"
                placeholderText: view.live ? "Пароль" : view.demoDone ? "Демо завершено" : "Пароль · демо"
                placeholderTextColor: "#c5ccdf"
                color: "white"
                font.family: view.faceFont
                font.pixelSize: 17
                background: null
                onAccepted: view.send()
            }
            Button {
                id: submit
                objectName: "submit"
                Accessible.name: "Войти"
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: 40; height: 40
                padding: 0
                enabled: !view.busy
                hoverEnabled: true
                background: Rectangle {
                    radius: 9
                    color: submit.down ? "#a493e4" : submit.hovered ? "#d6cbff" : "#baacff"
                    border.color: submit.visualFocus ? "white" : "transparent"
                    Behavior on color { ColorAnimation { duration: 130 } }
                }
                contentItem: Item {
                    Canvas {
                        anchors.centerIn: parent
                        width: 24; height: 24
                        visible: !view.busy
                        onPaint: {
                            const c = getContext("2d")
                            c.strokeStyle = "#15172a"
                            c.lineWidth = 2
                            c.beginPath()
                            c.moveTo(4,12); c.lineTo(20,12)
                            c.moveTo(13,5); c.lineTo(20,12); c.lineTo(13,19)
                            c.stroke()
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: view.busy
                        text: "…"; color: "#15172a"; font.pixelSize: 20
                    }
                }
                onClicked: view.send()
                Keys.onReturnPressed: view.send()
            }
        }
    }
    Text {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: view.unit * 178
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
            color: actionButton.down ? "#99647991" : actionButton.hovered ? "#724f6286" : "transparent"
            border.color: actionButton.visualFocus ? "#91cfff" : "transparent"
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
