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
    LoginView {
        id: form
        anchors.fill: parent
        live: true
        userName: userModel.lastUser || config.DefaultUser || ""
        wing: "veyra.svg"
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
