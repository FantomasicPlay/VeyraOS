import QtQuick

Rectangle {
    id: glass
    radius: 10
    readonly property bool frosted: typeof compositorBlur !== "undefined" && compositorBlur
    border.width: 0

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
    // Qt uses #AARRGGBB. The midpoint matches Hyprbars rgba(10152299).
    // Only the background is translucent, so labels and icons stay sharp.
    gradient: Gradient {
        GradientStop { position: 0; color: glass.frosted ? "#99313b50" : "#ef252e40" }
        GradientStop { position: 0.18; color: glass.frosted ? "#99192030" : "#ee192030" }
        GradientStop { position: 0.55; color: glass.frosted ? "#99101522" : "#ee101522" }
        GradientStop { position: 1; color: glass.frosted ? "#a30b111e" : "#f00b111e" }
    }
}
