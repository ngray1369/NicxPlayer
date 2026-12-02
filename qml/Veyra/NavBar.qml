// NicxPlayer top bar (Aurora, 2026-12-02): the permanent title bar and page switcher on
// every page except Live and fullscreen, where the hover dock (TopDock.qml) stays.
// Left: the mark and the NicxPlayer wordmark (back to Home). Centre: the pages, with
// one indicator that springs between them. Right: the engine status chip and the
// window buttons. Dragging the bar moves the window; a double click maximizes, as a
// title bar would.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: bar
    required property string currentPage
    property bool maximized: false
    signal requestPage(string page)
    signal requestMinimize()
    signal requestMaximize()
    signal requestClose()
    signal requestMove()

    height: 48
    // Narrow windows (and long translations): tighter tabs, then icons only; the
    // status chip drops its word first.
    readonly property bool compact: width < 940
    readonly property bool iconsOnly: width < 780
    readonly property bool lampText: width >= 980

    readonly property var items: [
        { id: "home", label: qsTr("首页"), icon: "home" },
        { id: "min", label: qsTr("直播"), icon: "tv" },
        { id: "pro", label: qsTr("增强", "page"), icon: "sparkles" },
        { id: "lib", label: qsTr("媒体库"), icon: "film" },
        { id: "trophy", label: qsTr("奖杯"), icon: "trophy" },
        { id: "set", label: qsTr("设置"), icon: "settings" }
    ]

    // Bottom hairline, fading out at both ends.
    Rectangle {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.2; color: Theme.stroke2 }
            GradientStop { position: 0.8; color: Theme.stroke2 }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    DragHandler { target: null; onActiveChanged: if (active) bar.requestMove() }
    TapHandler { onDoubleTapped: bar.requestMaximize() }

    // Brand: mark + wordmark. The mark tilts and grows a little under the pointer.
    Item {
        id: brand
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: brandRow.implicitWidth
        height: 32
        Row {
            id: brandRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            Image {
                id: mark
                anchors.verticalCenter: parent.verticalCenter
                source: Theme.logoImage
                width: 24; height: 24
                sourceSize.width: 48; sourceSize.height: 48
                smooth: true
                mipmap: true
                rotation: brandHover.hovered ? -8 : 0
                scale: brandTap.pressed ? 0.9 : (brandHover.hovered ? 1.08 : 1)
                Behavior on rotation { NumberAnimation { duration: Theme.d(500); easing.bezierCurve: Theme.spring } }
                Behavior on scale { NumberAnimation { duration: Theme.d(500); easing.bezierCurve: Theme.spring } }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                visible: !bar.iconsOnly
                Text {
                    text: "Nicx"
                    color: Theme.t1
                    font.family: Theme.fontDisplay
                    font.pixelSize: 16
                    font.weight: Font.Bold
                    font.letterSpacing: -0.3
                }
                Text {
                    text: "Player"
                    color: brandHover.hovered ? Theme.t1 : Theme.t2
                    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                    font.family: Theme.fontDisplay
                    font.pixelSize: 16
                    font.weight: Font.Medium
                    font.letterSpacing: -0.3
                }
            }
        }
        HoverHandler { id: brandHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: brandTap; onTapped: bar.requestPage("home") }
    }

    // Page switcher: a capsule with one sliding indicator under the current page.
    Rectangle {
        id: nav
        objectName: "navbar-pages"
        anchors.verticalCenter: parent.verticalCenter
        readonly property real minX: brand.x + brand.width + 12
        readonly property real maxX: rightCluster.x - 10 - width
        x: Math.round(Math.max(minX, Math.min((bar.width - width) / 2, maxX)))
        width: navRow.implicitWidth + 8
        height: 36
        radius: height / 2
        color: Qt.rgba(Theme.card.r, Theme.card.g, Theme.card.b, 0.82)
        border.width: 1
        border.color: Theme.stroke

        readonly property Item currentItem: {
            for (let i = 0; i < navRepeater.count; ++i) {
                const it = navRepeater.itemAt(i)
                if (it && it.current) return it
            }
            return null
        }
        // The indicator: soft accent glass with a gradient hairline.
        Rectangle {
            id: indicator
            visible: nav.currentItem !== null
            x: nav.currentItem ? navRow.x + nav.currentItem.x : 4
            y: 4
            width: nav.currentItem ? nav.currentItem.width : 0
            height: nav.height - 8
            radius: height / 2
            color: Theme.card3
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.09)
            Behavior on x { NumberAnimation { duration: Theme.d(520); easing.bezierCurve: Theme.spring } }
            Behavior on width { NumberAnimation { duration: Theme.d(520); easing.bezierCurve: Theme.spring } }
            Rectangle {
                anchors.left: parent.left; anchors.right: parent.right
                anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius
                anchors.top: parent.top; anchors.topMargin: 1
                height: 1
                color: Qt.rgba(1, 1, 1, 0.07)
            }
        }
        Row {
            id: navRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                id: navRepeater
                model: bar.items
                delegate: Item {
                    id: navBtn
                    required property var modelData
                    readonly property bool current: bar.currentPage === modelData.id
                    width: tabContent.implicitWidth + (bar.iconsOnly ? 22 : bar.compact ? 20 : 30)
                    height: 28
                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.05)
                        opacity: navHover.hovered && !navBtn.current ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.d(Theme.durFast) } }
                    }
                    Row {
                        id: tabContent
                        anchors.centerIn: parent
                        spacing: 7
                        scale: navTap.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
                        VIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: navBtn.modelData.icon
                            size: 15
                            color: navBtn.current ? Theme.t1 : (navHover.hovered ? Theme.t1 : Theme.t3)
                            Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                        }
                        Text {
                            visible: !bar.iconsOnly
                            anchors.verticalCenter: parent.verticalCenter
                            text: navBtn.modelData.label
                            color: navBtn.current || navHover.hovered ? Theme.t1 : Theme.t2
                            Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                            font.weight: navBtn.current ? Font.DemiBold : Font.Medium
                            font.variableAxes: navBtn.current ? Theme.axesDemiBold : Theme.axesMedium
                        }
                    }
                    HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { id: navTap; onTapped: bar.requestPage(navBtn.modelData.id) }
                    ToolTip.visible: bar.iconsOnly && navHover.hovered
                    ToolTip.delay: 400
                    ToolTip.text: modelData.label
                }
            }
        }
    }

    // Engine status chip and window buttons.
    Row {
        id: rightCluster
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Item { width: 1; height: 1 }
        Rectangle {
            id: lamp
            anchors.verticalCenter: parent.verticalCenter
            width: lampRow.implicitWidth + 20
            height: 26
            radius: 13
            color: veyra.running ? Qt.rgba(0.204, 0.827, 0.6, 0.10) : Qt.rgba(1, 1, 1, 0.04)
            border.width: 1
            border.color: veyra.running ? Qt.rgba(0.204, 0.827, 0.6, 0.28) : Theme.stroke
            Behavior on color { ColorAnimation { duration: Theme.d(300) } }
            Behavior on border.color { ColorAnimation { duration: Theme.d(300) } }
            Row {
                id: lampRow
                anchors.centerIn: parent
                spacing: 7
                VDot {
                    anchors.verticalCenter: parent.verticalCenter
                    off: !veyra.running; warn: veyra.captureRecovering
                }
                Text {
                    visible: bar.lampText
                    anchors.verticalCenter: parent.verticalCenter
                    text: veyra.running ? qsTr("运行中") : qsTr("空闲")
                    color: veyra.running ? Theme.t1 : Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsSmall
                    font.weight: Font.Medium
                }
            }
            HoverHandler { id: lampHover }
            ToolTip.visible: lampHover.hovered && !bar.lampText
            ToolTip.text: veyra.running ? qsTr("运行中") : qsTr("空闲")
        }
        Item { width: 8; height: 1 }
        Repeater {
            model: [
                { id: "min", icon: "minus", tip: qsTr("最小化") },
                { id: "max", icon: "max", tip: bar.maximized ? qsTr("还原", "window") : qsTr("最大化") },
                { id: "close", icon: "x", tip: qsTr("关闭") }
            ]
            delegate: Rectangle {
                id: wbtn
                required property var modelData
                objectName: "navbar-window-" + modelData.id
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                width: 34; height: 30
                radius: 8
                color: whover.hovered ? (modelData.id === "close" ? Qt.rgba(0.984, 0.361, 0.431, 0.22) : Theme.card3) : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                scale: wtap.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: Theme.d(380); easing.bezierCurve: Theme.spring } }
                VIcon {
                    anchors.centerIn: parent
                    name: wbtn.modelData.icon
                    size: 13
                    color: whover.hovered && wbtn.modelData.id === "close" ? "#FF9AA6" : (whover.hovered ? Theme.t1 : Theme.t2)
                }
                HoverHandler { id: whover }
                ToolTip.visible: whover.hovered
                ToolTip.delay: 600
                ToolTip.text: modelData.tip
                TapHandler {
                    id: wtap
                    onTapped: {
                        if (wbtn.modelData.id === "min") bar.requestMinimize()
                        else if (wbtn.modelData.id === "max") bar.requestMaximize()
                        else bar.requestClose()
                    }
                }
            }
        }
    }
}
