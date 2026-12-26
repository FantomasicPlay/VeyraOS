"""Exercise context menus without starting any applications."""
import os
from pathlib import Path
import sys
os.environ.update(QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                  QT_QUICK_CONTROLS_STYLE="Basic", QT_SCALE_FACTOR="1")
from PySide6.QtCore import QPoint, Qt, QUrl
from PySide6.QtGui import QGuiApplication, QFontDatabase, QFont, QColor
from PySide6.QtQml import QQmlComponent
from PySide6.QtQuick import QQuickView, QQuickImageProvider
from PySide6.QtGui import QImage
from PySide6.QtTest import QTest

app=QGuiApplication([])
if sys.platform=="win32":
    for name in ("segoeui", "seguisb", "seguisym"):
        QFontDatabase.addApplicationFont(str(Path(os.environ["WINDIR"],"Fonts",name+".ttf")))
    app.setFont(QFont("Segoe UI"))
window=QQuickView()
window.setResizeMode(QQuickView.SizeRootObjectToView)
window.setColor(QColor("#0d1528"))
errors=[]
window.engine().warnings.connect(lambda warnings: errors.extend(w.toString() for w in warnings))
mock=QQmlComponent(window.engine())
mock.setData(b"""
import QtQuick
QtObject {
    signal openGroup(string group, bool context, int x)
    signal dismissed()
    signal tabSelection(var rows, int index)
    signal captured(int id, string url)
    property var pinKeys: ["a","b","c"]
    property var groups: [{group:"b", key:"b", name:"Terminal", pinIndex:1,
                            rows:[{id:2, title:"Terminal", active:true}]}]
    function english() { values=Object.assign({},values,{english:true}) }
    property var values: ({clock24:false,seconds:true,battery:true,layout:true})
    property string layoutCode: "EN"
    property int radio: 1
    property int strength: 90
    property int volume: 95
    property bool muted: false
    property int charge: 100
    property string powerState: "Full"
    function panelSettings() { operation="panel" }
    function calendar() { operation="calendar" }
    function showGroup(key, context, x) { operation=key+(context ? " context" : " preview") }
    function clickDock(id,x,y) { operation="toggle "+id }
    function addWindow() {
        groups=[{group:"b", key:"b", name:"Terminal", pinIndex:1,
                 rows:[{id:2,title:"One",active:true},{id:3,title:"Two"}]}]
    }
    property string operation: ""
    function isPinned(id) { return pinKeys.indexOf(id)>=0 }
    property bool saving: true
    function editPin(id,op) { operation=id+" "+op; return saving }
    function hide() { dismissed() }
    function keep() {}
    function act(id,op) { operation=id+" "+op }
    function preview(id) {}
    function unlocate(id) {}
    function showTabs(count) {
        openGroup("@tabs",false,count)
        tabSelection(count===3 ? [{id:1,title:"Mail"},{id:2,title:"Terminal"},{id:3,title:"Files"}]
                               : [{id:1,title:"Mail"},{id:3,title:"Files"}],1)
    }
    function leave() {}
}
""", QUrl())
fake=mock.create()
assert fake, mock.errors()
ctx=window.rootContext()
ctx.setContextProperty("tasks",fake)
ctx.setContextProperty("panelPrefs",fake)
ctx.setContextProperty("compositorBlur",False)
ctx.setContextProperty("programs",[dict(name=name, key=key, icon="") for key,name in
    [("a","Terminal"),("d","Telegram"),("e","Browser"),("f","Files")]])


def load(component, width, height):
    window.resize(width,height)
    window.setSource(QUrl.fromLocalFile(str(Path(__file__).with_name(component+".qml").resolve())))
    window.show()
    QTest.qWait(200)
    assert window.rootObject(), errors
    return window.rootObject()


def click(x,y,right=False):
    QTest.mouseClick(window, Qt.RightButton if right else Qt.LeftButton, Qt.NoModifier,QPoint(x,y))
    QTest.qWait(60)


def snap(name):
    if os.getenv("ORBITA_QT_SHOTS"):
        assert window.grabWindow().save(str(Path(os.environ["ORBITA_QT_SHOTS"])/("review-"+name+".png")))


root=load("Menu",490,280)
click(190,105,True)
assert root.property("pinId")=="d"
snap("menu")
fake.english()
assert root.property("labels").toVariant()["pin"]=="Pin to taskbar"
snap("en-menu")
click(230,186)
assert fake.property("operation")=="d pin"
click(60,105,True)
assert root.property("removing")
click(190,105)
assert root.property("pinId")==""
QTest.keyClick(window, Qt.Key_D)
assert len(root.property("matches").toVariant())==1
QTest.keyClick(window, Qt.Key_Backspace)
click(60,105,True)
QTest.keyClick(window, Qt.Key_Escape)
assert root.property("pinId")==""
click(60,105,True)
QTest.keyClick(window, Qt.Key_Return)
assert fake.property("operation")=="a unpin"
ctx.setContextProperty("programs",[dict(name="Viewer",key="x",icon="",keywords="image photo")])
for key in (Qt.Key_P,Qt.Key_H,Qt.Key_Space,Qt.Key_V):
    QTest.keyClick(window,key)
assert [a["key"] for a in root.property("matches").toVariant()]==["x"]
root=load("Switcher",310,236)
for x,y,operation in [(70,144,"left"),(230,144,"right"),(150,106,"unpin")]:
    fake.openGroup.emit("b",True,0)
    QTest.qWait(80)
    snap("en-switcher")
    click(x,y)
    assert fake.property("operation")=="b "+operation, fake.property("operation")
fake.setProperty("saving",False)
fake.openGroup.emit("b",True,0)
QTest.qWait(60)
click(70,144)
assert root.property("pinError")
snap("pin-error")
class StubIcons(QQuickImageProvider):
    def __init__(self):
        super().__init__(QQuickImageProvider.Image)
    def requestImage(self, name, size, requested):
        image=QImage(32,32,QImage.Format_ARGB32)
        image.fill(QColor("#7482ad"))
        return image

window.engine().addImageProvider("theme",StubIcons())
for count in (3,2):
    window.resize(240*count+20,204)
    fake.showTabs(count)
    QTest.qWait(170)
    assert root.property("cursor")==1
    assert len(root.property("tabRows").toVariant())==count
    snap("tabs-"+str(count))
click(355,100)
assert fake.property("operation")=="3 activate"
for name in ("backend","systemInfo"):
    ctx.setContextProperty(name,fake)
root=load("Panel",1024,60)
assert root.property("clock").count(":")==2
click(984,30,True)
assert fake.property("operation")=="panel"
click(984,30)
assert fake.property("operation")=="calendar"
click(566,30)
assert fake.property("operation")=="toggle 2"
fake.addWindow()
click(566,30)
assert fake.property("operation")=="b preview"
click(566,30,True)
assert fake.property("operation")=="b context"
fake.setProperty("groups", [dict(group=str(i),key=str(i),name="App",rows=[]) for i in range(6)])
for width in (1024,781,641,536,441,360,290):
    window.resize(width,60)
    QTest.qWait(50)
    dock,tray=root.childItems()[:2]
    assert dock.x()+dock.width()<=tray.x()-5, width
    snap("bar-"+str(width))
    fake.setProperty("operation","")
    click(width-34,30,True)
    assert fake.property("operation")=="panel"
assert not errors, errors
print("Launcher and panel context actions passed")
