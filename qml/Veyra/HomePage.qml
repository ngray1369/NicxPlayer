// 首页 for nicx (2026-12-01; mockup artboard "Home"): a title, one wide card per
// source (the capture card in this build) with Format… and Start, a row of quiet
// shortcuts (recordings, screenshots, the capture guide), recent files when the
// file feature is on, and the keys worth remembering at the foot.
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
    readonly property bool compact: height < 500
    function captureCard() {
        for (let i = 0; i < sourceCards.count; ++i) {
            const slot = sourceCards.itemAt(i)
            if (slot && slot.modelData.act === "capture") return slot.card
        }
        return null
    }
    // The old startup intro aimed at a wordmark here; nicx has no intro, the item stays
    // so Main.qml's reference resolves.
    property bool introHold: false
    readonly property Item wordmarkItem: wordmark
    Item { id: wordmark; width: 0; height: 0 }

    readonly property real columnWidth: Math.min(820, root.width - 48)
    readonly property var last: veyra.lastSource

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
        y: root.compact ? 16 : 56
        width: root.columnWidth
        spacing: root.compact ? 20 : 36

        // Title and one line under it.
        ColumnLayout {
            id: hello
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: qsTr("开始采集")
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsH1
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                font.letterSpacing: -0.6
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

        // One wide card per source. The capture card's Start resumes the last capture
        // session when there is one, else opens the capture settings.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10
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
                    VRise { page: root; target: slot; d: 1 + slot.index }
                    Rectangle {
                        id: srcCard
                        readonly property var modelData: slot.modelData
                        width: slot.width
                        height: root.compact ? 64 : 84
                        radius: Theme.rCard
                        color: cardHover.hovered ? Theme.card2 : Theme.card
                        border.width: 1
                        border.color: cardHover.hovered ? Theme.stroke2 : Theme.stroke
                        Behavior on color { ColorAnimation { duration: Theme.d(120) } }
                        HoverHandler { id: cardHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: slot.open() }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: root.compact ? 12 : 20
                            anchors.rightMargin: root.compact ? 12 : 20
                            spacing: 16
                            Rectangle {
                                implicitWidth: 44; implicitHeight: 44
                                radius: 10
                                color: Theme.card2
                                border.width: 1
                                border.color: Theme.stroke2
                                VIcon { anchors.centerIn: parent; name: slot.modelData.glyph; size: 20; color: Theme.t1 }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 3
                                Text {
                                    id: sourceTitle
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: slot.modelData.title
                                    color: Theme.t1
                                    font.family: Theme.fontUi
                                    font.pixelSize: 15
                                    font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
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
                            VTag {
                                visible: Theme.featureStreaming && slot.modelData.act === "capture" && veyra.ps5Control.enabled === true
                                text: qsTr("PS5 手柄")
                                kind: "acc"
                            }
                            VButton {
                                objectName: "home-format-" + slot.modelData.act
                                visible: slot.modelData.act === "capture"
                                text: qsTr("格式…")
                                onClicked: veyra.openCaptureDialog()
                            }
                            VButton {
                                objectName: "home-start-" + slot.modelData.act
                                text: qsTr("开始")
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

        // Quiet shortcuts: where the files go, and the guide.
        ColumnLayout {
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
                        { glyph: "film", title: qsTr("录像"), sub: qsTr("录制和即时回放的文件"), act: "recordings" },
                        { glyph: "camera", title: qsTr("截图", "folder"), sub: qsTr("浏览保存的截图"), act: "screenshots" },
                        { glyph: "info", title: qsTr("采集指南"), sub: qsTr("格式与补帧建议"), act: "guide" }
                    ]
                    delegate: Rectangle {
                        id: quick
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 88
                        radius: Theme.rCard
                        color: quickHover.hovered ? Theme.card : "#0F0F11"
                        border.width: 1
                        border.color: Theme.stroke
                        Behavior on color { ColorAnimation { duration: Theme.d(120) } }
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 0
                            VIcon { name: quick.modelData.glyph; size: 18; color: Theme.t2 }
                            Item { Layout.fillHeight: true }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: quick.modelData.title
                                color: Theme.t1
                                font.family: Theme.fontUi
                                font.pixelSize: 14
                                font.weight: Font.Medium
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: quick.modelData.sub
                                color: Theme.t3
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsSmall
                            }
                        }
                        HoverHandler { id: quickHover; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                if (quick.modelData.act === "recordings") root.requestLibrary("clips")
                                else if (quick.modelData.act === "screenshots") root.requestLibrary("shots")
                                else root.requestGuide()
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
                    radius: 6
                    opacity: modelData.exists ? 1 : 0.45
                    Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; height: 1; color: Theme.stroke }
                    Text {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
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
        spacing: 8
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
                spacing: 8
                Text {
                    visible: index > 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "·"
                    color: Theme.stroke2
                    font.pixelSize: Theme.fsSmall
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: keyText.implicitWidth + 12
                    height: 20
                    radius: 4
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.stroke2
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
