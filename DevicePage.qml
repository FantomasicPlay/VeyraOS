import "Labels.js" as Labels
import QtQuick
import QtQuick.Controls

Item {
    id: view
    readonly property var labels: Labels.catalog(panelPrefs.values.english)
    property string section: ""
    property string tab: ""
    property string pendingKey: ""
    property string pendingLabel: ""
    signal back()
    readonly property bool wifi: section === "wifi"
    readonly property bool bt: section === "bluetooth"
    readonly property bool sound: section === "sound"
    readonly property bool asking: pendingKey.length > 0
    readonly property string title: sound ? view.labels.sound : wifi ? "Wi-Fi" : bt ? "Bluetooth" : view.labels.profile
    readonly property string emptyText: ({
        sink: view.labels.outputEmpty,
        source: view.labels.inputEmpty,
        saved: view.labels.savedEmpty,
        nearby: view.labels.nearbyEmpty,
        bluetooth: view.labels.btEmpty,
        profiles: view.labels.profileEmpty
    })[tab] || ""
    readonly property string failure: systemInfo.deviceError === "change"
        ? (wifi ? view.labels.wifiFailed : view.labels.changeFailed)
        : sound ? view.labels.audioFailed
        : bt ? view.labels.btFailed
        : wifi ? view.labels.networkFailed
        : view.labels.profileFailed

    function open(name) {
        section = name
        load(sound ? "sink" : wifi ? "saved" : name)
    }
    function askDisableWifi() {
        section = "wifi"
        tab = "saved"
        pendingLabel = view.labels.wifiQuestion
        pendingKey = "disable-wifi"
    }
    function load(key) {
        pendingKey = ""
        tab = key
        systemInfo.loadDevices(tab, "")
    }
    function goBack() {
        if (pendingKey === "disable-wifi") {
            back()
            pendingKey = ""
        } else if (asking) pendingKey = ""
        else back()
    }
    function choose(entry) {
        if (asking || systemInfo.deviceBusy || (wifi && !online) || (!bt && entry.active)) return
        if (tab === "nearby") {
            if (systemInfo.networks()) backend.closeQuick()
            return
        }
        if (!entry.available) return
        if (wifi || (bt && (entry.key === "off" || entry.active))) {
            pendingLabel = entry.label
            pendingKey = entry.key
        } else systemInfo.loadDevices(tab, entry.key)
    }

    component LabelText: Text {
        color: "#eff5ff"
        font.pixelSize: 14
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Option: Button {
        id: option
        property bool chosen: false
        hoverEnabled: true
        height: 38
        opacity: enabled ? 1 : 0.6
        contentItem: LabelText {
            text: option.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 9
            color: option.down ? "#505d6790" : option.hovered ? "#32ffffff" :
                   option.chosen ? "#6655648a" : "#10ffffff"
            border.color: option.visualFocus ? "#e4d1ff" : option.chosen ? "#65ffffff" : "#1affffff"
        }
    }

    Row {
        id: tabs
        visible: (view.wifi || view.sound) && !view.asking
        width: parent.width
        spacing: 8
        Repeater {
            model: view.sound ? [view.labels.output, view.labels.input] : [view.labels.saved, view.labels.nearby]
            delegate: Option {
                required property int index
                required property string modelData
                readonly property string key: (view.sound ? ["sink","source"] : ["saved","nearby"])[index]
                width: (tabs.width-8)/2
                text: modelData
                chosen: view.tab === key
                onClicked: if (!chosen) view.load(key)
            }
        }
    }
    Item {
        x: 0; y: tabs.visible ? 48 : 0
        width: parent.width; height: parent.height-y-50
        visible: !view.asking
        ListView {
            id: list
            anchors.fill: parent
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: view.wifi && !view.online ? [] : systemInfo.deviceRows
            ScrollBar.vertical: ScrollBar {}
            delegate: Option {
                id: device
                required property var modelData
                width: list.width-6; height: 55
                chosen: modelData.active
                readonly property string titleText: view.tab==="profiles" ? Labels.message(view.labels,modelData.label) : modelData.label
                readonly property string detailText: view.tab==="nearby"
                    ? modelData.detail.replace(Labels.catalog(false).openWifi,view.labels.openWifi)
                    : Labels.message(view.labels,modelData.detail)
                Accessible.name: titleText + " " + detailText
                hoverEnabled: true
                focusPolicy: modelData.available ? Qt.StrongFocus : Qt.NoFocus
                onClicked: view.choose(modelData)
                ToolTip.visible: hovered && (nameText.truncated || view.tab === "nearby")
                ToolTip.text: view.tab === "nearby" ? view.labels.openNetworks : titleText
                ToolTip.delay: 450
                contentItem: Item {
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 9; width: parent.width-46; spacing: 2
                        LabelText {
                            id: nameText
                            width: parent.width
                            text: device.titleText
                        }
                        LabelText {
                            visible: !!text; width: parent.width
                            color: "#bdcde8"; font.pixelSize: 12
                            text: device.detailText
                        }
                    }
                    LabelText {
                        anchors.right: parent.right; anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: 18; color: "#dac4ff"
                        text: device.chosen ? "✓" : device.modelData.available || view.tab === "nearby" ? "›" : ""
                    }
                }
            }
        }
        LabelText {
            anchors.centerIn: parent
            width: parent.width-26
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: !list.count
            color: "#c5d6ef"
            text: view.wifi && systemInfo.radio < 0 ? view.labels.networkMissing :
                  view.wifi && !view.online ? view.labels.wifiHint :
                  systemInfo.deviceBusy ? view.labels.loading : systemInfo.deviceError ? view.failure : view.emptyText
        }
    }
    readonly property bool online: systemInfo.radio === 1
    Column {
        visible: view.asking
        anchors.centerIn: parent; width: parent.width; spacing: 14
        LabelText {
            width: parent.width; font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            text: view.pendingLabel
        }
        LabelText {
            width: parent.width; wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: view.pendingKey === "disable-wifi" ? view.labels.disconnectWarn : view.wifi ? view.labels.switchWarn
                            : view.labels.btWarn
        }
        Row {
            spacing: 8
            Option { width: (view.width-8)/2; text: view.labels.cancel; onClicked: view.goBack() }
            Option {
                width: (view.width-8)/2; chosen: true
                text: view.wifi && view.pendingKey !== "disable-wifi" ? view.labels.join : view.labels.disconnect
                onClicked: {
                    const key = view.pendingKey
                    view.pendingKey = ""
                    if (key === "disable-wifi") {
                        systemInfo.setWifi(false)
                        view.back()
                    } else if (key && (!view.wifi || view.online)) systemInfo.loadDevices(view.tab, key)
                }
            }
        }
    }
    Row {
        visible: !view.asking
        anchors.bottom: parent.bottom; width: parent.width; spacing: 8
        Option {
            text: view.labels.refresh
            width: (view.wifi || view.bt) ? 106 : view.width
            enabled: !systemInfo.deviceBusy
            onClicked: view.load(view.tab)
        }
        Option {
            visible: view.wifi || view.bt
            width: view.width-114
            text: view.bt ? view.labels.addDevice : view.labels.configure
            onClicked: if (view.bt ? systemInfo.bluetooth() : systemInfo.networks()) backend.closeQuick()
        }
    }
}
