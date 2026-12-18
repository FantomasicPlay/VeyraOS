import QtQuick

Rectangle {
    id: glass
    radius: 10
    readonly property bool frosted: typeof compositorBlur !== "undefined" && compositorBlur
    border.color: "#90d7c3ff"
    gradient: Gradient {
        GradientStop { position: 0.0; color: glass.frosted ? "#74664b95" : "#b15e4787" }
        GradientStop { position: 0.055; color: glass.frosted ? "#633f286a" : "#ac382458" }
        GradientStop { position: 0.28; color: glass.frosted ? "#78312253" : "#bb2c1e49" }
        GradientStop { position: 0.70; color: glass.frosted ? "#85251742" : "#c5201539" }
        GradientStop { position: 0.965; color: glass.frosted ? "#99180f30" : "#d3160e29" }
        GradientStop { position: 1.0; color: glass.frosted ? "#883c285f" : "#ca382554" }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, glass.radius-1)
        color: "transparent"
        border.color: "#33cbb3ff"
    }
}
