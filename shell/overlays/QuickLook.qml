pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Quick Look: Space on a desktop icon. The file grows out of its icon and goes back into it. Pictures, the first
// page of a PDF, a frame of a film, the start of a text; for the rest the icon and what there is to say about it.
// The keys stay with the desktop (Desktop.qml), so the arrows go on to the next file while this is open.
PanelWindow {
    id: win
    required property ShellScreen modelData
    screen: modelData
    readonly property bool want: !!Shell.quickLook && Shell.quickLook.screen === modelData
    property var file: null              // kept while it flies back
    visible: want || grow.running
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "orchard-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { width: win.want ? win.width : 0; height: win.want ? win.height : 0 }

    Spring { id: grow; target: win.want ? 1 : 0; spec: Motion.spec("quicklook.open"); epsilon: 0.002 }
    readonly property real from: Motion.reduced ? 1 : 0.1

    readonly property string ext: file && !file.isDir ? file.name.split(".").pop().toLowerCase() : ""
    readonly property string kind: !file || file.isDir || file.isApp ? "info"
        : /^(png|jpe?g|gif|webp|bmp|svg)$/.test(ext) ? "picture"
        : /^(pdf|mp4|mkv|webm|mov|avi|m4v)$/.test(ext) ? "still"
        : /^(txt|md|log|json|ya?ml|toml|ini|conf|csv|sh|py|js|ts|qml|lua|c|h|cpp|hpp|rs|go|java|css|html?|xml)$/.test(ext) ? "text" : "info"
    property string text: ""
    property string still: ""            // picture made from a PDF or a film
    property string facts: ""
    readonly property string picture: kind === "picture" && file ? "file://" + file.path.split("/").map(encodeURIComponent).join("/") : still
    readonly property bool shows: kind === "picture" || kind === "still" && still !== ""

    Connections {
        target: Shell
        function onQuickLookChanged() {
            const f = Shell.quickLook
            if (!f || f.screen !== win.modelData) return
            win.text = ""; win.still = ""; win.facts = ""
            win.file = f
            facts.running = false; facts.running = true
            reader.running = false; maker.running = false
            if (win.kind === "text") reader.running = true
            if (win.kind === "still") maker.running = true
        }
    }
    Process {
        id: facts
        command: ["sh", "-c", "s=$(stat -Lc %s -- \"$1\"); if [ \"$s\" -lt 1000 ]; then s=\"$s bytes\"; else s=$(LC_ALL=C numfmt --to=si --format='%.1f' \"$s\" | sed 's/[A-Z]$/ &B/; s/K/k/'); fi; [ -d \"$1\" ] && { s=$(find \"$1\" -mindepth 1 -maxdepth 1 ! -name '.*' | wc -l); [ \"$s\" = 1 ] && s='1 item' || s=\"$s items\"; }; echo \"$s · $(LC_ALL=C date -r \"$1\" '+%-d %B %Y at %H:%M')\"", "sh", win.file ? win.file.path : ""]
        stdout: StdioCollector { onStreamFinished: win.facts = text.trim() }
    }
    Process {
        id: reader
        command: ["head", "-c", "60000", "--", win.file ? win.file.path : ""]
        stdout: StdioCollector { onStreamFinished: win.text = text }
    }
    Process {
        id: maker
        // one picture at a time, in the runtime folder (memory): nothing of the file is left on the disk
        command: ["sh", "-c", "umask 077; o=$(mktemp -d \"$XDG_RUNTIME_DIR/orchard-look.XXXXXX\") || exit 1; case \"$2\" in pdf) timeout 8 pdftoppm -f 1 -l 1 -singlefile -scale-to 1600 -png \"$1\" \"$o/p\";; *) timeout 8 ffmpegthumbnailer -s 1280 -i \"$1\" -o \"$o/p.png\" >/dev/null 2>&1;; esac; [ -s \"$o/p.png\" ] && { printf 'data:image/png;base64,'; base64 -w0 \"$o/p.png\"; }; rm -f \"$o/p.png\"; rmdir \"$o\"", "sh", win.file ? win.file.path : "", win.ext]
        stdout: StdioCollector { onStreamFinished: win.still = text }
    }

    MouseArea { anchors.fill: parent; onClicked: Shell.quickLook = null }

    Popover {
        id: panel
        readonly property int head: 40
        // the picture's own size, as large as fits; the panel waits for it in the size of the plain one
        readonly property real maxW: win.width * 0.72
        readonly property real maxH: win.height * 0.76 - head
        readonly property real fit: pic.status === Image.Ready ? Math.min(1, maxW / pic.implicitWidth, maxH / pic.implicitHeight) : 0
        readonly property bool big: win.shows && fit > 0
        width: Math.round(big ? Math.max(360, pic.implicitWidth * fit) : win.kind === "text" ? 640 : 460)
        height: Math.round(big ? Math.max(200, pic.implicitHeight * fit) + head : win.kind === "text" ? Math.max(210, Math.min(600, win.height * 0.7, body.implicitHeight + head + 40)) : 210)
        radius: 16
        tint: Theme.windowGlass
        readonly property real k: win.from + (1 - win.from) * grow.value
        readonly property real cx: win.width / 2
        readonly property real cy: win.height / 2
        x: (win.file && win.from < 1 ? win.file.x + (cx - win.file.x) * grow.value : cx) - width / 2
        y: (win.file && win.from < 1 ? win.file.y + (cy - win.file.y) * grow.value : cy) - height / 2
        scale: k
        opacity: Math.max(0, Math.min(1, grow.value * 4))
        MouseArea { anchors.fill: parent }

        // ---- title bar
        Rectangle {
            id: shut
            Accessible.role: Accessible.Button
            Accessible.name: "Close"
            Accessible.onPressAction: Shell.quickLook = null
            x: 10; anchors.verticalCenter: title.verticalCenter
            width: 22; height: 22; radius: 11
            color: shutM.containsMouse ? Theme.fillStrong : Theme.fill
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Glyph { anchors.centerIn: parent; name: "xmark"; size: 10; weight: 1.5; color: Theme.textSecondary }
            MouseArea { id: shutM; anchors.fill: parent; anchors.margins: -3; hoverEnabled: true; onClicked: Shell.quickLook = null }
        }
        Text {
            id: title
            anchors.left: shut.right; anchors.leftMargin: 10
            anchors.right: open.left; anchors.rightMargin: 10
            height: panel.head; verticalAlignment: Text.AlignVCenter
            text: win.file ? win.file.title : ""
            textFormat: Text.PlainText
            elide: Text.ElideMiddle
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
            color: Theme.text
        }
        Rectangle {
            id: open
            Accessible.role: Accessible.Button
            Accessible.name: "Open"
            Accessible.onPressAction: openM.clicked(null)
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: title.verticalCenter
            width: openT.implicitWidth + 22; height: 24; radius: 12
            color: openM.containsMouse ? Theme.fillStrong : Theme.fill
            Behavior on color { ColorAnimation { duration: Theme.fast } }
            Text { id: openT; anchors.centerIn: parent; text: "Open"; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Medium; color: Theme.text }
            MouseArea {
                id: openM
                anchors.fill: parent; anchors.margins: -2; hoverEnabled: true
                onClicked: { const f = win.file; Shell.quickLook = null; Apps.openFile(f.path, f.isApp) }
            }
        }

        // ---- picture, page, frame
        ClippingRectangle {
            x: 0; y: panel.head
            width: panel.width; height: panel.height - panel.head
            visible: panel.big
            color: "transparent"
            bottomLeftRadius: panel.radius; bottomRightRadius: panel.radius
            Image {
                id: pic
                anchors.centerIn: parent
                width: implicitWidth * panel.fit; height: implicitHeight * panel.fit
                source: win.shows ? win.picture : ""
                // a phone photo must not fill the memory; small ones keep their own size
                sourceSize: win.ext === "svg" ? Qt.size(800, 800) : undefined
                autoTransform: true
                asynchronous: true
                smooth: true; mipmap: true
            }
        }
        // ---- text
        Rectangle {
            x: 8; y: panel.head
            width: panel.width - 16; height: panel.height - panel.head - 8
            visible: win.kind === "text"
            radius: 10
            color: Theme.dark ? "#1b1b1d" : "#ffffff"
            clip: true
            Flickable {
                id: flick
                anchors.fill: parent; anchors.margins: 12
                contentHeight: body.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                Text {
                    id: body
                    width: flick.width
                    text: win.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.family: /^(txt|md)$/.test(win.ext) ? Theme.font : Theme.fontMono
                    font.pixelSize: /^(txt|md)$/.test(win.ext) ? 13 : 12
                    lineHeight: 1.25
                    color: Theme.text
                }
            }
            Text {
                anchors.centerIn: parent
                visible: win.text === "" && !reader.running
                text: "This file is empty."
                font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary
            }
        }
        // ---- anything else
        Row {
            visible: win.kind === "info" || win.kind === "still" && !panel.big || win.kind === "picture" && pic.status === Image.Error
            x: 24; y: panel.head + (panel.height - panel.head - 16 - height) / 2
            spacing: 20
            Image {
                width: 112; height: 112
                source: win.file ? win.file.icon : ""
                sourceSize: Qt.size(224, 224)
                fillMode: Image.PreserveAspectFit
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    width: 276
                    text: win.file ? win.file.title : ""
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                    font.family: Theme.fontDisplay; font.pixelSize: 20; font.weight: Font.DemiBold
                    color: Theme.text
                }
                Text {
                    textFormat: Text.PlainText
                    text: !win.file ? "" : win.file.isApp ? "Application" : win.file.isDir ? "Folder" : win.ext && win.ext !== win.file.name.toLowerCase() ? win.ext.toUpperCase() + " file" : "Document"
                    font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary
                }
                Text { textFormat: Text.PlainText; visible: win.file && !win.file.isApp; text: win.facts; font.family: Theme.font; font.pixelSize: 13; color: Theme.textSecondary }
            }
        }
    }
}
