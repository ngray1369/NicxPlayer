import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

// The window background (NicxPlayer Aurora, 2026-12-02): a flat ink ground with three
// soft glows (violet, cyan, rose). The glows are pre-dithered PNGs (aurora-*.png, tools/qt_probe/make-nicxplayer-aurora.py), so
// the dark falloff does not band the way a QML RadialGradient did (G1.2).
//
// Two renderers (InterfaceRenderer.h):
//   * software (the default): Images and Rectangles only. The native window is opaque
//     there (Main.qml), so a rectangular clip is enough. The glows hold still: moving
//     them would make the CPU repaint the whole window every frame.
//   * GPU: the glows are masked to the window's rounded corners with a MultiEffect and
//     drift very slowly while `animate` is true (Main.qml: a plain page, no source
//     open, the window active) and reduced motion is off. A continuously animating
//     window redraws every vsync, which during capture would keep OBS game capture on
//     the UI and cost GPU time, so it never drifts while a picture is shown.
//
// Theme.backdropLevel: 0 no glow, 1 the default, 2 stronger (设置 → 外观).
Item {
    id: backdrop
    property int radius: Theme.rWindow
    property color strokeColor: Theme.stroke
    property bool animate: false
    property bool softwareRendering: typeof vySoftwareUi !== "undefined" && vySoftwareUi
    readonly property real glowStrength: Theme.backdropLevel <= 0 ? 0 : Theme.backdropLevel === 1 ? 0.55 : 0.9
    readonly property bool drifting: animate && !softwareRendering && !Theme.reduced && glowStrength > 0 && visible

    // Ground.
    Rectangle {
        anchors.fill: parent
        visible: backdrop.softwareRendering
        color: Theme.bgOuter
        radius: backdrop.radius
    }
    Loader {
        anchors.fill: parent
        active: !backdrop.softwareRendering
        sourceComponent: Shape {
            preferredRendererType: Shape.GeometryRenderer
            layer.enabled: true
            layer.samples: 4
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: Theme.bgOuter
                PathRectangle {
                    x: 0.5; y: 0.5
                    width: backdrop.width - 1; height: backdrop.height - 1
                    radius: backdrop.radius
                }
            }
        }
    }

    // The glows. Drawn directly (clipped) in software; off screen and masked on the GPU.
    Item {
        id: glows
        anchors.fill: parent
        clip: backdrop.softwareRendering
        visible: backdrop.softwareRendering && backdrop.glowStrength > 0
        opacity: backdrop.softwareRendering ? backdrop.glowStrength : 1
        layer.enabled: !backdrop.softwareRendering
        // Phase 0..1 of the slow drift; each glow follows its own Lissajous path.
        property real t: 0.15
        NumberAnimation on t {
            running: backdrop.drifting
            from: 0.15; to: 1.15
            duration: 42000
            loops: Animation.Infinite
        }
        readonly property real a: t * Math.PI * 2
        readonly property real span: Math.max(width, height)

        Image {
            source: "aurora-violet.png"
            width: glows.span * 1.15; height: width
            x: glows.width * (0.18 + 0.06 * Math.sin(glows.a)) - width / 2
            y: glows.height * (-0.10 + 0.07 * Math.cos(glows.a)) - height / 2
            opacity: 0.95
            smooth: true
            asynchronous: true
        }
        Image {
            source: "aurora-cyan.png"
            width: glows.span * 0.95; height: width
            x: glows.width * (0.92 + 0.05 * Math.cos(glows.a * 2)) - width / 2
            y: glows.height * (0.02 + 0.08 * Math.sin(glows.a)) - height / 2
            opacity: 0.55
            smooth: true
            asynchronous: true
        }
        Image {
            source: "aurora-rose.png"
            width: glows.span * 0.9; height: width
            x: glows.width * (0.68 + 0.08 * Math.sin(glows.a + 1.3)) - width / 2
            y: glows.height * (1.08 + 0.05 * Math.cos(glows.a * 2 + 0.4)) - height / 2
            opacity: 0.32
            smooth: true
            asynchronous: true
        }
    }

    // GPU: mask the glows to the rounded window, then the 1px stroke on top.
    Loader {
        anchors.fill: parent
        active: !backdrop.softwareRendering
        sourceComponent: Item {
            Rectangle {
                id: glowMask
                anchors.fill: parent
                radius: backdrop.radius
                color: "white"
                visible: false
                layer.enabled: true
            }
            MultiEffect {
                anchors.fill: parent
                source: glows
                maskEnabled: true
                maskSource: glowMask
                opacity: backdrop.glowStrength
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.d(400) } }
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.GeometryRenderer
                layer.enabled: true
                layer.samples: 4
                ShapePath {
                    strokeWidth: 1
                    strokeColor: backdrop.strokeColor
                    fillColor: "transparent"
                    PathRectangle {
                        x: 0.5; y: 0.5
                        width: backdrop.width - 1; height: backdrop.height - 1
                        radius: backdrop.radius
                    }
                }
            }
        }
    }

    // Software: the stroke.
    Rectangle {
        anchors.fill: parent
        visible: backdrop.softwareRendering
        color: "transparent"
        radius: backdrop.radius
        border.width: 1
        border.color: backdrop.strokeColor
    }
}
