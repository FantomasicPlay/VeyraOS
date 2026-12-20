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
            wallpaper: Quickshell.env("VEYRA_LOGIN_WALL") || "../Earth-Starlink.png"
            userName: Quickshell.env("USER") || "Veyra"
        }
    }
}
