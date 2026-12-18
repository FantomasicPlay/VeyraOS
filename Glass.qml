import QtQuick

Rectangle {
    id: glass
    radius: 10
    readonly property bool frosted: typeof compositorBlur !== "undefined" && compositorBlur
    border.color: "#70aaa6be"

    property bool animateOpening: false
    Connections {
        target: glass.Window.window
        enabled: glass.animateOpening && !glass.frosted
        function onVisibleChanged() {
            if (glass.Window.window.visible)
                appear.restart()
        }
    }
    NumberAnimation {
        id: appear
        target: glass
        property: "opacity"
        from: 0.30
        to: 1
        duration: 145
        easing.type: Easing.OutCubic
    }
    gradient: Gradient {
        GradientStop { position: 0.0; color: glass.frosted ? "#74664b95" : "#b15e4787" }
        GradientStop { position: 0.055; color: glass.frosted ? "#633f286a" : "#ac382458" }
        GradientStop { position: 0.28; color: glass.frosted ? "#78312253" : "#bb2c1e49" }
        GradientStop { position: 0.70; color: glass.frosted ? "#85211a34" : "#c5211b31" }
        GradientStop { position: 0.965; color: glass.frosted ? "#99141622" : "#d3141621" }
        GradientStop { position: 1.0; color: glass.frosted ? "#881d1e2c" : "#ca1b1d29" }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, glass.radius-1)
        color: "transparent"
        border.color: "#26a6a2b7"
    }
}
