"""Exercise the actual QuickSettings QML offscreen with fake hardware only."""
import os
import sys
from pathlib import Path

os.environ.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                  QT_QUICK_CONTROLS_STYLE="Basic", QT_SCALE_FACTOR="1")
from PySide6.QtCore import QPoint, Qt, QUrl
from PySide6.QtGui import QGuiApplication, QFontDatabase, QFont
from PySide6.QtQml import QQmlComponent
from PySide6.QtQuick import QQuickView
from PySide6.QtTest import QTest

app = QGuiApplication([])
if sys.platform == "win32":
    for name in ("segoeui", "seguisb", "seguisym"):
        QFontDatabase.addApplicationFont(str(Path(os.environ["WINDIR"], "Fonts", name+".ttf")))
    app.setFont(QFont("Segoe UI"))
window = QQuickView()
window.setResizeMode(QQuickView.SizeRootObjectToView)
window.resize(440, 560)
errors = []
window.engine().warnings.connect(lambda warnings: errors.extend(w.toString() for w in warnings))
mock = QQmlComponent(window.engine())
mock.setData(b"""
import QtQuick
QtObject {
    property var values: ({clock24:true,seconds:false,battery:true,layout:true})
    function toggle(k) {
        const updated=Object.assign({},values)
        updated[k]=!values[k]
        values=updated
        return true
    }
    function reset() {
        values={clock24:true,seconds:false,battery:true,layout:true}
        return true
    }
    property var checks: []
    property string platformInfo: "Linux 6.12.1  /  x86_64  /  Qt 6.10"
    property bool checking: false
    property bool checkError: false
    function diagnose() {
        checks=["Wayland","login1","Bluetooth","Wi-Fi","makoctl","PipeWire","WirePlumber"].map(
            n=>({name:n, state:n==="Bluetooth" ? "missing" : "ok",hint:n==="Bluetooth" ? "Check BlueZ" : ""}))
    }
    property int radio: 1
    property int strength: 95
    property string ssid: "Home"
    property int volume: 95
    property int brightness: 45
    property int charge: 56
    property bool muted: false
    property bool wifiBusy: false
    property bool powerBusy: false
    property bool preview: false
    property bool powerTest: true
    property bool micBusy: false
    property int microphone: 1
    property string notice: ""
    property string powerState: "Discharging"
    property var allowedActions: ["suspend", "logout", "poweroff"]
    property bool deviceBusy: false
    property string deviceError: ""
    property var deviceRows: []
    property string lastPage: ""
    property string lastKey: ""
    property int writes: 0
    function loadDevices(name, key) {
        lastPage = name
        lastKey = key
        if (key) writes++
        deviceRows = [{key: "sample", label: "Device", detail: "", available: true, active: false}]
    }
    function setWifi(on) { writes++; radio = on ? 1 : 0 }
    property bool history: false
    property bool failed: false
    property bool loading: false
    property var items: []
    function open(past) {
        history = past
        items = [{app: "Example",title: "<u>Plain text</u>", body: "Test ".repeat(100)}]
    }
    function clear() { items = [] }
}
""", QUrl())
fake = mock.create()
assert fake, mock.errors()
ctx = window.rootContext()
ctx.setContextProperty("systemInfo", fake)
ctx.setContextProperty("feed", fake)
ctx.setContextProperty("panelPrefs", fake)
ctx.setContextProperty("tasks", {"layoutCode":"EN"})
ctx.setContextProperty("compositorBlur", False)
window.setSource(QUrl.fromLocalFile(str(Path(__file__).with_name("QuickSettings.qml").resolve())))
root = window.rootObject()
assert root, errors
window.show()
window.requestActivate()
QTest.qWait(210)


def click(x, y):
    QTest.mouseClick(window, Qt.LeftButton, Qt.NoModifier, QPoint(46+x, 26+y))
    QTest.qWait(35)


def page():
    return root.property("page")


click(310,28)
assert page()=="panel"
click(120,125)
assert fake.property("values").toVariant()["seconds"]
if os.getenv("ORBITA_QT_SHOTS"):
    assert window.grabWindow().save(str(Path(os.environ["ORBITA_QT_SHOTS"])/"review-prefs.png"))
def screenshot(name):
    QTest.qWait(145)
    if os.getenv("ORBITA_QT_SHOTS"):
        assert window.grabWindow().save(str(Path(os.environ["ORBITA_QT_SHOTS"])/("review-en-"+name+".png")))


def labels():
    return root.property("labels").toVariant()


russian=labels()
click(335,278)
english=labels()
assert english["power"]=="Power" and russian["power"]=="Питание"
assert english.keys()==russian.keys() and all(english.values()) and all(russian.values())
assert all(not any("А" <= ch <= "я" for ch in value) for value in english.values())
screenshot("prefs")
click(270,278)
assert labels()==russian
click(120,380)
assert not fake.property("values").toVariant()["seconds"]
click(335,278)
assert labels()==english
click(30,29)
assert page()=="main"
screenshot("main")
fake.setProperty("preview",True)
screenshot("preview")
fake.setProperty("preview",False)
window.resize(320,560)
fake.setProperty("notice",russian["needNetworkTools"])
screenshot("notice")
fake.setProperty("notice","")
window.resize(440,560)
QTest.qWait(70)
click(310,430)
assert page()=="about"
screenshot("about")
click(180,390)
assert len(fake.property("checks").toVariant())==7
screenshot("checks")
fake.setProperty("checking", True)
fake.setProperty("checks", [])
click(180,390)
assert fake.property("checks")==[]
fake.setProperty("checking", False)
fake.setProperty("checkError", True)
screenshot("failed-checks")
fake.setProperty("checkError", False)
QTest.keyClick(window, Qt.Key_Escape)
assert page()=="main"
for x, y, section in [(50, 378, "sink"), (194, 378, "bluetooth"),
                      (200, 320, "profiles"), (340, 90, "saved")]:
    click(x, y)
    assert page() == "devices" and fake.property("lastPage") == section, section
    if section == "sink":
        click(230, 76)
        assert fake.property("lastPage") == "source"
        click(90, 139)
        assert fake.property("lastKey") == "sample"
    if section == "saved":
        click(238,76)
        assert fake.property("lastPage")=="nearby"
        screenshot("wifi")
        click(70,76)
        click(90, 139)
        click(76, 281)
        assert page() == "devices"
    click(30, 29)
    assert page() == "main"

for cancel in ("button", "back", "escape"):
    click(110, 90)
    assert page() == "devices"
    if cancel == "escape":
        QTest.keyClick(window, Qt.Key_Escape)
    else:
        click(*((79, 280) if cancel == "button" else (30, 29)))
    assert page() == "main" and fake.property("radio") == 1, cancel

assert fake.property("writes") == 1
click(110, 90)
click(255, 280)
assert fake.property("radio") == 0 and page() == "main"
click(110, 90)
assert fake.property("radio") == 1
root.setProperty("page", "calendar")
click(347, 73)
screenshot("calendar")
month = root.property("month")
click(244, 390)
assert page() == "alerts"
click(243, 76)
assert fake.property("history")
screenshot("history")
click(100, 146)
click(30, 29)
assert root.property("month") == month and page() == "calendar"
assert not fake.property("items").toVariant()
root.setProperty("page", "power")
screenshot("power")
click(123, 132)
assert not root.property("pending")
click(123, 82)
assert root.property("pending") == "suspend"
window.resize(800, 480)
QTest.qWait(60)
assert not window.grabWindow().isNull()
assert not errors, errors
print("QuickSettings navigation, confirmation and paging passed")
