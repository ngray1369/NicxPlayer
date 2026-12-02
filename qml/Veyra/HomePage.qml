// 首页 for NicxPlayer (Aurora, 2026-12-02): a greeting and a title, one wide card per
// source (the capture card in this build) with Format… and Start, a row of shortcut
// tiles (recordings, screenshots, the capture guide), recent files when the file
// feature is on, and the keys worth remembering at the foot.
//
// Motion: the greeting, the source cards and the tiles rise in one after another when
// the page is switched to (VRise); cards lift and light a gradient edge under the
// pointer; every press squashes with the spring curve.
//
// The page API Main.qml and the onboarding tour use is unchanged: captureCard(),
// sourceViewport, onboardingEntry, wordmarkItem / introHold and requestSponsor.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

VPage {
    id: root
    signal requestPage(string page)
    signal requestOnboarding()
    signal requestSponsor()
    signal requestGuide()
    signal requestLibrary(string kind)   // "clips" or "shots": the Library page
    readonly property Item onboardingEntry: guideEntry
    readonly property alias sourceViewport: homeScroll
    readonly property bool compact: height < 520
    function captureCard() {
        for (let i = 0; i < sourceCards.count; ++i) {
            const slot = sourceCards.itemAt(i)
            if (slot && slot.modelData.act === "capture") return slot.card
        }
        return null
    }
    // The startup splash (NicxIntro.qml) flies its mark into this item; while it plays
    // the item is hidden so the two never show at once.
    property bool introHold: false
    readonly property Item wordmarkItem: heroMark

    readonly property real columnWidth: Math.min(860, root.width - 48)
    readonly property var last: veyra.lastSource
    // 早上好 / 下午好 / 晚上好 by the clock when the page is built or entered.
    property int hour: new Date().getHours()
    Connections { target: root; function onEnter() { root.hour = new Date().getHours() } }
    readonly property string greeting: hour < 5 ? qsTr("晚上好") : hour < 12 ? qsTr("早上好") : hour < 18 ? qsTr("下午好") : qsTr("晚上好")

    Flickable {
        id: homeScroll
        objectName: "source-card-scroll"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: keysRow.top
        anchors.bottomMargin: 8
        contentWidth: width
        contentHeight: Math.max(height, homeContent.implicitHeight + 64)
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: VScrollBar { }
    }

    ColumnLayout {
        id: homeContent
        parent: homeScroll.contentItem
        x: Math.round((homeScroll.width - width) / 2)
        y: root.compact ? 18 : 52
        width: root.columnWidth
        spacing: root.compact ? 20 : 32

        // Greeting, title and one line under it.
        RowLayout {
            id: hello
            Layout.fillWidth: true
            spacing: 16
            Image {
                id: heroMark
                visible: !root.compact
                opacity: root.introHold ? 0 : 1
                Layout.alignment: Qt.AlignVCenter
                source: Theme.logoImage
                Layout.preferredWidth: 56; Layout.preferredHeight: 56
                sourceSize.width: 112; sourceSize.height: 112
                smooth: true
                mipmap: true
                // A slow float while the page is idle on screen; still under reduced motion
                // and while a source is open (the window then redraws only for real changes).
                property real bob: 0
                transform: Translate { y: heroMark.bob }
                SequentialAnimation on bob {
                    running: root.current && !Theme.reduced && !veyra.hasSource && heroMark.visible && root.Window.active
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) heroMark.bob = 0
                    NumberAnimation { to: -4; duration: 2200; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: 2200; easing.type: Easing.InOutSine }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Text {
                    Layout.fillWidth: true
                    text: root.greeting
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                    font.weight: Font.Medium
                    font.letterSpacing: 0.2
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("开始采集")
                    color: Theme.t1
                    font.family: Theme.fontDisplay
                    font.pixelSize: root.compact ? 24 : 34
                    font.weight: Font.Bold
                    font.letterSpacing: -0.8
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("继续上次，或选择其他来源。")
                    color: Theme.t2
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    wrapMode: Text.Wrap
                }
            }
        }

        // One wide card per source. The capture card's Start resumes the last capture
        // session when there is one, else opens the capture settings.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 12
            Repeater {
                id: sourceCards
                model: [
                    { glyph: "video", title: qsTr("采集卡"), act: "capture" },
                    { glyph: "monitor", title: qsTr("屏幕捕获"), act: "screen" },
                    { glyph: "folder", title: qsTr("打开视频"), act: "file" },
                    { glyph: "gamepad", title: qsTr("PS5 串流"), act: "ps5" },
                    { glyph: "cast", title: qsTr("PC 串流"), act: "moonlight" },
                    { glyph: "gamepad", title: qsTr("Xbox 串流"), act: "xbox" }
                ].filter(c => c.act === "capture"
                    || (c.act === "file" && Theme.featureFiles)
                    || (c.act === "screen" && Theme.featureScreen)
                    || ((c.act === "ps5" || c.act === "moonlight" || c.act === "xbox") && Theme.featureStreaming))
                delegate: Item {
                    id: slot
                    required property var modelData
                    required property int index
                    readonly property alias card: srcCard
                    Layout.fillWidth: true
                    implicitHeight: srcCard.height
                    function subtitle() {
                        switch (modelData.act) {
                        case "capture": return veyra.hasCaptureSession ? veyra.captureSessionSummary : qsTr("HDMI 采集设备")
                        case "file": return qsTr("MP4 · MKV · 图片")
                        case "ps5": return veyra.remotePlayHost.length > 0 ? qsTr("已保存主机 ") + veyra.remotePlayHost : qsTr("局域网串流")
                        case "moonlight": return veyra.moonlight && veyra.moonlight.state.lastLabel ? veyra.moonlight.state.lastLabel : qsTr("Sunshine 主机")
                        case "xbox": return veyra.xbox && veyra.xbox.state.lastLabel ? veyra.xbox.state.lastLabel : qsTr("账号登录 · 实验")
                        default: return qsTr("窗口或显示器")
                        }
                    }
                    function open() {
                        veyra.logUi("ui-source", "home card act=" + modelData.act)
                        switch (modelData.act) {
                        case "file": veyra.openFileDialog(); break
                        case "capture": veyra.openCaptureDialog(); break
                        case "ps5": veyra.openPs5Dialog(); break
                        case "moonlight": veyra.openMoonlightDialog(); break
                        case "xbox": veyra.openXboxDialog(); break
                        case "screen": veyra.openScreenCaptureDialog(); break
                        }
                    }
                    readonly property bool resumable: root.last.kind === modelData.act
                    readonly property bool lit: cardHover.hovered
                    VRise { page: root; target: slot; d: 1 + slot.index }

                    // The gradient edge, lit under the pointer (a 1px ring behind the card).
                    Rectangle {
                        anchors.fill: srcCard
                        anchors.margins: -1
                        radius: srcCard.radius + 1
                        opacity: slot.lit ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.d(260) } }
                        color: Qt.rgba(1, 1, 1, 0.22)
                        transform: Translate { y: srcCard.lift }
                    }
                    Rectangle {
                        id: srcCard
                        readonly property var modelData: slot.modelData
                        width: slot.width
                        height: root.compact ? 68 : 96
                        radius: Theme.rCard + 2
                        color: slot.lit ? Theme.card2 : Theme.card
                        border.width: 1
                        border.color: slot.lit ? "transparent" : Theme.stroke
                        Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                        property real lift: slot.lit ? -Theme.liftHover : 0
                        Behavior on lift { NumberAnimation { duration: Theme.d(450); easing.bezierCurve: Theme.springSoft } }
                        transform: Translate { y: srcCard.lift }
                        scale: cardTap.pressed ? 0.99 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
                        HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { id: cardTap; onTapped: slot.open() }
                        // Lit top edge.
                        Rectangle {
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius
                            anchors.top: parent.top; anchors.topMargin: 1
                            height: 1
                            color: Theme.sheen
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: root.compact ? 14 : 22
                            anchors.rightMargin: root.compact ? 14 : 22
                            spacing: 18
                            // The source's icon on the accent gradient; it tips toward the
                            // pointer when the card is hovered.
                            Rectangle {
                                implicitWidth: root.compact ? 40 : 52; implicitHeight: implicitWidth
                                radius: root.compact ? 11 : 15
                                color: Theme.card3
                                border.width: 1
                                border.color: Theme.stroke2
                                rotation: slot.lit ? -6 : 0
                                scale: slot.lit ? 1.06 : 1
                                Behavior on rotation { NumberAnimation { duration: Theme.d(600); easing.bezierCurve: Theme.spring } }
                                Behavior on scale { NumberAnimation { duration: Theme.d(600); easing.bezierCurve: Theme.spring } }
                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right
                                    anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius
                                    anchors.top: parent.top; anchors.topMargin: 1
                                    height: 1
                                    color: Theme.sheen
                                }
                                VIcon { anchors.centerIn: parent; name: slot.modelData.glyph; size: root.compact ? 18 : 22; color: Theme.t1; strokeWidth: 1.9 }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 4
                                Text {
                                    id: sourceTitle
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: slot.modelData.title
                                    color: Theme.t1
                                    font.family: Theme.fontUi
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 7
                                    VDot {
                                        visible: slot.modelData.act === "capture" && veyra.hasCaptureSession
                                        Layout.alignment: Qt.AlignVCenter
                                        off: !veyra.running
                                    }
                                    Text {
                                        id: sourceSubtitle
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: slot.subtitle()
                                        color: Theme.t2
                                        font.family: Theme.fontUi
                                        font.pixelSize: Theme.fsBody
                                    }
                                }
                            }
                            VTag {
                                visible: Theme.featureStreaming && slot.modelData.act === "capture" && veyra.ps5Control.enabled === true
                                text: qsTr("PS5 手柄")
                                kind: "acc"
                            }
                            VButton {
                                objectName: "home-format-" + slot.modelData.act
                                visible: slot.modelData.act === "capture" && !root.compact
                                text: qsTr("格式…")
                                onClicked: veyra.openCaptureDialog()
                            }
                            VButton {
                                objectName: "home-start-" + slot.modelData.act
                                text: qsTr("开始")
                                iconName: "play"
                                primary: true
                                onClicked: slot.resumable ? veyra.resumeLastSource() : slot.open()
                            }
                        }
                        ToolTip.visible: cardHover.hovered && (sourceTitle.truncated || sourceSubtitle.truncated)
                        ToolTip.text: sourceTitle.text + " · " + sourceSubtitle.text
                    }
                }
            }
        }

        // Shortcut tiles: where the files go, and the guide.
        ColumnLayout {
            id: quickBlock
            Layout.fillWidth: true
            spacing: 12
            VEyebrow { text: qsTr("快捷入口") }
            GridLayout {
                id: quickGrid
                Layout.fillWidth: true
                columns: Math.max(1, Math.min(3, Math.floor((root.columnWidth + 12) / 232)))
                columnSpacing: 12
                rowSpacing: 12
                Repeater {
                    model: [
                        { glyph: "film", title: qsTr("录像"), sub: qsTr("录制和即时回放的文件"), act: "recordings", tint: "#E4E4E7", soft: "#14FFFFFF", softHover: "#24FFFFFF", edge: "#3AFFFFFF" },
                        { glyph: "camera", title: qsTr("截图", "folder"), sub: qsTr("浏览保存的截图"), act: "screenshots", tint: "#E4E4E7", soft: "#14FFFFFF", softHover: "#24FFFFFF", edge: "#3AFFFFFF" },
                        { glyph: "info", title: qsTr("采集指南"), sub: qsTr("格式与补帧建议"), act: "guide", tint: "#E4E4E7", soft: "#14FFFFFF", softHover: "#24FFFFFF", edge: "#3AFFFFFF" }
                    ]
                    delegate: Item {
                        id: quickSlot
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 104
                        VRise { page: root; target: quickSlot; d: 2 + sourceCards.count + quickSlot.index }
                        Rectangle {
                            id: quick
                            anchors.fill: parent
                            radius: Theme.rCard
                            color: quickHover.hovered ? Theme.card2 : Theme.card
                            border.width: 1
                            border.color: quickHover.hovered ? quickSlot.modelData.edge : Theme.stroke
                            Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                            Behavior on border.color { ColorAnimation { duration: Theme.d(200) } }
                            property real lift: quickHover.hovered ? -Theme.liftHover - 1 : 0
                            Behavior on lift { NumberAnimation { duration: Theme.d(450); easing.bezierCurve: Theme.springSoft } }
                            transform: Translate { y: quick.lift }
                            scale: quickTap.pressed ? 0.98 : 1
                            Behavior on scale { NumberAnimation { duration: Theme.d(400); easing.bezierCurve: Theme.spring } }
                            Rectangle {
                                anchors.left: parent.left; anchors.right: parent.right
                                anchors.leftMargin: parent.radius; anchors.rightMargin: parent.radius
                                anchors.top: parent.top; anchors.topMargin: 1
                                height: 1
                                color: Theme.sheen
                            }
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 16
                                spacing: 0
                                RowLayout {
                                    Layout.fillWidth: true
                                    Rectangle {
                                        implicitWidth: 34; implicitHeight: 34
                                        radius: 10
                                        color: quickHover.hovered ? quickSlot.modelData.softHover : quickSlot.modelData.soft
                                        Behavior on color { ColorAnimation { duration: Theme.d(200) } }
                                        VIcon { anchors.centerIn: parent; name: quickSlot.modelData.glyph; size: 17; color: quickSlot.modelData.tint }
                                    }
                                    Item { Layout.fillWidth: true }
                                    // The arrow slides in from the left on hover.
                                    VIcon {
                                        id: tileArrow
                                        name: "arrow"
                                        size: 15
                                        color: Theme.t2
                                        opacity: quickHover.hovered ? 1 : 0
                                        property real dx: quickHover.hovered ? 0 : -8
                                        transform: Translate { x: tileArrow.dx }
                                        Behavior on opacity { NumberAnimation { duration: Theme.d(200) } }
                                        Behavior on dx { NumberAnimation { duration: Theme.d(450); easing.bezierCurve: Theme.spring } }
                                    }
                                }
                                Item { Layout.fillHeight: true }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: quickSlot.modelData.title
                                    color: Theme.t1
                                    font.family: Theme.fontUi
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                                }
                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: quickSlot.modelData.sub
                                    color: Theme.t3
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fsSmall
                                }
                            }
                            HoverHandler { id: quickHover; cursorShape: Qt.PointingHandCursor }
                            TapHandler {
                                id: quickTap
                                onTapped: {
                                    if (quickSlot.modelData.act === "recordings") root.requestLibrary("clips")
                                    else if (quickSlot.modelData.act === "screenshots") root.requestLibrary("shots")
                                    else root.requestGuide()
                                }
                            }
                        }
                    }
                }
            }
        }

        VButton {
            objectName: "home-network"
            visible: Theme.featureFiles
            text: qsTr("播放地址…")
            iconName: "cast"
            onClicked: veyra.openNetworkDialog()
        }
        VButton {
            objectName: "home-playlist"
            visible: Theme.featureFiles
            text: qsTr("播放列表 · 导入文件夹"); iconName: "list"
            onClicked: veyra.showPlaylist()
        }

        // Recent files (file feature only): a plain list, dimmed when the file is gone.
        ColumnLayout {
            id: recentBlock
            Layout.fillWidth: true
            visible: Theme.featureFiles && veyra.recentFiles.length > 0
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                VEyebrow { text: qsTr("最近"); Layout.fillWidth: true }
                VButton {
                    id: clearRecent
                    objectName: "home-clear-recent"
                    text: qsTr("清空")
                    ghost: true
                    tip: qsTr("只清空这个列表，不会删除文件。")
                    onClicked: clearRecentConfirm.open()
                }
            }
            Repeater {
                model: veyra.recentFiles
                delegate: Rectangle {
                    id: recentRow
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 40
                    color: rowHover.hovered && modelData.exists ? Theme.card : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.d(Theme.durFast) } }
                    radius: 8
                    opacity: modelData.exists ? 1 : 0.45
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: Theme.stroke }
                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        text: recentRow.modelData.label
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                    }
                    HoverHandler { id: rowHover; cursorShape: recentRow.modelData.exists ? Qt.PointingHandCursor : Qt.ArrowCursor }
                    TapHandler { onTapped: if (recentRow.modelData.exists) veyra.openPath(recentRow.modelData.path) }
                }
            }
        }
    }

    // The keys worth knowing, at the foot of the page.
    Row {
        id: keysRow
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: Math.max(24, Math.round((root.width - root.columnWidth) / 2))
        anchors.bottomMargin: 20
        spacing: 10
        Repeater {
            model: [
                { key: veyra.shortcuts.map || "", label: qsTr("GTA 6 地图") },
                { key: veyra.shortcuts.record || "", label: qsTr("录制") },
                { key: veyra.shortcuts.replay || "", label: qsTr("保存回放") },
                { key: veyra.shortcuts.screenshot || "", label: qsTr("截图") }
            ].filter(k => k.key.length > 0)
            delegate: Row {
                required property var modelData
                required property int index
                spacing: 7
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: keyText.implicitWidth + 14
                    height: 22
                    radius: 6
                    color: Theme.card2
                    border.width: 1
                    border.color: Theme.stroke2
                    // The key cap's bottom edge.
                    Rectangle {
                        anchors.left: parent.left; anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 3; anchors.rightMargin: 3
                        height: 1
                        color: Qt.rgba(0, 0, 0, 0.5)
                    }
                    Text {
                        id: keyText
                        anchors.centerIn: parent
                        text: modelData.key
                        color: Theme.t1
                        font.family: Theme.fontMono
                        font.pixelSize: 11
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.label
                    color: Theme.t3
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsSmall
                    rightPadding: 6
                }
            }
        }
    }

    Row {
        id: guideRow
        // The tour walks through the file and streaming sources this build removes.
        visible: Theme.featureFiles && Theme.featureStreaming
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 16
        spacing: 4
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("第一次使用？")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
        }
        VButton {
            id: guideEntry
            objectName: "home-onboarding"
            text: qsTr("查看新手引导")
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: text
            Accessible.onPressAction: clicked()
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onSpacePressed: clicked()
            border.width: activeFocus ? 2 : 1
            border.color: activeFocus ? Theme.accent : Theme.stroke2
            onClicked: {
                forceActiveFocus()
                root.requestOnboarding()
            }
        }
    }

    VRise { target: hello; d: 0 }
    VRise { target: keysRow; d: 6 }

    VConfirm {
        id: clearRecentConfirm
        objectName: "home-clear-recent-confirm"
        glyph: "film"
        title: qsTr("清空最近播放记录？")
        text: qsTr("只清空这个列表，不会删除文件。")
        acceptText: qsTr("清空")
        rejectText: qsTr("取消")
        onAccepted: veyra.clearRecentFiles()
    }
}
