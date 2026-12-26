import "Labels.js" as Labels
import QtQuick
import QtQuick.Controls
Glass {
    id: menu
    readonly property var labels: Labels.catalog(panelPrefs.values.english)
    animateOpening: true
    property string pinId: ""
    property bool removing: false
    onPinIdChanged: if (!pinId && visible) query.forceActiveFocus()
    property var matches: {
        const words=query.text.trim().toLowerCase().split(/\s+/)
        return programs.filter(a=>{
            const text=(menu.displayName(a)+" "+a.name+" "+a.key+" "+(a.keywords || "")).toLowerCase()
            return words.every(word=>text.includes(word))
        })
    }
    function displayName(app) {
        return app.key.startsWith("pcmanfm-qt") ? labels.files : app.name
    }
    function run(idString) { errorLabel.text=Labels.message(labels,backend.launch(idString)) }
    Connections {
        target: menu.Window.window
        function onVisibleChanged() {
            menu.pinId=""
            if(menu.Window.window.visible) {
                query.clear(); query.forceActiveFocus(); grid.positionViewAtBeginning(); errorLabel.text=""
            }
        }
    }
    Shortcut { sequence: "Escape"; onActivated: { if (menu.pinId) menu.pinId=""; else backend.toggle() } }
    TextField {
        id: query; x: 20; y: 20; height: 44; width: parent.width-40
        placeholderText: menu.labels.searchApps; focus: true
        color: "white"; placeholderTextColor: "#becce9"; leftPadding: 16; font.pixelSize: 16
        background: Rectangle { radius: 7; color: "#46060c18"; border.color: "#32ffffff" }
        readOnly: !!menu.pinId
        onAccepted: if(!menu.pinId && menu.matches.length) menu.run(menu.matches[0].key)
    }
    GridView {
        id: grid; x: 16; y: 80; width: parent.width-32; height: parent.height-135
        enabled: !menu.pinId
        clip: true; cellWidth: width/4; cellHeight: 86; model: menu.matches
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: Tile {
            required property var modelData
            width: grid.cellWidth-4; height: 82; caption: true
            label: menu.displayName(modelData); iconName: modelData.icon
            taskButton: true
            onClicked: menu.run(modelData.key)
            onAlternate: button => {
                if(button!==Qt.RightButton) return
                const at=mapToItem(menu,width/2,0)
                pinAction.x=Math.max(12,Math.min(menu.width-pinAction.width-12,at.x-16))
                const below=at.y+height+4
                pinAction.y=below+pinAction.height<=powerButton.y-4 ? below : Math.max(12,at.y-pinAction.height-4)
                menu.removing=tasks.isPinned(modelData.key)
                menu.pinId=modelData.key
                pinAction.forceActiveFocus()
            }
        }
    }
    Text {
        anchors.centerIn: parent; visible: !menu.matches.length
        text: menu.labels.noResults; color: "#dae0ff"
    }
    Text {
        id: errorLabel; x: 20; y: parent.height-36; width: powerButton.x-x-12
        textFormat: Text.PlainText; color: "#ffbfba"; elide: Text.ElideRight
    }
    Button {
        id: powerButton
        enabled: !menu.pinId
        anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
        width: 108; height: 34
        hoverEnabled: true
        text: menu.labels.power
        onClicked: backend.openMenuPower()
        background: Rectangle {
            radius: 7
            color: powerButton.down ? "#35ffffff" : powerButton.hovered || powerButton.visualFocus ? "#1fffffff" : "#0effffff"
            border.color: "#22ffffff"
        }
        contentItem: Row {
            spacing: 6
            StatusIcon {
                kind: "power"
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: powerButton.text
                color: "#eef6ff"; font.pixelSize: 13
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        visible: !!menu.pinId
        acceptedButtons: Qt.AllButtons
        onClicked: menu.pinId=""
        onWheel: event => event.accepted=true
    }
    Button {
        id: pinAction
        width: Math.min(235,menu.width-24); height: 46
        visible: !!menu.pinId
        text: menu.removing ? menu.labels.unpin : menu.labels.pin
        Keys.onReturnPressed: click()
        Keys.onEnterPressed: click()
        onClicked: {
            const ok=tasks.editPin(menu.pinId,menu.removing ? "unpin" : "pin")
            menu.pinId=""
            errorLabel.text=ok ? "" : menu.labels.pinFailed
        }
        background: Rectangle {
            radius: 9
            color: pinAction.down ? "#404866" : pinAction.hovered ? "#333c57" : "#202a40"
            border.color: "#628ea9cc"
        }
        contentItem: Text {
            text: pinAction.text; color: "#eff5ff"; font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
