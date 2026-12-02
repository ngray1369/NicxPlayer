// Design tokens for the nicx interface (minimal dark, 2026-12-01; mockup at
// claude.ai/artifact/64ehfPw69Jev5qQkAykkSX). Every colour, radius and type size
// lives here so components never spell their own. Before the rebrand this file
// held the Veyra prototype's classic and dusk palettes (see git history).
pragma Singleton
import QtQuick

QtObject {
    // --- capture-only build ---------------------------------------------------
    // This build keeps the capture card, frame generation, the picture effects,
    // recording, instant replay and screenshots. The features below are removed
    // from the interface; their engine code is untouched. Setting one to true
    // brings its buttons, menus and shortcuts back. The matching C++ start-up
    // paths are switched in include/veyra/ui/CaptureOnly.h.
    readonly property bool featureFiles: false          // video files, playlists, URLs, drag and drop
    readonly property bool featureStreaming: false      // PS5 / PC / Xbox streaming
    readonly property bool featureScreen: false         // screen capture
    readonly property bool featureExport: false         // video and image export page
    readonly property bool featureVirtualCamera: false
    readonly property bool featureSubtitles: false      // subtitles and live translation
    readonly property bool featureBeauty: false         // beauty filter and portrait backgrounds
    readonly property bool featureUpdates: true         // update check and banner; shown only when the build sets NICX_UPDATE_REPO (veyra.updates.available)
    readonly property bool featureSponsor: false        // sponsor / donation panel
    readonly property bool featureStartupMusic: false

    // --- palette: nicx minimal dark (2026-12-01) --------------------------
    // One flat near-black ground, one accent, no gradients, glow or backdrop art.
    // paletteName / accentName / backdropLevel stay assignable (Main.qml binds the
    // saved preferences to them) but no longer change the look.
    property string paletteName: "nicx"
    readonly property bool dusk: false

    // --- surfaces ---------------------------------------------------------
    readonly property color card: "#121214"
    readonly property color card2: "#18181B"
    readonly property color card3: "#232327"
    readonly property color popover: "#18181B"
    readonly property color dialog: "#121214"
    readonly property color stroke: "#1F1F23"
    readonly property color stroke2: "#2A2A2F"
    readonly property color bgOuter: "#0A0A0B"
    readonly property color bgMid: "#0A0A0B"
    readonly property color bgInner: "#0A0A0B"
    readonly property color videoBlack: "#000000"
    // Dark neutrals some components spell out (the cinema pill, the node canvas).
    function shade(r, g, b, a) {
        return Qt.rgba(r / 255, g / 255, b / 255, a === undefined ? 1 : a)
    }

    // --- text -------------------------------------------------------------
    readonly property color t1: "#F4F4F5"
    readonly property color t2: "#A1A1AA"
    readonly property color t3: "#8A8A93"

    // --- accent and state -------------------------------------------------
    property string accentName: "blue"
    readonly property bool accentWhite: false
    readonly property color accent: "#5B8CFF"
    readonly property color accentInk: "#0A0A0B"
    readonly property color accentSoft: Qt.rgba(0.357, 0.549, 1, 0.14)
    readonly property color accentGlow: "transparent"
    // Primary buttons are white on black; the accent marks on / selected / focus.
    readonly property color primaryFill: "#F4F4F5"
    readonly property color primaryHover: "#FFFFFF"
    readonly property color primaryInk: "#0A0A0B"
    readonly property bool accentGradient: false
    readonly property color accentFrom: accent
    readonly property color accentTo: accent
    readonly property color accentFar: accent
    property int backdropLevel: 0
    readonly property string backdropImage: ""
    // The nicx mark: a light rounded square with a lowercase n (make-nicx-brand.py).
    readonly property string logoImage: "nicx-mark.png"
    readonly property string brandName: "nicx"
    readonly property color ok: "#34D399"
    readonly property color okGlow: Qt.rgba(0.204, 0.827, 0.6, 0.14)
    readonly property color warn: "#F5A524"
    readonly property color warnGlow: Qt.rgba(0.961, 0.647, 0.141, 0.14)
    readonly property color err: "#FF4D4D"
    readonly property color errGlow: Qt.rgba(1, 0.302, 0.302, 0.14)
    readonly property color exp: "#A1A1AA"
    readonly property color expSoft: Qt.rgba(1, 1, 1, 0.06)

    // --- geometry ---------------------------------------------------------
    // The video surface is never rounded: rounding crops the picture.
    readonly property int rWindow: 8
    readonly property int rCard: 12
    readonly property int rCtl: 8

    // --- motion (--spring / --spring-soft / --out) ------------------------
    // easing.bezierCurve takes whole cubic segments, six numbers each
    // [c1x, c1y, c2x, c2y, endX, endY], the last one ending at (1, 1). Any other
    // length is rejected and the animation silently runs linear (G0.5/G0.6 caught
    // the old four-number curves doing exactly that).
    // --spring and --spring-soft are CSS linear() functions: straight lines between
    // stops. A cubic with its control points at 1/3 and 2/3 of a line is that line,
    // so each stop becomes one segment and the curve matches the design exactly,
    // overshoot included. Stops without a position are spread evenly, as in CSS.
    // At most 10 segments: Qt 6.8.3 corrupts the heap when a BezierSpline curve of
    // 11+ segments is destroyed (reproduced in C++ with no QML, G1.1). --spring has
    // 12, so its 1.035@28.4% and .998@38.5% stops are dropped; the remaining line
    // stays within 0.007 of the design curve (veyra_qml_easing_tests checks 0.01).
    // Reduced motion (the design's .vy.reduced: every transition and animation at
    // 0s). Main.qml binds it to the saved setting or the --reduced-motion switch;
    // every duration in the app goes through d(), so one flag covers all of them.
    // Endless animations also stop on it: a zero-length loop would spin.
    property bool reduced: false
    function d(ms) { return reduced ? 0 : ms }

    readonly property int durFast: 150
    readonly property int durNormal: 240
    readonly property int durSlow: 450
    function linearEasing(stops) {
        var out = []
        for (var i = 1; i < stops.length; ++i) {
            var a = stops[i - 1], b = stops[i]
            out.push(a[0] + (b[0] - a[0]) / 3, a[1] + (b[1] - a[1]) / 3,
                     a[0] + (b[0] - a[0]) * 2 / 3, a[1] + (b[1] - a[1]) * 2 / 3,
                     b[0], b[1])
        }
        return out
    }
    // linear(0,.009,.035 2.1%,.141 4.4%,.723 12.9%,.938 16.7%,1.017 20.2%,1.043 24%,
    //        1.035 28.4%,.998 38.5%,.99 44.1%,1.001 60.7%,1)
    readonly property var spring: linearEasing([
        [0, 0], [0.0105, 0.009], [0.021, 0.035], [0.044, 0.141], [0.129, 0.723],
        [0.167, 0.938], [0.202, 1.017], [0.24, 1.043],
        [0.441, 0.99], [0.607, 1.001], [1, 1]])
    // linear(0,.02,.08 3.2%,.3 7.5%,.84 17%,1.01 25%,1.025 31%,1.004 45%,1)
    readonly property var springSoft: linearEasing([
        [0, 0], [0.016, 0.02], [0.032, 0.08], [0.075, 0.3], [0.17, 0.84],
        [0.25, 1.01], [0.31, 1.025], [0.45, 1.004], [1, 1]])
    // cubic-bezier(.2,.8,.2,1)
    readonly property var easeOut: [0.2, 0.8, 0.2, 1.0, 1.0, 1.0]

    // --- type (--f-ui / --f-mono and the .h1/.h2/.h3 scale) ---------------
    // --f-ui is "Geist", "Noto Sans SC", ...: Geist is not on this machine (D4), so
    // the design's own second choice, which is also what Edge rendered the reference
    // with. Noto Sans SC ships as a variable font; Qt 6.8.3 maps font.weight 600 to a
    // thin instance of it (500 and 700 are fine), so every DemiBold also sets the wght
    // axis directly (G1.3, tmp/.../min/Font.qml).
    // Per interface language (Qt.uiLanguage, set by the bridge): Japanese kana and kanji
    // and Traditional characters read best in their own Windows UI fonts.
    // Korean uses Windows' Hangul UI font instead of Simplified Chinese glyph fallback.
    // Segoe UI for Latin text (Windows' own UI face); the CJK languages keep the
    // fonts they read best in.
    readonly property string fontUi: Qt.uiLanguage === "ja" ? "Yu Gothic UI"
                                   : Qt.uiLanguage === "ko" ? "Malgun Gothic"
                                   : Qt.uiLanguage === "zh-TW" ? "Microsoft JhengHei UI"
                                   : Qt.uiLanguage === "zh" || Qt.uiLanguage === "zh-CN" ? "Noto Sans SC" : "Segoe UI"
    readonly property var axesDemiBold: ({ "wght": 600 })
    readonly property var axesMedium: ({ "wght": 500 })
    readonly property string fontMono: "Cascadia Mono"
    readonly property real fsEyebrow: 11
    readonly property real fsSmall: 12
    readonly property real fsBody: 13
    readonly property real fsH3: 15
    readonly property real fsH2: 18
    readonly property real fsH1: 28

    // --- component metrics from the CSS -----------------------------------
    readonly property int ctlHeight: 34      // buttons and pills
    readonly property int rowMinHeight: 38   // .row
    readonly property int switchWidth: 34    // .sw
    readonly property int switchHeight: 20
    readonly property int switchKnob: 16
    readonly property int sliderKnob: 14
    readonly property int tagHeight: 20
    readonly property int dialogWidth: 640
    readonly property int popoverMinWidth: 220
}
