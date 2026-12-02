import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
// NicxPlayer button (Aurora, 2026-12-02).
//   primary: the violet -> cyan gradient with white ink; on hover it lifts 1px and a
//            soft accent halo fades in behind it.
//   default: a tinted surface with a hairline and a lit top edge.
//   ghost:   text only until hovered.
// Every variant squashes on press with the spring curve. The lift and the halo are
// transforms / siblings, so the button never changes the size its layout gave it.
Rectangle {
    id: btn
    property string text: ""
    property bool primary: false
    property bool ghost: false
    property bool danger: false
    property bool icon: false
    property string glyph: ""
    // A Lucide name from IconData.js; drawn before the text with the design's 7px gap.
    property string iconName: ""
    // A chevron (or any icon) after the text: the design's dropdown buttons.
    property string trailingIcon: ""
    // Hover tooltip, for icon-only buttons.
    property string tip: ""
    // Long labels (a file name in the source button) elide in the middle.
    property int maxTextWidth: 0
    // Font-size override: 0 means Theme.fsBody, the normal button size. Narrow
    // containers (the 100px rail's account block) need a smaller size for a short
    // label, and changing VButton globally would resize every button, so this is per
    // instance.
    property int fontSize: 0
    signal clicked()

    readonly property bool hovered: hover.hovered
    implicitWidth: icon ? Theme.ctlHeight : (Math.min(label.implicitWidth, maxTextWidth > 0 ? maxTextWidth : label.implicitWidth)
        + (iconName.length ? 25 : 0) + (trailingIcon.length ? 19 : 0) + (primary ? 30 : 24))
    implicitHeight: Theme.ctlHeight
    radius: Theme.rCtl
    color: primary ? (enabled ? Theme.primaryFill : Theme.card3)
         : danger && hover.hovered ? Qt.rgba(Theme.err.r, Theme.err.g, Theme.err.b, 0.14)
         : ghost ? (hover.hovered ? Theme.tint(0.06) : "transparent")
         : (hover.hovered ? Theme.card3 : Theme.card2)
    border.width: ((primary && enabled) || ghost) ? 0 : 1
    border.color: (primary && !enabled) ? Theme.stroke
                : danger && hover.hovered ? Qt.rgba(Theme.err.r, Theme.err.g, Theme.err.b, 0.45)
                : (hover.hovered ? Theme.tint(0.16) : Theme.stroke2)
    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
    Behavior on border.color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
    // A disabled button reads as such while keeping disabled primary labels legible.
    opacity: enabled ? 1.0 : (primary ? 0.78 : 0.45)
    scale: tap.pressed ? Theme.pressScale : 1.0
    Behavior on scale { NumberAnimation { duration: Theme.d(420); easing.bezierCurve: Theme.spring } }
    property real lift: primary && hover.hovered && !tap.pressed && enabled ? -1 : 0
    Behavior on lift { NumberAnimation { duration: Theme.d(260); easing.bezierCurve: Theme.easeOut } }
    transform: Translate { y: btn.lift }

    // Primary halo: three widening rounded rings of the accent glow, faded in on hover.
    Item {
        z: -1
        anchors.fill: parent
        visible: btn.primary && opacity > 0
        opacity: hover.hovered && btn.enabled ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(240) } }
        Repeater {
            model: [{ g: 3, a: 0.28 }, { g: 6, a: 0.14 }, { g: 10, a: 0.07 }]
            Rectangle {
                required property var modelData
                anchors.fill: parent
                anchors.margins: -modelData.g
                anchors.topMargin: -modelData.g + 2
                anchors.bottomMargin: -modelData.g - 2
                radius: btn.radius + modelData.g
                color: Qt.rgba(1, 1, 1, modelData.a * 0.35)
            }
        }
    }

    // The accent gradient fill of a primary button.
    VAccentFill {
        anchors.fill: parent
        radius: parent.radius
        visible: btn.primary && btn.enabled && Theme.accentGradient
    }
    // Hover brightening over the gradient.
    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        visible: btn.primary
        color: "white"
        opacity: hover.hovered && !Theme.accentWhite ? 0.10 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durFast) } }
    }
    // Lit top edge.
    Rectangle {
        visible: !btn.ghost
        anchors.left: parent.left; anchors.right: parent.right
        anchors.leftMargin: btn.radius; anchors.rightMargin: btn.radius
        anchors.top: parent.top; anchors.topMargin: 1
        height: 1
        color: btn.primary ? Qt.rgba(1, 1, 1, 0.6) : Theme.sheen
    }

    Row {
        id: content
        anchors.centerIn: parent
        spacing: 7
        VIcon {
            visible: btn.iconName.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: btn.iconName
            color: label.color
        }
        Text {
            id: label
            visible: text.length > 0
            width: Math.max(0, Math.min(implicitWidth, btn.maxTextWidth > 0 ? btn.maxTextWidth : implicitWidth,
                btn.width - (btn.primary ? 30 : 24) - (btn.iconName.length ? 25 : 0) - (btn.trailingIcon.length ? 19 : 0)))
            elide: Text.ElideMiddle
            anchors.verticalCenter: parent.verticalCenter
            text: btn.glyph.length > 0 ? btn.glyph + (btn.text.length > 0 ? "  " + btn.text : "") : btn.text
            color: btn.primary ? (btn.enabled ? Theme.primaryInk : Theme.t3)
                 : (btn.danger && hover.hovered ? Theme.err : (btn.ghost && !hover.hovered ? Theme.t2 : Theme.t1))
            Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
            font.family: Theme.fontUi
            font.pixelSize: btn.fontSize > 0 ? btn.fontSize : Theme.fsBody
            font.weight: btn.primary ? Font.DemiBold : Font.Medium
            font.variableAxes: btn.primary ? Theme.axesDemiBold : ({})
        }
        VIcon {
            visible: btn.trailingIcon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            name: btn.trailingIcon
            size: 12
            color: Theme.t3
        }
    }
    ToolTip.visible: (tip.length > 0 || label.truncated) && hover.hovered
    ToolTip.delay: 500
    ToolTip.text: tip.length > 0 ? tip : label.text
    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; gesturePolicy: TapHandler.WithinBounds; onTapped: btn.clicked() }
}
