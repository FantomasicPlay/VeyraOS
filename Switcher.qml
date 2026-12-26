import "Labels.js" as Labels
import QtQuick
import QtQuick.Controls

Item {
    id: root
    readonly property var labels: Labels.catalog(panelPrefs.values.english)
    property string selected: ""
    property bool listing: false
    readonly property bool pinned: app.pinIndex >= 0
    readonly property bool movable: pinned && tasks.pinKeys.length > 1
    property string pinError: ""
    function editPin(operation) {
        const key = app.key
        if (!key) return
        if (tasks.editPin(key, operation)) tasks.hide()
        else pinError = root.labels.saveError
    }
    readonly property var app: tasks.groups.find(a => a.group === selected) || ({rows:[]})
    readonly property bool cycling: selected === "@tabs"
    property var tabRows: []
    property int cursor: -1
    readonly property var rows: cycling ? tabRows : app.rows
    function activate(id) {
        tasks.hide()
        tasks.act(id, "activate")
    }
    Connections {
        target: tasks
        function onOpenGroup(group, context, x) {
            root.pinError = ""
            root.listing = context
            root.selected = group
            cards.positionViewAtBeginning()
            list.positionViewAtBeginning()
        }
        function onTabSelection(rows,index) {
            root.tabRows=rows
            root.cursor=index
            cards.currentIndex=index
            cards.positionViewAtIndex(index,ListView.Contain)
        }
        function onDismissed() { root.selected = ""; root.tabRows=[]; root.cursor=-1 }
    }
    HoverHandler {
        onHoveredChanged: {
            if(hovered) tasks.keep()
            else tasks.leave()
        }
    }
    Glass {
        anchors.fill: parent
        anchors.bottomMargin: 8
    }
    ListView {
        id: cards
        visible: !root.listing
        anchors.fill: parent
        anchors.margins: 10
        anchors.bottomMargin: 18
        orientation: ListView.Horizontal
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: visible ? root.rows.length : 0
        ScrollBar.horizontal: ScrollBar {}
        WheelHandler {
            onWheel: event => cards.contentX = Math.max(0, Math.min(cards.contentWidth-cards.width,
                cards.contentX - Math.sign(event.angleDelta.y) * 240))
        }
        delegate: Item {
            id: card
            required property int index
            property var win: root.rows[index] || ({})
            property int handle: win.id || 0
            property string shot: ""
            onWinChanged: if(request) request.restart()
            Timer {
                interval: 900; repeat: true
                running: card.visible && card.handle > 0 && (point.hovered || !card.shot)
                onTriggered: request.restart()
            }
            width: Math.min(240,cards.width)
            height: cards.height
            onHandleChanged: {
                shot=""
                if(request) request.restart()
                if(point && point.hovered && locate) locate.restart()
            }
            Timer {
                id: request; interval: 90; running: true
                onTriggered: if(card.handle && card.x+card.width > cards.contentX &&
                    card.x < cards.contentX+cards.width) tasks.preview(card.handle)
            }
            Connections {
                target: tasks
                function onCaptured(id,url) { if(id===card.handle) card.shot=url }
            }
            Connections {
                target: cards
                function onContentXChanged() { if(!card.shot) request.restart() }
            }
            Rectangle {
                anchors.fill: parent; anchors.margins: 4; radius: 7
                color: root.cycling ? (root.cursor===card.index ? "#262f5684" : "#55081020") :
                       point.hovered ? "#32ffffff" : "#55081020"
                border.width: root.cycling && root.cursor===card.index ? 3 : 1
                border.color: root.cycling ? (root.cursor===card.index ? "#a3d8ff" : "#22ffffff") : card.win.active ? "#a6ffffff" : "#22ffffff"
                HoverHandler {
                    id: point
                    onHoveredChanged: {
                        if(hovered) locate.restart()
                        else { locate.stop(); tasks.unlocate(card.handle) }
                    }
                }
                Timer {
                    id: locate; interval: 140
                    onTriggered: if(point.hovered && !root.cycling) tasks.locate(card.handle)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.activate(card.handle)
                }
                Image {
                    x: 10; y: 8; width: 20; height: 20
                    source: "image://theme/"+encodeURIComponent(card.win.icon || root.app.icon || "application-x-executable")
                }
                Text {
                    x: 36; y: 9; width: parent.width-70
                    color: "white"; font.pixelSize: 13; elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: card.win.title || ""
                }
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 4; y: 4
                    visible: !root.cycling
                    width: 28; height: 28; radius: 6
                    color: closeArea.containsMouse ? "#dd4455" : "transparent"
                    Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 20; color: "white" }
                    MouseArea {
                        id: closeArea; anchors.fill: parent; hoverEnabled: true
                        onClicked: tasks.act(card.handle,"close")
                    }
                }
                Item {
                    x: 6; y: 36; width: parent.width-12; height: parent.height-42
                    Image {
                        anchors.centerIn: parent; width: 52; height: 52
                        source: "image://theme/"+encodeURIComponent(card.win.icon || root.app.icon || "application-x-executable")
                        visible: thumbnail.status !== Image.Ready
                    }
                    Image {
                        id: thumbnail
                        anchors.fill: parent; fillMode: Image.PreserveAspectFit
                        cache: false; source: card.shot
                    }
                }
            }
        }
    }
    component ActionRow: Rectangle {
        property string label
        property string symbol
        signal chosen()
        width: parent.width; height: 38; radius: 6
        color: area.containsMouse ? "#1fffffff" : "transparent"
        Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: parent.symbol; color: "#d1b5ff" }
        Text {
            x: 38; width: parent.width-46; anchors.verticalCenter: parent.verticalCenter
            text: parent.label; textFormat: Text.PlainText
            color: parent.enabled ? "#eef6ff" : "#8292ae"; elide: Text.ElideRight
        }
        MouseArea {
            id: area; anchors.fill: parent; hoverEnabled: true
            onClicked: parent.chosen()
        }
    }
    Column {
        visible: root.listing
        x: 10; y: 10; width: parent.width-20
        ListView {
            id: list; width: parent.width; height: Math.max(0,root.height-(root.movable ? 198 : 160))
            model: root.listing ? root.rows.length : 0
            clip: true; boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}
            delegate: ActionRow {
                required property int index
                property var win: root.rows[index] || ({})
                width: list.width
                label: win.title || ""
                symbol: win.active ? "✓" : (win.minimized ? "–" : "•")
                onChosen: root.activate(win.id)
            }
        }
        Rectangle {
            width: parent.width; height: 1; color: "#38ffffff"
            Text {
                visible: !!root.pinError
                text: root.pinError; color: "#ffbfba"; font.pixelSize: 12
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.movable ? 154 : 116
            }
        }
        ActionRow {
            label: root.labels.newWindow; symbol: "+"; enabled: !!root.app.key
            onChosen: {
                let key=root.app.key
                tasks.hide()
                let error=backend.newWindow(key)
                if(error) console.warn(error)
            }
        }
        ActionRow {
            label: root.pinned ? root.labels.unpin : root.labels.pin
            symbol: root.pinned ? "−" : "+"
            enabled: !!root.app.key
            onChosen: root.editPin(root.pinned ? "unpin" : "pin")
        }
        Row {
            visible: root.movable; width: parent.width
            ActionRow {
                width: parent.width/2; label: root.labels.left; symbol: "‹"
                enabled: root.app.pinIndex > 0
                onChosen: root.editPin("left")
            }
            ActionRow {
                width: parent.width/2; label: root.labels.right; symbol: "›"
                enabled: root.app.pinIndex < tasks.pinKeys.length-1
                onChosen: root.editPin("right")
            }
        }
        ActionRow {
            label: root.labels.closeAll; symbol: "×"; enabled: root.rows.length>0
            onChosen: {
                let ids=root.rows.map(w => w.id)
                tasks.hide()
                ids.forEach(id => tasks.act(id,"close"))
            }
        }
    }
}
