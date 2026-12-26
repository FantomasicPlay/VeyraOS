import QtQuick

Canvas {
    id: icon
    required property string kind
    property int value: 0
    property bool off: false
    property bool charging: false
    property color ink: "#eef6ff"
    width: 22; height: 22
    onKindChanged: requestPaint()
    onValueChanged: requestPaint()
    onOffChanged: requestPaint()
    onChargingChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const c = getContext("2d")
        c.clearRect(0,0,width,height)
        c.save()
        c.scale(width/24,height/24)
        c.lineWidth=1.8
        c.lineJoin="round"
        c.lineCap="round"
        c.strokeStyle=ink
        c.fillStyle=ink
        if(kind==="wifi"){
            for(let i=0;i<3;i++){
                c.globalAlpha=off || value < i*33 ? 0.32 : 1
                c.beginPath()
                c.arc(12,19,5+4*i,Math.PI*1.24,Math.PI*1.76)
                c.stroke()
            }
            c.globalAlpha=1
            c.beginPath(); c.arc(12,19,1.5,0,Math.PI*2); c.fill()
            if(off){c.beginPath(); c.moveTo(4,4); c.lineTo(20,20); c.stroke()}
        } else if(kind==="mic"){
            c.beginPath(); c.roundedRect(9,2,6,12,3,3); c.stroke()
            c.beginPath(); c.arc(12,11,7,0,Math.PI); c.stroke()
            c.beginPath(); c.moveTo(12,18); c.lineTo(12,22)
            c.moveTo(9,22); c.lineTo(15,22); c.stroke()
            if(off){c.beginPath(); c.moveTo(3,3); c.lineTo(21,21); c.stroke()}
        } else if(kind==="audio"){
            c.beginPath(); c.moveTo(3,9); c.lineTo(7,9); c.lineTo(12,5)
            c.lineTo(12,19); c.lineTo(7,15); c.lineTo(3,15); c.closePath(); c.stroke()
            if(off || value<=0){
                c.beginPath(); c.moveTo(16,10); c.lineTo(21,15)
                c.moveTo(21,10); c.lineTo(16,15); c.stroke()
            } else {
                for(let r=5;r<=(value>45?9:5);r+=4){
                    c.beginPath(); c.arc(11,12,r,-0.73,0.73); c.stroke()
                }
            }
        } else if(kind==="battery"){
            c.beginPath(); c.roundedRect(1,6.5,19,11,2,2); c.stroke()
            c.fillRect(22,10,1.5,4)
            c.fillStyle=charging?"#64ebbb":(value<=15?"#ff8b89":ink)
            c.fillRect(3.5,9,14*value/100,6)
        } else if (kind === "power") {
            c.beginPath()
            c.arc(12,13,7.5,-Math.PI/3,Math.PI*4/3)
            c.stroke()
            c.beginPath()
            c.moveTo(12,3)
            c.lineTo(12,12)
            c.stroke()
        } else {
            c.beginPath(); c.roundedRect(1.5,5,21,14,2,2); c.stroke()
            for(let x=5;x<21;x+=3.5){
                c.fillRect(x,8,1.6,1.6); c.fillRect(x,11,1.6,1.6)
            }
            c.fillRect(7,15,10,1.5)
        }
        c.restore()
    }
}
