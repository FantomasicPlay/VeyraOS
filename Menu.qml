import QtQuick
import QtQuick.Controls
Glass {
    id: menu
    animateOpening: true
    property var matches: programs.filter(a=>(a.name+" "+a.key).toLowerCase().includes(query.text.trim().toLowerCase()))
    function run(idString) { errorLabel.text=backend.launch(idString) }
    Connections {
        target: menu.Window.window
        function onVisibleChanged() {
            if(menu.Window.window.visible) {
                query.clear(); query.forceActiveFocus(); grid.positionViewAtBeginning(); errorLabel.text=""
            }
        }
    }
    Shortcut { sequence: "Escape"; onActivated: backend.toggle() }
    TextField {
        id: query; x: 20; y: 20; height: 44; width: parent.width-40
        placeholderText: "Поиск приложений"; focus: true
        color: "white"; placeholderTextColor: "#becce9"; leftPadding: 16; font.pixelSize: 16
        background: Rectangle { radius: 7; color: "#46060c18"; border.color: "#32ffffff" }
        onAccepted: if(menu.matches.length) menu.run(menu.matches[0].key)
    }
    GridView {
        id: grid; x: 16; y: 80; width: parent.width-32; height: parent.height-135
        clip: true; cellWidth: width/4; cellHeight: 86; model: menu.matches
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: Tile {
            required property var modelData
            width: grid.cellWidth-4; height: 82; caption: true
            label: modelData.name; iconName: modelData.icon
            onClicked: menu.run(modelData.key)
        }
    }
    Text {
        anchors.centerIn: parent; visible: !menu.matches.length
        text: "Ничего не найдено"; color: "#dae0ff"
    }
    Text {
        id: errorLabel; x: 20; y: parent.height-36; width: powerButton.x-x-12
        color: "#ffbfba"; elide: Text.ElideRight
    }
    Button {
        id: powerButton
        anchors { right: parent.right; bottom: parent.bottom; margins: 12 }
        width: 108; height: 34
        hoverEnabled: true
        text: "Питание"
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
}
