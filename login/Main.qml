import QtQuick
import QtQuick.Controls

Rectangle {
    id: screen
    color: "#090c19"
    ComboBox {
        id: sessions
        visible: false
        model: sessionModel
        textRole: "name"
        valueRole: "file"
    }
    ComboBox {
        id: users
        visible: false
        model: userModel
        textRole: "name"
        valueRole: "icon"
    }
    LoginView {
        id: form
        anchors.fill: parent
        live: true
        userName: userModel.lastUser || config.DefaultUser || ""
        portrait: {
            for (let i = 0; i < users.count; ++i) {
                if (users.textAt(i) !== accountName) continue
                const url = String(users.valueAt(i) || "")
                if (url.startsWith("file:///") && !url.endsWith("/faces/.face.icon")) return url
            }
            return ""
        }
        layoutLabel: {
            const layout = keyboard.layouts[keyboard.currentLayout]
            const code = layout ? layout.shortName.toUpperCase() : ""
            return code === "US" ? "EN" : code || "—"
        }
        canSwitch: keyboard.enabled && keyboard.layouts.length > 1
        onNextLayout: if (canSwitch) keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
        allowSleep: sddm.canSuspend
        allowRestart: sddm.canReboot
        allowOff: sddm.canPowerOff
        onPowerRequested: action => {
            if (action === "sleep" && allowSleep) sddm.suspend()
            if (action === "restart" && allowRestart) sddm.reboot()
            if (action === "off" && allowOff) sddm.powerOff()
        }
        wallpaper: "Earth-Starlink.png"
        onAuthenticate: (account, secret) => {
            for (let i = 0; i < sessions.count; i++) {
                const file = String(sessions.valueAt(i))
                if (file === "veyra.desktop" || file.endsWith("/veyra.desktop") ||
                    sessions.textAt(i) === "Veyra OS") {
                    sddm.login(account, secret, i)
                    return
                }
            }
            failed("Не найдена сессия Veyra OS. Ctrl+Alt+F3 — консоль")
        }
    }
    Connections {
        target: sddm
        function onLoginFailed() { form.failed("Вход не выполнен. Проверь имя, пароль и раскладку") }
    }
}
