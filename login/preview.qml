import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        visible: true
        implicitWidth: 1024
        implicitHeight: 576
        color: "#090c19"
        LoginView {
            anchors.fill: parent
            userName: Quickshell.env("USER") || "Veyra"
        }
    }
}
