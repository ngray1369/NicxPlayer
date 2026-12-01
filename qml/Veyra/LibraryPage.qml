// nicx Library (2026-12-01): the clips and screenshots nicx saved, browsed in the app
// instead of in Explorer. Reads the recording and screenshot folders from Settings
// (veyra.recordingDirectory / veyra.screenshotDirectory) with Qt's FolderListModel,
// newest first. Nothing is copied, moved or deleted here: a tile opens the file in
// its default app, and "Show folder" opens the folder.
//
// Screenshots show a thumbnail (decoded at tile size, asynchronously). Video clips and
// HDR screenshots (.jxr, which Qt cannot decode) show an icon tile instead.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel

VPage {
    id: root
    signal requestPage(string page)

    // "clips" or "shots"; Home's quick links set it before switching here.
    property string kind: "clips"
    readonly property bool clips: kind === "clips"
    readonly property string folderPath: clips ? veyra.recordingDirectory : veyra.screenshotDirectory

    function urlOf(path) {
        const p = String(path || "").replace(/\\/g, "/")
        return p.length === 0 ? "" : (p.startsWith("/") ? "file://" + p : "file:///" + p)
    }
    function sizeText(bytes) {
        if (bytes >= 1073741824) return (bytes / 1073741824).toFixed(1) + " GB"
        if (bytes >= 1048576) return (bytes / 1048576).toFixed(1) + " MB"
        return Math.max(1, Math.round(bytes / 1024)) + " KB"
    }
    function dateText(d) {
        return Qt.formatDateTime(d, Qt.locale().dateFormat(Locale.ShortFormat) + " " + Qt.locale().timeFormat(Locale.ShortFormat))
    }

    FolderListModel {
        id: files
        // Only while the page is on screen: a hidden page must not keep a folder
        // watcher refreshing on the UI thread while a recording grows.
        folder: root.visible ? root.urlOf(root.folderPath) : ""
        showDirs: false
        showDotAndDotDot: false
        showHidden: false
        caseSensitive: false
        nameFilters: root.clips ? ["*.mp4", "*.mkv", "*.mov"] : ["*.png", "*.jpg", "*.jpeg", "*.jxr", "*.bmp"]
        sortField: FolderListModel.Time
    }

    readonly property real columnWidth: Math.min(1120, width - 48)

    ColumnLayout {
        id: head
        x: Math.round((root.width - root.columnWidth) / 2)
        y: 28
        width: root.columnWidth
        spacing: 6
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Text {
                text: qsTr("媒体库")
                color: Theme.t1
                font.family: Theme.fontUi
                font.pixelSize: Theme.fsH1
                font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
                font.letterSpacing: -0.6
            }
            Item { Layout.fillWidth: true }
            VSeg {
                objectName: "library-kind"
                options: [{ id: "clips", label: qsTr("录像") }, { id: "shots", label: qsTr("截图", "folder") }]
                current: root.kind
                onPicked: id => root.kind = id
            }
            VButton {
                objectName: "library-folder"
                text: qsTr("打开文件夹")
                onClicked: root.clips ? veyra.openRecordingDirectory() : veyra.openScreenshotDirectory()
            }
        }
        Text {
            Layout.fillWidth: true
            text: (files.status === FolderListModel.Ready && files.count > 0
                   ? (root.clips ? qsTr("%1 个录像").arg(files.count) : qsTr("%1 张截图").arg(files.count)) + " · "
                   : "") + root.folderPath
            color: Theme.t3
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsSmall
            elide: Text.ElideMiddle
        }
    }

    GridView {
        id: grid
        objectName: "library-grid"
        anchors.top: head.bottom
        anchors.topMargin: 18
        anchors.bottom: parent.bottom
        x: head.x
        width: root.columnWidth + 12   // the last column's gap hangs past the edge
        clip: true
        model: files
        readonly property int columns: Math.max(1, Math.floor((root.columnWidth + 12) / 252))
        cellWidth: Math.floor((root.columnWidth + 12) / columns)
        cellHeight: Math.round((cellWidth - 12) * 9 / 16) + 58 + 12
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: VScrollBar { }
        visible: files.count > 0

        delegate: Item {
            id: tile
            required property string fileName
            required property url fileUrl
            required property var fileModified
            required property var fileSize
            width: grid.cellWidth
            height: grid.cellHeight
            // By extension, not by the list shown: while the list switches, tiles of the
            // previous folder must not try to decode a video as a picture.
            readonly property bool image: /\.(png|jpe?g|bmp)$/i.test(fileName)
            readonly property bool video: /\.(mp4|mkv|mov)$/i.test(fileName)

            Rectangle {
                id: card
                anchors.fill: parent
                anchors.rightMargin: 12
                anchors.bottomMargin: 12
                radius: Theme.rCard
                color: hover.hovered ? Theme.card2 : Theme.card
                border.width: 1
                border.color: hover.hovered ? Theme.stroke2 : Theme.stroke
                clip: true

                Rectangle {
                    id: thumb
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 1
                    height: Math.round((card.width - 2) * 9 / 16)
                    radius: Theme.rCard - 1
                    color: "#060607"
                    Image {
                        anchors.fill: parent
                        visible: tile.image && status === Image.Ready
                        source: tile.image ? tile.fileUrl : ""
                        sourceSize.width: 480
                        asynchronous: true
                        cache: false
                        fillMode: Image.PreserveAspectCrop
                    }
                    VIcon {
                        anchors.centerIn: parent
                        visible: !tile.image
                        name: tile.video ? "film" : "image"
                        size: 26
                        color: Theme.t3
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        visible: !tile.image
                        width: tagText.implicitWidth + 12
                        height: 20
                        radius: 6
                        color: Qt.rgba(0, 0, 0, 0.6)
                        Text {
                            id: tagText
                            anchors.centerIn: parent
                            text: tile.fileName.split(".").pop().toUpperCase()
                            color: Theme.t2
                            font.family: Theme.fontUi
                            font.pixelSize: 10
                        }
                    }
                }
                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: thumb.bottom
                    anchors.margins: 12
                    anchors.topMargin: 10
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: tile.fileName
                        color: Theme.t1
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsBody
                        elide: Text.ElideMiddle
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.dateText(tile.fileModified) + " · " + root.sizeText(Number(tile.fileSize))
                        color: Theme.t3
                        font.family: Theme.fontUi
                        font.pixelSize: Theme.fsSmall
                        elide: Text.ElideRight
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: Qt.openUrlExternally(tile.fileUrl) }
                ToolTip.visible: hover.hovered
                ToolTip.delay: 600
                ToolTip.text: qsTr("单击用默认程序打开")
            }
        }
    }

    // Nothing saved yet (or the folder does not exist yet).
    ColumnLayout {
        objectName: "library-empty"
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.height * 0.36)
        width: Math.min(420, root.width - 48)
        visible: files.count === 0
        spacing: 6
        VIcon {
            Layout.alignment: Qt.AlignHCenter
            name: root.clips ? "film" : "camera"
            size: 28
            color: Theme.t3
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            text: root.clips ? qsTr("还没有录像") : qsTr("还没有截图")
            color: Theme.t1
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsH3
            font.weight: Font.DemiBold; font.variableAxes: Theme.axesDemiBold
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.clips
                  ? qsTr("采集时按 %1 录制，或按 %2 保存即时回放。").arg(veyra.shortcuts.record || "—").arg(veyra.shortcuts.replay || "—")
                  : qsTr("采集时按 %1 截图。").arg(veyra.shortcuts.screenshot || "—")
            color: Theme.t2
            font.family: Theme.fontUi
            font.pixelSize: Theme.fsBody
        }
    }
}
