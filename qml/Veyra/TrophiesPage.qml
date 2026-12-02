// nicx Trophies (2026-12-01): the player's own GTA VI trophies from PlayStation
// Network (TrophyModel, context property vyTrophies), ported from the GTA VI Trophy
// Tracker. Completed and still to do, rarity, earned dates, progress for "do X
// times" trophies and a spoiler switch for hidden ones.
//
// First use (or "Account"): the player saves their Online ID and an NPSSO sign-in
// token. The token is checked with PlayStation, then kept in Windows Credential
// Manager; it is never shown again. Unofficial: Sony has no public trophy API.
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts

VPage {
    id: root
    signal requestPage(string page)

    property bool spoilers: false
    property string filter: "all"          // all | done | todo
    property bool accountOpen: false
    property string noticeText: ""
    property bool noticeError: false

    readonly property bool needsSetup: vyTrophies.onlineId === "" || !vyTrophies.hasToken
        || vyTrophies.errorCode === "BAD_TOKEN"
    readonly property bool showSetup: needsSetup || accountOpen
    readonly property real columnWidth: Math.min(980, width - 48)
    readonly property var shown: vyTrophies.trophies.filter(t =>
        root.filter === "all" || (root.filter === "done" ? t.earned : !t.earned))

    function typeColor(type) {
        switch (type) {
        case "platinum": return "#B9C8E6"
        case "gold": return "#E8B64C"
        case "silver": return "#C3C7CF"
        default: return "#C98A5B"
        }
    }
    function typeLabel(type) {
        switch (type) {
        case "platinum": return qsTr("白金")
        case "gold": return qsTr("金", "trophy")
        case "silver": return qsTr("银", "trophy")
        default: return qsTr("铜", "trophy")
        }
    }
    function dateText(iso) {
        const d = new Date(iso)
        return isNaN(d.getTime()) ? "" : Qt.formatDateTime(d, Qt.locale().dateFormat(Locale.ShortFormat) + " " + Qt.locale().timeFormat(Locale.ShortFormat))
    }
    // Look up again when the page opens with nothing loaded or a list older than 5 minutes.
    function maybeRefresh() {
        if (!current || needsSetup || vyTrophies.busy) return
        const age = vyTrophies.loaded ? (Date.now() - vyTrophies.updated.getTime()) : Infinity
        if (age > 5 * 60 * 1000) vyTrophies.refresh()
    }
    onCurrentChanged: maybeRefresh()
    Component.onCompleted: maybeRefresh()

    Connections {
        target: vyTrophies
        function onNotice(message, error) {
            root.noticeText = message
            root.noticeError = error
            if (!error) root.accountOpen = false
        }
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        contentWidth: width
        contentHeight: body.implicitHeight + 56
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: VScrollBar { }

        ColumnLayout {
            id: body
            x: Math.round((root.width - root.columnWidth) / 2)
            y: 28
            width: root.columnWidth
            spacing: 14

            // ---- header ------------------------------------------------------
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Image {
                    visible: !!vyTrophies.game.icon
                    source: vyTrophies.game.icon || ""
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 52
                    sourceSize.width: 104
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true
                    Text {
                        text: qsTr("奖杯")
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsH1
                        font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                        font.letterSpacing: -0.6
                    }
                    Text {
                        Layout.fillWidth: true
                        text: vyTrophies.loaded
                              ? (vyTrophies.game.name || "Grand Theft Auto VI") + " · " + (vyTrophies.player.onlineId || vyTrophies.onlineId)
                                + (vyTrophies.game.platform ? " · " + vyTrophies.game.platform : "")
                              : qsTr("GTA VI · PlayStation 奖杯")
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsSmall
                        elide: Text.ElideRight
                    }
                }
                VSpinner { visible: vyTrophies.busy; size: 16; color: Theme.t2 }
                VButton {
                    objectName: "trophies-refresh"
                    visible: !root.needsSetup
                    enabled: !vyTrophies.busy
                    text: qsTr("刷新")
                    iconName: "refresh"
                    onClicked: vyTrophies.refresh()
                }
                VButton {
                    objectName: "trophies-account"
                    visible: !root.needsSetup
                    text: root.accountOpen ? qsTr("完成") : qsTr("账号")
                    iconName: "key"
                    onClicked: { root.accountOpen = !root.accountOpen; root.noticeText = "" }
                }
            }

            // ---- notices and errors -----------------------------------------
            Rectangle {
                Layout.fillWidth: true
                visible: noticeLine.text !== ""
                implicitHeight: noticeLine.implicitHeight + 20
                radius: 8
                readonly property bool bad: root.noticeText !== "" ? root.noticeError : vyTrophies.error !== ""
                color: bad ? Theme.errGlow : Theme.okGlow
                border.width: 1
                border.color: bad ? Qt.rgba(1, 0.3, 0.3, 0.35) : Qt.rgba(0.2, 0.83, 0.6, 0.35)
                Text {
                    id: noticeLine
                    anchors.fill: parent
                    anchors.margins: 10
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.Wrap
                    // A fresh notice (token saved / refused) wins over the last lookup error;
                    // setup prompts are shown by the setup card itself.
                    text: root.noticeText !== "" ? root.noticeText
                          : (vyTrophies.errorCode === "NO_ID" || vyTrophies.errorCode === "NO_TOKEN") ? "" : vyTrophies.error
                    color: Theme.t1
                    font.family: Theme.fontUi
                    font.pixelSize: Theme.fsBody
                }
            }

            // ---- setup / account -------------------------------------------
            VGroup {
                objectName: "trophies-setup"
                visible: root.showSetup
                Layout.fillWidth: true
                VRow {
                    label: qsTr("PlayStation 在线 ID")
                    hint: qsTr("你的 PSN 名称（3–16 位字母、数字、- 或 _）；奖杯需在 PlayStation 隐私设置中设为“任何人”")
                    RowLayout {
                        spacing: 8
                        Basic.TextField {
                            id: idField
                            objectName: "trophies-online-id"
                            implicitWidth: 200
                            implicitHeight: 30
                            color: Theme.t1
                            font.pixelSize: 13
                            selectByMouse: true
                            maximumLength: 16
                            placeholderText: qsTr("在线 ID")
                            placeholderTextColor: Theme.t3
                            Component.onCompleted: text = vyTrophies.onlineId
                            onAccepted: saveId.clicked()
                            background: Rectangle {
                                color: Theme.bgOuter; radius: 6
                                border.width: 1
                                border.color: idField.activeFocus ? Theme.accent : Theme.stroke
                            }
                        }
                        VButton {
                            id: saveId
                            text: qsTr("保存")
                            enabled: vyTrophies.validOnlineId(idField.text) && idField.text.trim() !== vyTrophies.onlineId
                            onClicked: {
                                vyTrophies.onlineId = idField.text
                                root.noticeText = ""
                                if (vyTrophies.hasToken) vyTrophies.refresh()
                            }
                        }
                    }
                }
                VRow {
                    label: qsTr("PlayStation 登录令牌")
                    hint: vyTrophies.hasToken
                          ? qsTr("已保存在 Windows 凭据管理器；过期后（约 2 个月）粘贴新的令牌即可")
                          : qsTr("登录 playstation.com 后打开令牌页面，复制整行 {\"npsso\":…} 粘贴到这里。令牌等同于账号密码，不要分享")
                    RowLayout {
                        spacing: 8
                        Basic.TextField {
                            id: tokenField
                            objectName: "trophies-token"
                            implicitWidth: 200
                            implicitHeight: 30
                            color: Theme.t1
                            font.pixelSize: 13
                            selectByMouse: true
                            echoMode: TextInput.Password
                            placeholderText: vyTrophies.hasToken ? qsTr("已连接 · 粘贴以替换") : qsTr("粘贴 NPSSO 令牌")
                            placeholderTextColor: Theme.t3
                            onAccepted: if (text.trim() !== "") saveToken.clicked()
                            background: Rectangle {
                                color: Theme.bgOuter; radius: 6
                                border.width: 1
                                border.color: tokenField.activeFocus ? Theme.accent : Theme.stroke
                            }
                        }
                        VButton {
                            id: saveToken
                            text: vyTrophies.savingToken ? qsTr("验证中…") : qsTr("保存令牌")
                            primary: !vyTrophies.hasToken
                            enabled: !vyTrophies.savingToken && tokenField.text.trim() !== ""
                            onClicked: { vyTrophies.saveToken(tokenField.text); tokenField.text = "" }
                        }
                    }
                }
                VRow {
                    label: qsTr("获取令牌")
                    hint: qsTr("在浏览器中打开 PlayStation 登录页和令牌页面")
                    RowLayout {
                        spacing: 8
                        VButton { text: qsTr("打开令牌页面"); iconName: "external"; onClicked: vyTrophies.openTokenHelp() }
                        VButton {
                            visible: vyTrophies.hasToken
                            text: qsTr("断开账号")
                            ghost: true
                            onClicked: vyTrophies.clearToken()
                        }
                    }
                }
            }

            // ---- summary -----------------------------------------------------
            VGroup {
                objectName: "trophies-summary"
                visible: vyTrophies.loaded && !root.accountOpen
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: 4
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: qsTr("%1 / %2 个奖杯").arg(vyTrophies.counts.earned || 0).arg(vyTrophies.counts.total || 0)
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsH3
                            font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                        }
                        Item { Layout.fillWidth: true }
                        Repeater {
                            model: ["platinum", "gold", "silver", "bronze"]
                            delegate: Row {
                                required property string modelData
                                readonly property var c: vyTrophies.counts[modelData] || { earned: 0, total: 0 }
                                visible: c.total > 0
                                spacing: 6
                                Layout.leftMargin: 10
                                Rectangle { width: 10; height: 10; radius: 5; color: root.typeColor(parent.modelData); anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    text: root.typeLabel(parent.modelData) + " " + parent.c.earned + "/" + parent.c.total
                                    color: Theme.t2
                                    font.family: Theme.fontUi
                                    font.pixelSize: Theme.fsSmall
                                }
                            }
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: 6
                        radius: 3
                        color: Theme.card3
                        Rectangle {
                            readonly property real p: vyTrophies.game.progress !== undefined && vyTrophies.game.progress !== null
                                ? Number(vyTrophies.game.progress) / 100
                                : (vyTrophies.counts.total ? vyTrophies.counts.earned / vyTrophies.counts.total : 0)
                            width: parent.width * Math.max(0, Math.min(1, p))
                            height: parent.height
                            radius: 3
                            color: Theme.accent
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        VSeg {
                            objectName: "trophies-filter"
                            options: [{ id: "all", label: qsTr("全部") }, { id: "done", label: qsTr("已完成") }, { id: "todo", label: qsTr("未完成") }]
                            current: root.filter
                            onPicked: id => root.filter = id
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: qsTr("显示隐藏奖杯")
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsSmall
                        }
                        VSwitch { objectName: "trophies-spoilers"; checked: root.spoilers; onToggled: v => root.spoilers = v }
                    }
                }
            }

            // ---- trophy list -------------------------------------------------
            Repeater {
                model: vyTrophies.loaded && !root.accountOpen ? root.shown : []
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property var t: modelData
                    readonly property bool masked: t.hidden && !t.earned && !root.spoilers
                    readonly property bool hasProgress: !t.earned && t.progressTarget !== "" && Number(t.progressTarget) > 0
                    Layout.fillWidth: true
                    implicitHeight: Math.max(76, info.implicitHeight + 24)
                    radius: Theme.rCard
                    color: Theme.card
                    border.width: 1
                    border.color: Theme.stroke
                    opacity: t.earned ? 1 : 0.92

                    Rectangle {
                        id: art
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 52; height: 52
                        radius: 8
                        color: Theme.card3
                        clip: true
                        Image {
                            anchors.fill: parent
                            visible: !row.masked && status === Image.Ready
                            source: row.masked ? "" : (row.t.icon || "")
                            sourceSize.width: 104
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            opacity: row.t.earned ? 1 : 0.45
                        }
                        VIcon {
                            anchors.centerIn: parent
                            visible: row.masked
                            name: "eyeoff"
                            size: 20
                            color: Theme.t3
                        }
                    }
                    ColumnLayout {
                        id: info
                        anchors.left: art.right
                        anchors.leftMargin: 14
                        anchors.right: side.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Text {
                            Layout.fillWidth: true
                            text: row.masked ? qsTr("隐藏奖杯") : (row.t.name || "")
                            color: Theme.t1
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsBody
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: row.masked ? qsTr("打开“显示隐藏奖杯”查看内容（可能剧透）") : (row.t.detail || "")
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsSmall
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        RowLayout {
                            visible: row.hasProgress
                            Layout.fillWidth: true
                            spacing: 8
                            Rectangle {
                                Layout.preferredWidth: 160
                                height: 4
                                radius: 2
                                color: Theme.card3
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, Number(row.t.progress || 0) / Number(row.t.progressTarget || 1)))
                                    height: parent.height
                                    radius: 2
                                    color: root.typeColor(row.t.type)
                                }
                            }
                            Text {
                                text: (row.t.progress || "0") + " / " + row.t.progressTarget
                                color: Theme.t3
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsSmall
                            }
                        }
                    }
                    ColumnLayout {
                        id: side
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        Row {
                            Layout.alignment: Qt.AlignRight
                            spacing: 6
                            Rectangle { width: 9; height: 9; radius: 4.5; color: root.typeColor(row.t.type); anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: root.typeLabel(row.t.type)
                                color: Theme.t2
                                font.family: Theme.fontUi
                                font.pixelSize: Theme.fsSmall
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignRight
                            visible: !!row.t.earnedRate
                            text: qsTr("%1% 玩家获得").arg(row.t.earnedRate)
                            color: Theme.t3
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsSmall
                        }
                        Text {
                            Layout.alignment: Qt.AlignRight
                            visible: row.t.earned && !!row.t.earnedAt
                            text: root.dateText(row.t.earnedAt)
                            color: Theme.ok
                            font.family: Theme.fontUi
                            font.pixelSize: Theme.fsSmall
                        }
                    }
                }
            }

            // ---- empty filter ------------------------------------------------
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 24
                visible: vyTrophies.loaded && !root.accountOpen && root.shown.length === 0
                horizontalAlignment: Text.AlignHCenter
                text: root.filter === "done" ? qsTr("还没有获得奖杯") : qsTr("全部完成！")
                color: Theme.t2
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsBody
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 8
                visible: vyTrophies.loaded && !root.accountOpen
                text: qsTr("更新于 %1 · 非官方：使用 PlayStation 应用的接口，Sony 更改后可能失效").arg(Qt.formatTime(vyTrophies.updated, Qt.locale().timeFormat(Locale.ShortFormat)))
                color: Theme.t3
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsSmall
                wrapMode: Text.Wrap
            }
        }
    }
}
