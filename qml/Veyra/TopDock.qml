// The top dock, rebuilt from the design (index.html .dock-zone/.dock/.dock-handle
// and app.css's .dock* rules).
//
// Design facts this follows:
//   * a 12px hit zone plus a 44x4 grab handle at the very top;
//   * the dock itself is a black pill, 40px tall buttons with SVG icons and a
//     tooltip; a separate indicator slides behind the selected button;
//   * it drops in from above and retracts 450ms after the pointer leaves;
//   * `dockPinned` keeps it open (the design uses that state for the 16:9 frame).
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: dockRoot
    z: 40
    anchors.top: parent ? parent.top : undefined
    width: parent ? parent.width : 0
    height: 12 + 46 + 20

    required property string currentPage
    signal requestPage(string page)
    // Frameless window controls live in the capsule (user decision 2026-09-28).
    property bool maximized: false
    signal requestMinimize()
    signal requestMaximize()
    signal requestClose()
    signal requestMove()
    // The cinema pill's eye: shown on 极简 and in fullscreen, toggles the pill.
    property bool pillToggleVisible: false
    property bool pillHidden: false
    signal requestTogglePill()
    property bool controllerPanelAvailable: false
    property bool controllerPanelOpen: false
    signal requestControllerPanel()

    property bool opened: false
    // Mirrors st.dockPinned in the design: pinned stays open regardless of hover.
    property bool pinned: false
    // Review: holds one button's tooltip shown (--tip).
    property string forcedTip: ""
    // The pill's top edge, read by the motion probe (G0.5).
    readonly property real barY: bar.y

    // --- page definitions (order and tooltips from core.js) ---------------
    readonly property var items: [
        { id: "home", label: qsTr("首页"), icon: "home" },
        { id: "min", label: qsTr("直播"), icon: "tv" },
        { id: "pro", label: qsTr("增强", "page"), icon: "sparkles" },
        { id: "lib", label: qsTr("媒体库"), icon: "film" },
        { id: "trophy", label: qsTr("奖杯"), icon: "trophy" },
        { id: "set", label: qsTr("设置"), icon: "settings" }
    ].filter(item => item.id !== "exp" || Theme.featureExport)

    // .dock-zone { height:12px } and .dock-handle { 44x4, top:5 }
    Item {
        id: zone
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 12
        // Leaving the zone for anywhere but the dock retracts it (closeDock).
        HoverHandler { onHoveredChanged: if (hovered) dockRoot.open(); else if (!barHover.hovered) retract.restart() }
        // The top strip is the title bar: drag moves, double click maximizes.
        DragHandler { target: null; onActiveChanged: if (active) dockRoot.requestMove() }
        TapHandler { onDoubleTapped: dockRoot.requestMaximize() }
    }
    Rectangle {
        id: handle
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 5
        width: dockRoot.opened ? 18 : 44
        height: 4
        radius: 4
        color: Theme.tint(0.28)
        opacity: dockRoot.opened ? 0 : 1
        Behavior on width { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
        Behavior on opacity { NumberAnimation { duration: Theme.d(200) } }
        HoverHandler { onHoveredChanged: if (hovered) dockRoot.open() }
    }

    function open() { retract.stop(); if (!locked) opened = true }
    // Fullscreen lock (Ctrl+L): the pointer no longer brings the dock down.
    property bool locked: false
    // Retract 450ms after the pointer leaves, exactly like closeDock().
    Timer {
        id: retract
        interval: 450
        onTriggered: if (!dockRoot.pinned) dockRoot.opened = false
    }

    // .dock: black pill, radius 999, 1px hairline, heavy drop shadow.
    Rectangle {
        id: bar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: dockRoot.opened ? 8 : -56
        implicitWidth: content.implicitWidth + 20
        height: 42
        radius: 21
        color: Qt.rgba(0.051, 0.051, 0.078, 0.94)
        border.width: 1
        border.color: Theme.stroke2
        // Over the picture on the cinema page: cut out of the video window.
        objectName: "videoCover"
        property real coverRadius: 21
        // .dock { transform: translate(-50%,-120%); transition: transform .55s spring }
        Behavior on anchors.topMargin {
            NumberAnimation { duration: Theme.d(550); easing.bezierCurve: Theme.spring }
        }

        // Shield underlying controls (e.g. ProPage list/node toggle when the window
        // is narrow) from receiving clicks or wheel events that hit the dock capsule.
        MouseArea {
            id: barBlocker
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onPressed: mouse => mouse.accepted = true
            onWheel: wheel => wheel.accepted = true
            onDoubleClicked: dockRoot.requestMaximize()
        }
        HoverHandler {
            id: barHover
            onHoveredChanged: if (hovered) dockRoot.open(); else retract.restart()
        }
        // Dragging the capsule moves the window, as a title bar would.
        DragHandler {
            objectName: "dock-move"
            target: null
            grabPermissions: PointerHandler.CanTakeOverFromAnything
            onActiveChanged: if (active) dockRoot.requestMove()
        }

        RowLayout {
            id: content
            anchors.centerIn: parent
            spacing: 2

            // .dock .logo: 40x30, returns to the empty state.
            // M3: background .2s, :active scale .9 over .4s --spring.
            Item {
                implicitWidth: 52
                implicitHeight: 30
                scale: logoTap.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: logoHover.hovered ? Theme.dockHover : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                }
                Image {
                    anchors.centerIn: parent
                    source: Theme.logoImage
                    width: 22; height: 22
                    sourceSize.width: 44; sourceSize.height: 44
                    smooth: true
                    mipmap: true
                    rotation: logoHover.hovered ? -8 : 0
                    Behavior on rotation { NumberAnimation { duration: Theme.d(500); easing.bezierCurve: Theme.spring } }
                }
                HoverHandler { id: logoHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    id: logoTap
                    gesturePolicy: TapHandler.WithinBounds
                    onTapped: dockRoot.requestPage("home")
                }
            }

            // .dock-sep
            Rectangle { implicitWidth: 1; implicitHeight: 16; color: Theme.tint(0.14) }

            // Page buttons as text labels (nicx); the current page is filled.
            Row {
                id: itemsRow
                spacing: 2
                Repeater {
                    model: dockRoot.items
                    delegate: Rectangle {
                        id: btn
                        required property var modelData
                        readonly property bool current: dockRoot.currentPage === modelData.id
                        width: btnRow.implicitWidth + 24
                        height: 30
                        radius: height / 2
                        color: current ? Theme.card3 : (btnHover.hovered ? Qt.rgba(1, 1, 1, 0.06) : "transparent")
                        border.width: current ? 1 : 0
                        border.color: Qt.rgba(1, 1, 1, 0.09)
                        Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                        scale: btnTap.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.d(380); easing.bezierCurve: Theme.spring } }
                        Row {
                            id: btnRow
                            anchors.centerIn: parent
                            spacing: 6
                            VIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: btn.modelData.icon
                                size: 14
                                color: btn.current || btnHover.hovered ? Theme.t1 : Theme.t3
                            }
                            Text {
                                id: btnText
                                anchors.verticalCenter: parent.verticalCenter
                                text: btn.modelData.label
                                color: btn.current || btnHover.hovered ? Theme.t1 : Theme.t2
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsBody
                                font.weight: Font.Medium
                            }
                        }
                        HoverHandler { id: btnHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { id: btnTap; onTapped: dockRoot.requestPage(btn.modelData.id) }
                    }
                }
            }

            Rectangle { implicitWidth: 1; implicitHeight: 16; color: Theme.tint(0.14) }

            // Show / hide the cinema pill (field request 2026-10-01). Only where the pill lives.
            Item {
                objectName: "dock-pill-toggle"
                visible: dockRoot.pillToggleVisible
                implicitWidth: visible ? 32 : 0
                implicitHeight: 30
                scale: pillTap.pressed ? 0.86 : 1
                Behavior on scale { NumberAnimation { duration: Theme.d(450); easing.bezierCurve: Theme.spring } }
                VIcon {
                    anchors.centerIn: parent
                    name: dockRoot.pillHidden ? "eye" : "eyeoff"
                    color: Theme.dockFg
                    opacity: pillHover.hovered ? 1.0 : (Theme.light ? 0.72 : 0.45)
                }
                Rectangle {
                    objectName: "videoCover"
                    property real coverRadius: 7
                    readonly property bool on: pillHover.hovered
                    x: (parent.width - width) / 2
                    y: 38
                    width: pillTipText.implicitWidth + 18
                    height: pillTipText.implicitHeight + 10
                    radius: 7
                    color: Theme.popover
                    border.width: 1
                    border.color: Theme.light ? Theme.dockBorder : Theme.stroke2
                    opacity: on ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: Theme.d(150) } }
                    Text {
                        id: pillTipText
                        anchors.centerIn: parent
                        text: dockRoot.pillHidden ? qsTr("显示播放条") : qsTr("隐藏播放条")
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                    }
                }
                HoverHandler { id: pillHover; cursorShape: Qt.PointingHandCursor }
                TapHandler { id: pillTap; gesturePolicy: TapHandler.WithinBounds; onTapped: dockRoot.requestTogglePill() }
            }

            ControllerPanelButton {
                objectName: "controller-panel-dock"
                visible: dockRoot.controllerPanelAvailable
                icon: true
                iconName: "gamepad"
                ghost: !dockRoot.controllerPanelOpen
                tip: qsTr("手柄映射")
                onClicked: dockRoot.requestControllerPanel()
            }

            // GTA 6 Leonida map on Map Genie (user request 2026-11-30): toggles the
            // MapPopup window (main.cpp, vyMap); M does the same. Live page, no copied map data.
            Item {
                objectName: "dock-map"
                implicitWidth: 32
                implicitHeight: 30
                scale: mapTap.pressed ? 0.86 : 1
                Behavior on scale { NumberAnimation { duration: Theme.d(450); easing.bezierCurve: Theme.spring } }
                VIcon {
                    anchors.centerIn: parent
                    name: "map"
                    strokeWidth: 1.7
                    color: "#FFFFFF"
                    opacity: mapHover.hovered ? 1.0 : 0.45
                    Behavior on opacity { NumberAnimation { duration: Theme.d(200) } }
                }
                Rectangle {
                    objectName: "videoCover"
                    property real coverRadius: 7
                    readonly property bool on: mapHover.hovered
                    x: (parent.width - width) / 2
                    y: 38
                    width: mapTipText.implicitWidth + 18
                    height: mapTipText.implicitHeight + 10
                    radius: 7
                    color: Theme.popover
                    border.width: 1
                    border.color: Theme.stroke2
                    opacity: on ? 1 : 0
                    visible: opacity > 0
                    scale: on ? 1 : 0.85
                    transformOrigin: Item.Top
                    Behavior on opacity { NumberAnimation { duration: Theme.d(150) } }
                    Behavior on scale { NumberAnimation { duration: Theme.d(300); easing.bezierCurve: Theme.spring } }
                    Text {
                        id: mapTipText
                        anchors.centerIn: parent
                        text: qsTr("GTA 6 地图（%1 · Map Genie）").arg(veyra.shortcuts.map || qsTr("未设置"))
                        color: "#FFFFFF"
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                    }
                }
                HoverHandler { id: mapHover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    id: mapTap
                    onTapped: {
                        if (typeof vyMap !== "undefined" && vyMap) vyMap.toggle()
                        else Qt.openUrlExternally("https://mapgenie.io/grand-theft-auto-6/maps/leonida")
                    }
                }
            }

            // .dock-live: the engine-running lamp. Lit only when the engine really
            // reports running; no decorative lamp.
            Item {
                implicitWidth: 19
                implicitHeight: 30
                VDot { anchors.centerIn: parent; off: !veyra.running; warn: veyra.captureRecovering }
            }

            Rectangle { implicitWidth: 1; implicitHeight: 16; color: Theme.tint(0.14) }

            // Window controls: minimize, maximize/restore, close.
            Repeater {
                model: [
                    { id: "min", icon: "minus", tip: qsTr("最小化") },
                    { id: "max", icon: "max", tip: dockRoot.maximized ? qsTr("还原") : qsTr("最大化") },
                    { id: "close", icon: "x", tip: qsTr("关闭") }
                ]
                delegate: Item {
                    id: wbtn
                    required property var modelData
                    objectName: "window-" + modelData.id
                    implicitWidth: 30
                    implicitHeight: 30
                    scale: wtap.pressed ? 0.86 : 1
                    Behavior on scale { NumberAnimation { duration: Theme.d(450); easing.bezierCurve: Theme.spring } }
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: whover.hovered ? (wbtn.modelData.id === "close" ? Qt.rgba(0.92, 0.25, 0.25, Theme.light ? 0.16 : 0.22) : Theme.dockHover) : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                    }
                    VIcon {
                        anchors.centerIn: parent
                        name: wbtn.modelData.icon
                        size: 13
                        strokeWidth: Theme.light ? 1.8 : 1.7
                        color: whover.hovered && wbtn.modelData.id === "close" ? Theme.err : Theme.dockFg
                        opacity: whover.hovered ? 1.0 : (Theme.light ? 0.72 : 0.45)
                        Behavior on opacity { NumberAnimation { duration: Theme.d(200) } }
                    }
                    Rectangle {
                        objectName: "videoCover"
                        property real coverRadius: 7
                        readonly property bool on: whover.hovered
                        x: (wbtn.width - width) / 2
                        y: 38
                        width: wtipText.implicitWidth + 18
                        height: wtipText.implicitHeight + 10
                        radius: 7
                        color: Theme.popover
                        border.width: 1
                        border.color: Theme.light ? Theme.dockBorder : Theme.stroke2
                        opacity: on ? 1 : 0
                        visible: opacity > 0
                        scale: on ? 1 : 0.85
                        transformOrigin: Item.Top
                        Behavior on opacity { NumberAnimation { duration: Theme.d(150) } }
                        Behavior on scale { NumberAnimation { duration: Theme.d(300); easing.bezierCurve: Theme.spring } }
                        Text {
                            id: wtipText
                            anchors.centerIn: parent
                            text: wbtn.modelData.tip
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                        }
                    }
                    HoverHandler { id: whover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        id: wtap
                        gesturePolicy: TapHandler.WithinBounds
                        onTapped: {
                            if (wbtn.modelData.id === "min") dockRoot.requestMinimize()
                            else if (wbtn.modelData.id === "max") dockRoot.requestMaximize()
                            else dockRoot.requestClose()
                        }
                    }
                }
            }
        }
    }
}
