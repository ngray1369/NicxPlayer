// nicx top bar (2026-12-01): the permanent title bar and page switcher on every
// page except Live and fullscreen, where the hover dock (TopDock.qml) stays.
// Left: the mark and wordmark (back to Home). Centre: Home / Live / Enhance /
// Settings. Right: the engine lamp and the window buttons. Dragging the bar moves
// the window; a double click maximizes, as a title bar would.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: bar
    required property string currentPage
    property bool maximized: false
    signal requestPage(string page)
    signal requestMinimize()
    signal requestMaximize()
    signal requestClose()
    signal requestMove()

    height: 48
    color: Theme.bgOuter
    // Narrow windows (and long translations): tighter tabs, and the engine lamp
    // without its word; the tabs stay centred but never run into the brand or the
    // window buttons.
    readonly property bool compact: width < 880
    readonly property bool lampText: width >= 900

    readonly property var items: [
        { id: "home", label: qsTr("首页") },
        { id: "min", label: qsTr("直播") },
        { id: "pro", label: qsTr("增强", "page") },
        { id: "lib", label: qsTr("媒体库") },
        { id: "trophy", label: qsTr("奖杯") },
        { id: "set", label: qsTr("设置") }
    ]

    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: Theme.stroke }

    DragHandler { target: null; onActiveChanged: if (active) bar.requestMove() }
    TapHandler { onDoubleTapped: bar.requestMaximize() }

    // Brand: mark + wordmark.
    Item {
        id: brand
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        width: brandRow.implicitWidth
        height: 30
        Row {
            id: brandRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9
            Image {
                anchors.verticalCenter: parent.verticalCenter
                source: Theme.logoImage
                width: 22; height: 22
                sourceSize.width: 44; sourceSize.height: 44
                smooth: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.StyledText
                text: "nic<font color='" + Theme.accent + "'>x</font>"
                color: Theme.t1
                font.family: "Segoe UI"
                font.pixelSize: 17
                font.weight: Font.Bold
                font.letterSpacing: -0.6
            }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: bar.requestPage("home") }
    }

    // Page switcher: a segmented control, the current page filled.
    Rectangle {
        id: nav
        objectName: "navbar-pages"
        anchors.verticalCenter: parent.verticalCenter
        readonly property real minX: brand.x + brand.width + 12
        readonly property real maxX: rightCluster.x - 10 - width
        x: Math.round(Math.max(minX, Math.min((bar.width - width) / 2, maxX)))
        width: navRow.implicitWidth + 6
        height: 32
        radius: 9
        color: Theme.card
        border.width: 1
        border.color: Theme.stroke
        Row {
            id: navRow
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: bar.items
                delegate: Rectangle {
                    id: navBtn
                    required property var modelData
                    readonly property bool current: bar.currentPage === modelData.id
                    width: navText.implicitWidth + (bar.compact ? 16 : 28)
                    height: 26
                    radius: 6
                    color: current ? Theme.card3 : (navHover.hovered ? Theme.card2 : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.d(120) } }
                    Text {
                        id: navText
                        anchors.centerIn: parent
                        text: navBtn.modelData.label
                        color: navBtn.current || navHover.hovered ? Theme.t1 : Theme.t2
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        font.weight: Font.Medium
                    }
                    HoverHandler { id: navHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: bar.requestPage(navBtn.modelData.id) }
                }
            }
        }
    }

    // Engine lamp and window buttons.
    Row {
        id: rightCluster
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 7
            rightPadding: 12
            VDot {
                anchors.verticalCenter: parent.verticalCenter
                off: !veyra.running; warn: veyra.captureRecovering
                HoverHandler { id: lampHover }
                ToolTip.visible: lampHover.hovered && !bar.lampText
                ToolTip.text: veyra.running ? qsTr("运行中") : qsTr("空闲")
            }
            Text {
                visible: bar.lampText
                anchors.verticalCenter: parent.verticalCenter
                text: veyra.running ? qsTr("运行中") : qsTr("空闲")
                color: Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsSmall
            }
        }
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
                width: 34; height: 32
                radius: 6
                color: whover.hovered ? (modelData.id === "close" ? Qt.rgba(1, 0.302, 0.302, 0.2) : Theme.card2) : "transparent"
                VIcon {
                    anchors.centerIn: parent
                    name: wbtn.modelData.icon
                    size: 13
                    color: whover.hovered && wbtn.modelData.id === "close" ? "#FF8A8A" : (whover.hovered ? Theme.t1 : Theme.t2)
                }
                HoverHandler { id: whover }
                ToolTip.visible: whover.hovered
                ToolTip.delay: 600
                ToolTip.text: modelData.tip
                TapHandler {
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
