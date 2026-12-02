// Design tokens for the NicxPlayer interface ("Aurora", 2026-12-02): a cool ink
// ground lit by slow violet / cyan glows (VBackdrop), a violet -> cyan accent
// gradient, larger radii and spring motion. Every colour, radius and type size lives
// here so components never spell their own. The 2026-12-01 minimal palette and the
// older classic / dusk palettes are in git history.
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

    // --- palette: NicxPlayer Aurora (2026-12-02) ----------------------------
    // paletteName / accentName / backdropLevel stay assignable (Main.qml binds the
    // saved preferences to them) but there is one look.
    property string paletteName: "aurora"
    readonly property bool dusk: false
    // Veyra 2.2.3 added light / classic palettes; NicxPlayer has one black look, so
    // these stay fixed (code merged from 2.2.3 reads them).
    readonly property bool light: false
    readonly property bool classic: true
    readonly property bool dark: true

    // --- surfaces ---------------------------------------------------------
    // The black theme (user's choice, 2026-12-02): the 2026-12-01 near-black neutrals.
    // Cards are opaque so text contrast does not depend on the optional glows.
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
    // The lit top edge cards and controls carry (a 1px inner highlight).
    readonly property color sheen: Qt.rgba(1, 1, 1, 0.05)
    // Dark neutrals some components spell out (the cinema pill, the node canvas).
    function shade(r, g, b, a) {
        return Qt.rgba(r / 255, g / 255, b / 255, a === undefined ? 1 : a)
    }
    // White overlay at alpha a (Veyra 2.2.3's ink tint; white on the black theme).
    function tint(a) { return Qt.rgba(1, 1, 1, a) }

    // --- top dock & floating playback bar (Veyra 2.2.3 tokens, black values) ---
    readonly property color dockBg: shade(0, 0, 0)
    readonly property color dockBorder: Qt.rgba(1, 1, 1, 0.1)
    readonly property color dockInd: shade(38, 38, 45)
    readonly property color dockHover: shade(26, 26, 31)
    readonly property color dockFg: "#FFFFFF"
    // Borders pre-blended against barBg: a low-alpha border over the transparent
    // window draws a dark halo (2.2.3 note).
    readonly property color barBg: Qt.rgba(0.071, 0.071, 0.078, 0.94)
    readonly property color barBorder: Qt.rgba(0.20, 0.20, 0.22, 0.94)
    readonly property color barPlayBg: "#FFFFFF"
    readonly property color barPlayFg: "#0A0A0B"
    readonly property color seekFill: "#FFFFFF"
    readonly property color seekThumb: "#FFFFFF"
    readonly property color seekThumbBorder: "transparent"

    // --- text -------------------------------------------------------------
    readonly property color t1: "#F4F4F5"
    readonly property color t2: "#A1A1AA"
    readonly property color t3: "#8A8A93"

    // --- accent and state -------------------------------------------------
    // Monochrome accent (user, 2026-12-02: no blue / violet): on, selected and focus
    // states are white on the black ground; primary buttons are white with black ink.
    property string accentName: "white"
    readonly property bool accentWhite: true
    readonly property color accent: "#F4F4F5"
    readonly property color accentInk: "#0A0A0B"
    readonly property color accentSoft: Qt.rgba(1, 1, 1, 0.10)
    readonly property color accentGlow: Qt.rgba(1, 1, 1, 0.16)
    readonly property color primaryFill: "#F4F4F5"
    readonly property color primaryHover: "#FFFFFF"
    readonly property color primaryInk: "#0A0A0B"
    readonly property bool accentGradient: false
    readonly property color accentFrom: "#F4F4F5"
    readonly property color accentTo: "#A1A1AA"
    readonly property color accentFar: "#71717A"
    property int backdropLevel: 0
    readonly property string backdropImage: ""
    // The nicx mark: a light rounded square with a lowercase n (make-nicx-brand.py);
    // brought back by the user's request on 2026-12-02 over the play-glyph mark.
    readonly property string logoImage: "nicx-mark.png"
    readonly property string brandName: "NicxPlayer"
    readonly property color ok: "#34D399"
    readonly property color okGlow: Qt.rgba(0.204, 0.827, 0.6, 0.16)
    readonly property color warn: "#FBBF24"
    readonly property color warnGlow: Qt.rgba(0.984, 0.749, 0.141, 0.16)
    readonly property color err: "#FB5C6E"
    readonly property color errGlow: Qt.rgba(0.984, 0.361, 0.431, 0.16)
    readonly property color exp: "#A1A1AA"
    readonly property color expSoft: Qt.rgba(1, 1, 1, 0.06)

    // --- controller button colours (Veyra 2.2.3 controller mapping pages) -----
    readonly property color padCross: "#6F9BE8"
    readonly property color padCircle: "#E86A6F"
    readonly property color padTriangle: "#4CC6A0"
    readonly property color padSquare: "#D58BD1"
    readonly property color padA: "#5CBF6A"
    readonly property color padB: "#E35B50"
    readonly property color padX: "#4C8DE6"
    readonly property color padY: "#E9C341"

    // --- geometry ---------------------------------------------------------
    // The video surface is never rounded: rounding crops the picture.
    readonly property int rWindow: 10
    readonly property int rCard: 14
    readonly property int rCtl: 9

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
    // Hover lift for cards and tiles (px) and the press squash for controls.
    readonly property real liftHover: 2
    readonly property real pressScale: 0.96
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
    // Headlines: Windows 11's display cut of Segoe UI; Windows 10 falls back to the
    // regular UI face. CJK languages keep their own UI fonts.
    readonly property string fontDisplay: fontUi === "Segoe UI" ? "Segoe UI Variable Display" : fontUi
    readonly property real fsEyebrow: 11
    readonly property real fsSmall: 12
    readonly property real fsBody: 13
    readonly property real fsH3: 15
    readonly property real fsH2: 18
    readonly property real fsH1: 30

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
