// NicxPlayer startup splash (2026-12-02), about 1.9 s:
//   0.00-0.60 s  the ground and the aurora glows fade up; the mark springs in from 60 %
//                with a small turn;
//   0.25-0.95 s  a ring of light leaves the mark and widens out;
//   0.45-1.10 s  "NicxPlayer" rises in under the mark, one letter after another;
//   1.35-1.90 s  the wordmark fades, the mark glides into its place on the home page
//                (HomePage's heroMark, `target`) and the splash dissolves into the page.
// A click or a key skips: the splash fades out in 0.2 s.
//
// One clock (`ms`) drives every frame: each property is a function of it, so a probe
// can stop the clock and sample any moment. Nothing keeps running afterwards: Main.qml
// unloads the item on `finished`.
//
// The software scene graph (the default interface renderer) has no shader effects, so
// this is only Image, Rectangle, Text, opacity and transforms.
//
// The interface matches the old DuskIntro that Main.qml was written for: target,
// skipText, musicClock / followMusic (unused: there is no startup music), ms, running,
// dismissing, frames, worstFrameMs, start(), dismiss(), frame(), revealHome(), finished().
import QtQuick

Item {
    id: intro
    // The home page's mark in this item's coordinates; Main.qml refreshes it on `frame`.
    property rect target: Qt.rect(width / 2 - 28, height * 0.2, 56, 56)
    property string skipText: ""
    property var musicClock: null
    property bool followMusic: false
    property real ms: 0
    property bool running: false
    property bool dismissing: false
    property int frames: 0
    property real worstFrameMs: 0
    readonly property real total: 1900
    signal frame()
    signal revealHome()
    signal finished()

    // --- curves -----------------------------------------------------------
    function clamp01(v) { return Math.max(0, Math.min(1, v)) }
    function seg(a, b) { return clamp01((ms - a) / (b - a)) }
    function outCubic(t) { return 1 - Math.pow(1 - t, 3) }
    function inOutCubic(t) { return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2 }
    // A damped spring that overshoots about 6 % once (0 -> 1).
    function spring(t) { return t >= 1 ? 1 : 1 - Math.exp(-6.5 * t) * Math.cos(9.5 * t) }

    // --- clock --------------------------------------------------------------
    property real lastTick: 0
    function start() {
        if (running) return
        running = true
        lastTick = Date.now()
        clock.start()
    }
    function dismiss() {
        if (dismissing) return
        dismissing = true
        intro.revealHome()
        fadeOut.start()
    }
    NumberAnimation {
        id: clock
        target: intro; property: "ms"
        from: 0; to: intro.total
        duration: intro.total
        onFinished: { intro.revealHome(); intro.running = false; intro.finished() }
    }
    onMsChanged: {
        const now = Date.now()
        if (frames > 0) worstFrameMs = Math.max(worstFrameMs, now - lastTick)
        lastTick = now
        frames++
        frame()
    }
    // Skip: everything fades together.
    NumberAnimation {
        id: fadeOut
        target: intro; property: "opacity"; to: 0
        duration: 200
        onFinished: { clock.stop(); intro.running = false; intro.finished() }
    }

    // --- input: a click or a key skips; dragging moves the window --------------
    focus: true
    Keys.onPressed: event => { intro.dismiss(); event.accepted = true }
    TapHandler { onTapped: intro.dismiss() }
    DragHandler {
        target: null
        onActiveChanged: if (active && intro.Window.window) intro.Window.window.startSystemMove()
    }

    // --- scene ------------------------------------------------------------------
    // How far the hand-off is (the last 0.55 s).
    readonly property real handoff: inOutCubic(seg(1350, 1900))
    readonly property bool flies: target.width >= 4

    // Ground and glows: a cover over the page that dissolves during the hand-off.
    Item {
        anchors.fill: parent
        opacity: 1 - intro.handoff
        Rectangle { anchors.fill: parent; color: Theme.bgOuter; radius: Theme.rWindow }
        Item {
            anchors.fill: parent
            clip: true
            opacity: intro.outCubic(intro.seg(0, 700))
            readonly property real span: Math.max(width, height)
            readonly property real grow: 0.9 + 0.1 * intro.outCubic(intro.seg(0, 1400))
            Image {
                source: "aurora-violet.png"
                width: parent.span * 1.1 * parent.grow; height: width
                x: parent.width * 0.32 - width / 2; y: parent.height * 0.30 - height / 2
                opacity: 0.7
                smooth: true
            }
            Image {
                source: "aurora-cyan.png"
                width: parent.span * 0.9 * parent.grow; height: width
                x: parent.width * 0.72 - width / 2; y: parent.height * 0.62 - height / 2
                opacity: 0.45
                smooth: true
            }
        }
    }

    // Where the mark rests in the middle of the splash, and where it ends.
    readonly property real restSize: 112
    readonly property real restX: width / 2 - restSize / 2
    readonly property real restY: height / 2 - restSize / 2 - 30

    // The ring of light.
    Rectangle {
        readonly property real t: intro.outCubic(intro.seg(250, 950))
        width: intro.restSize * (1 + 1.6 * t); height: width
        radius: width / 2
        x: intro.width / 2 - width / 2
        y: intro.restY + intro.restSize / 2 - height / 2
        color: "transparent"
        border.width: 2
        border.color: Theme.accent
        opacity: intro.ms < 250 ? 0 : 0.7 * (1 - t)
    }

    // The mark.
    Image {
        id: mark
        source: Theme.logoImage
        sourceSize.width: 224; sourceSize.height: 224
        smooth: true
        mipmap: true
        readonly property real inT: intro.spring(intro.seg(0, 750))
        readonly property real h: intro.handoff
        readonly property real size: intro.flies
            ? intro.restSize + (intro.target.width - intro.restSize) * h
            : intro.restSize * (1 - 0.3 * h)
        width: size; height: size
        x: intro.flies ? intro.restX + (intro.target.x - intro.restX) * h : intro.width / 2 - size / 2
        y: intro.flies ? intro.restY + (intro.target.y - intro.restY) * h : intro.restY + (intro.restSize - size) / 2
        opacity: Math.min(1, intro.seg(0, 260) * 1.4) * (intro.flies ? 1 : 1 - h)
        scale: 0.6 + 0.4 * inT
        rotation: -14 * (1 - inT)
    }

    // The wordmark, letter by letter.
    Row {
        id: word
        anchors.horizontalCenter: parent.horizontalCenter
        y: intro.restY + intro.restSize + 26
        opacity: 1 - intro.outCubic(intro.seg(1300, 1550))
        Repeater {
            model: ["N", "i", "c", "x", "P", "l", "a", "y", "e", "r"]
            Text {
                required property string modelData
                required property int index
                readonly property real t: intro.spring(intro.seg(450 + index * 45, 950 + index * 45))
                text: modelData
                color: index < 4 ? Theme.t1 : Theme.t2
                font.family: Theme.fontDisplay
                font.pixelSize: 34
                font.weight: index < 4 ? Font.Bold : Font.Medium
                font.letterSpacing: -0.6
                opacity: intro.clamp01(t * 1.3)
                transform: Translate { y: 18 * (1 - t) }
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        text: intro.skipText
        color: Theme.t3
        font.family: Theme.fontUi
        font.pixelSize: Theme.fsSmall
        opacity: 0.8 * intro.seg(500, 900) * (1 - intro.handoff)
    }
}
