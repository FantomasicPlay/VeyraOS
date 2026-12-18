import QtQuick

Rectangle {
    id: glass
    radius: 10
    readonly property bool frosted: typeof compositorBlur !== "undefined" && compositorBlur
    border.color: "#8ba6c8ef"
    gradient: Gradient {
        GradientStop { position: 0.0; color: glass.frosted ? "#94435572" : "#d4536a93" }
        GradientStop { position: 0.055; color: glass.frosted ? "#8c263651" : "#cf293d60" }
        GradientStop { position: 0.28; color: glass.frosted ? "#a321304d" : "#da202f4d" }
        GradientStop { position: 0.70; color: glass.frosted ? "#ad15243a" : "#e016223a" }
        GradientStop { position: 0.965; color: glass.frosted ? "#bf0d1528" : "#eb0d1528" }
        GradientStop { position: 1.0; color: glass.frosted ? "#b2223350" : "#e5223350" }
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, glass.radius-1)
        color: "transparent"
        border.color: "#307c9dc7"
    }
}
