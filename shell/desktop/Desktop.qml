pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.config
import qs.motion
import qs.services
import qs.widgets

// Wallpaper + desktop: the Tahoe day/night wallpaper, files on the desktop as icons (grid from the
// right edge, freely arranged and remembered), rubber-band selection, Delete → Bin, right-click menus.
PanelWindow {
    id: desk
    required property ShellScreen modelData
    screen: modelData
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "orchard-desktop"
    // keyboard only while icons are selected, and only after a click on the desktop (on-demand):
    // Delete / Esc / Ctrl+A. Never takes focus from apps on its own.
    WlrLayershell.keyboardFocus: Shell.quickLook && Shell.quickLook.screen === modelData || desk.renaming ? WlrKeyboardFocus.Exclusive : desk.engaged && Settings.s.desktopIcons ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    color: "black"
    // a moment longer than the selection: between a deletion and "it can be taken back" nothing is selected,
    // and the keys would be gone for good
    property bool engaged: false
    readonly property bool engaging: selCount > 0 || undo !== null
    onEngagingChanged: if (engaging) { disengage.stop(); engaged = true } else disengage.restart()
    Timer { id: disengage; interval: 3000; onTriggered: desk.engaged = false }

    readonly property string wpDir: Settings.dataDir + "/wallpapers/"
    readonly property string wallpaper: Theme.wallpaperUrl

    // the app grid's icons, read in the background soon after login (same size and scale, so the grid finds
    // them ready): opened for the first time it stood empty for a second and a half
    Timer { id: calm; interval: 1500; running: true }
    Loader {
        active: !calm.running && Shell.mainScreen === desk.modelData
        visible: false
        sourceComponent: Item {
            Repeater {
                model: Apps.grid
                Image { required property var modelData; source: Apps.entryIcon(modelData); sourceSize: Qt.size(176, 176); mipmap: true; asynchronous: true }
            }
        }
    }

    // crossfade between wallpapers
    property bool flip: false
    Image {
        id: imgA
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(desk.width * 2, desk.height * 2)
        asynchronous: true
        opacity: desk.flip ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.ms("desktop.wallpaper"); easing.type: Easing.InOutQuad } }
    }
    Image {
        id: imgB
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(desk.width * 2, desk.height * 2)
        asynchronous: true
        opacity: desk.flip ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms("desktop.wallpaper"); easing.type: Easing.InOutQuad } }
    }
    onWallpaperChanged: {
        const target = flip ? imgA : imgB
        // the hidden image may already hold this picture (dark -> light -> dark): then no
        // status change fires, so flip to it here
        if (target.source == wallpaper && target.status === Image.Ready) { flip = !flip; sampler.go() }
        else target.source = wallpaper
    }
    Component.onCompleted: { if (Shell.mainScreen === modelData) Shell.probed["desktop"] = desk; imgA.source = wallpaper; sampler.go() }
    Connections {
        target: imgA
        function onStatusChanged() { if (imgA.status === Image.Ready && imgA.source == desk.wallpaper) { desk.flip = false; sampler.go() } }
    }
    Connections {
        target: imgB
        function onStatusChanged() { if (imgB.status === Image.Ready && imgB.source == desk.wallpaper) { desk.flip = true; sampler.go() } }
    }

    // how bright the strip under the menu bar is -> dark or light menu bar text
    Canvas {
        id: sampler
        width: 48; height: 4
        visible: false
        property string src: ""
        function go() {
            if (Shell.mainScreen !== desk.modelData) return
            src = desk.wallpaper
            loadImage(src)
            requestPaint()
        }
        onImageLoaded: requestPaint()
        onPaint: {
            if (!src || !isImageLoaded(src)) return
            const c = getContext("2d")
            c.drawImage(src, 0, 0, 48, 4)
            const d = c.getImageData(0, 0, 48, 1).data
            let sum = 0
            for (let i = 0; i < d.length; i += 4) sum += 0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2]
            Theme.wallpaperTopLuma = sum / (d.length / 4) / 255
        }
    }


    // ---- desktop icons --------------------------------------------------------------------
    // A folder that isn't there makes the model list the one the shell was started from (the home folder,
    // Move to Bin included): then there are no icons instead.
    readonly property string folderUrl: "file://" + Settings.desktopDir.split("/").map(encodeURIComponent).join("/")
    readonly property bool folderThere: { files.status; return files.count === 0 || String(files.get(0, "filePath")).startsWith(Settings.desktopDir + "/") }
    FolderListModel {
        id: files
        folder: desk.folderUrl
        showDirsFirst: true
        showHidden: false
        sortField: FolderListModel.Name
        onCountChanged: desk.pruneSelection()
    }

    function iconFor(name, isDir) {
        if (isDir) return Quickshell.iconPath("folder", true)
        const ext = name.split(".").pop().toLowerCase()
        const map = {
            pdf: "application-pdf", txt: "text-x-generic", md: "text-markdown", zip: "package-x-generic",
            gz: "package-x-generic", xz: "package-x-generic", tar: "package-x-generic", mp4: "video-x-generic",
            mkv: "video-x-generic", webm: "video-x-generic", mov: "video-x-generic", mp3: "audio-x-generic",
            flac: "audio-x-generic", ogg: "audio-x-generic", wav: "audio-x-generic", sh: "text-x-script",
            py: "text-x-python", js: "text-x-javascript", html: "text-html", json: "text-x-generic",
            desktop: "application-x-executable", iso: "application-x-cd-image", deb: "package-x-generic"
        }
        return Quickshell.iconPath(map[ext] || "text-x-generic", true)
    }
    // app shortcuts (.desktop) by path. Only files that may be run, or any download could dress up as something
    // else. All read at once and kept by path: the icons hand their rows on to other files
    property var apps: ({})
    Timer { id: appScan; interval: 60; onTriggered: if (appReader.running) restart(); else appReader.running = true }
    Process {
        id: appReader
        command: ["sh", "-c", "for f in \"$1\"/*.desktop; do [ -f \"$f\" ] && [ -x \"$f\" ] && { printf '\\036%s\\n' \"$f\"; sed -n '/^\\[Desktop Entry\\]/,/^\\[Desktop A/p' \"$f\"; }; done; true", "sh", Settings.desktopDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {}
                for (const part of text.split("\x1e").slice(1)) {
                    const g = k => { const m = part.match(new RegExp("^" + k + "=(.*)$", "m")); return m ? m[1].trim() : "" }
                    if (g("Name") && g("Type") === "Application") out[part.slice(0, part.indexOf("\n"))] = { name: g("Name"), icon: g("Icon") }
                }
                desk.apps = out
            }
        }
    }
    function isImage(name) { return /\.(png|jpe?g|gif|webp|bmp|svg)$/i.test(name) }

    // ---- grid: slot (col, row), col 0 = rightmost column, filled top to bottom ----------------
    readonly property int cellW: 92
    readonly property int cellH: 100
    readonly property int pitchX: 98
    readonly property int pitchY: 104
    readonly property int gridTop: Theme.barHeight + 12
    readonly property int rows: Math.max(1, Math.floor((height - Theme.barHeight - 110) / pitchY))
    readonly property int cols: Math.max(1, Math.floor((width - 14) / pitchX))
    function slotX(c) { return width - 14 - cellW - c * pitchX }
    function slotY(r) { return gridTop + r * pitchY }

    // saved slots by file name, shared by every screen: ~/.local/state/orchard/desktop-icons.json
    property var positions: ({})
    property bool posReady: false
    FileView {
        id: posFile
        path: Settings.stateDir + "/desktop-icons.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { const p = JSON.parse(text() || "{}"); if (p && typeof p === "object") desk.positions = p } catch (e) {}
            desk.posReady = true
        }
        onLoadFailed: desk.posReady = true
    }
    function savePositions(p) {
        const keep = {}
        for (let i = 0; i < files.count; i++) {
            const n = files.get(i, "fileName")
            if (p[n]) keep[n] = p[n]
        }
        positions = keep
        posFile.setText(JSON.stringify(keep, null, 1) + "\n")
    }

    // saved icons keep their slot; the rest fill the free slots in name order
    readonly property var layout: {
        const n = files.count, p = positions, R = rows, C = cols
        const out = {}, taken = {}, rest = []
        for (let i = 0; i < n; i++) {
            const name = files.get(i, "fileName")
            const s = p[name]
            if (s && s[0] >= 0 && s[0] < C && s[1] >= 0 && s[1] < R && !taken[s[0] + "," + s[1]]) {
                out[name] = [s[0], s[1]]
                taken[s[0] + "," + s[1]] = true
            } else rest.push(name)
        }
        let k = 0
        for (const name of rest) {
            while (taken[Math.floor(k / R) + "," + (k % R)]) k++
            out[name] = [Math.floor(k / R), k % R]
            k++
        }
        return out
    }

    // ---- selection (file paths) --------------------------------------------------------------
    property var selection: ({})
    readonly property int selCount: Object.keys(selection).length
    function selectOnly(path) { const s = {}; s[path] = true; selection = s }
    function addSel(path) { const s = Object.assign({}, selection); s[path] = true; selection = s }
    function toggleSel(path) { const s = Object.assign({}, selection); if (s[path]) delete s[path]; else s[path] = true; selection = s }
    function clearSel() { if (selCount) selection = {} }
    function selectAll() { const s = {}; if (folderThere) for (let i = 0; i < files.count; i++) s[files.get(i, "filePath")] = true; selection = s }
    function selectedPaths() {
        const out = []
        for (let i = 0; i < files.count; i++) { const f = files.get(i, "filePath"); if (selection[f]) out.push(f) }
        return out
    }
    function pruneSelection() {
        if (!selCount) return
        const s = {}
        let changed = false
        for (const f in selection) {
            if (files.indexOf("file://" + f) >= 0) s[f] = true
            else changed = true
        }
        if (changed) selection = s
    }

    // ---- dragging ------------------------------------------------------------------------------
    property bool dragging: false
    property real dragDx: 0
    property real dragDy: 0
    property bool animOn: false          // x/y Behaviors: only for drops / spring-backs, never while following the pointer
    property bool dropOk: true
    // the hand's speed while dragging, px/s
    property real dragVx: 0
    property real dragVy: 0
    property real dragT: 0
    function dragTo(dx, dy) {
        const now = Date.now(), dt = (now - dragT) / 1000
        if (dt > 0.1) { dragVx = 0; dragVy = 0 }
        else if (dt > 0) {
            const k = 1 - Math.exp(-dt / 0.04)
            dragVx += ((dx - dragDx) / dt - dragVx) * k
            dragVy += ((dy - dragDy) / dt - dragVy) * k
        }
        if (dt > 0) dragT = now
        dragDx = dx; dragDy = dy
    }
    Timer { id: animOff; interval: 2500; onTriggered: desk.animOn = false }

    // Lets go of the lifted icons: each goes on from under the hand, with the hand's speed, to `place()`'s slots.
    function letGo(place) {
        const held = [], fast = Date.now() - dragT < 80
        for (let i = 0; i < icons.count; i++) {
            const it = icons.itemAt(i)
            if (it && it.lifted) held.push([it, it.x, it.y])
        }
        animOn = true
        animOff.restart()
        dragging = false
        dragDx = 0
        dragDy = 0
        place()
        for (const h of held) h[0].glide(h[1], h[2], fast ? dragVx : 0, fast ? dragVy : 0)
    }
    function drop() {
        const moved = {}, targets = {}, others = {}
        let ok = Math.abs(dragDx) + Math.abs(dragDy) > 0
        const L = layout
        for (let i = 0; i < icons.count; i++) {
            const it = icons.itemAt(i)
            if (!it) continue
            const s = L[it.fileName] || [0, 0]
            if (it.sel) moved[it.fileName] = s
            else others[s[0] + "," + s[1]] = true
        }
        for (const name in moved) {
            const s = moved[name]
            const c = Math.round((width - 14 - cellW - (slotX(s[0]) + dragDx)) / pitchX)
            const r = Math.round((slotY(s[1]) + dragDy - gridTop) / pitchY)
            if (c < 0 || c >= cols || r < 0 || r >= rows || others[c + "," + r]) ok = false
            targets[name] = [c, r]
        }
        dropOk = ok
        if (!ok) { letGo(() => {}); return }
        // freeze the whole arrangement so auto-placed icons don't reflow around the moved ones
        const p = {}
        for (const name in L) p[name] = L[name]
        for (const name in targets) p[name] = targets[name]
        letGo(() => savePositions(p))
    }
    function cancelDrag() {
        if (!dragging) return
        dropOk = false
        letGo(() => {})
    }
    function cleanUp() {
        animOn = true
        dropOk = true
        animOff.restart()
        savePositions({})
    }

    // ---- Bin --------------------------------------------------------------------------------
    // where the Dock's Bin tile is on this screen (desktop coordinates), else a bottom-right guess
    function findBin(item, depth) {
        if (!item || depth > 12) return null
        if (item.label === "Bin" && item.item && item.item.id === "orchard:trash") return item
        const kids = item.children || []
        for (let i = 0; i < kids.length; i++) {
            const hit = findBin(kids[i], depth + 1)
            if (hit) return hit
        }
        return null
    }
    function binTarget() {
        const d = Shell.docks ? Shell.docks[modelData.name] : null
        if (d && d.visible && d.contentItem) {
            const tile = findBin(d.contentItem, 0)
            if (tile) {
                const p = tile.mapToItem(null, tile.width / 2, tile.height / 2)
                return { x: p.x, y: d.revealed === false ? height + 30 : height - d.height + p.y }
            }
        }
        return { x: width * 0.68, y: height - 40 }
    }
    property var pendingTrash: []
    function binSelected() {
        if (dragging) cancelDrag()
        const paths = selectedPaths()
        if (!paths.length) return
        const t = binTarget()
        for (let i = 0; i < icons.count; i++) {
            const it = icons.itemAt(i)
            if (it && it.sel) it.flyTo(t.x, t.y)
        }
        pendingTrash = paths
        selection = {}
        trashTimer.restart()
    }
    Timer {
        id: trashTimer
        interval: Motion.ms("desktop.bin")
        onTriggered: {
            binner.paths = desk.pendingTrash
            binner.command = ["gio", "trash", "--"].concat(desk.pendingTrash)
            binner.running = true
            desk.pendingTrash = []
            unflyTimer.restart()
        }
    }
    Process {
        id: binner
        property var paths: []
        onExited: code => {
            const went = paths.filter(f => files.indexOf("file://" + f) < 0 || code === 0)
            if (code === 0) Shell.sound("trash")
            else {
                unflyTimer.stop(); unflyTimer.triggered()
                Shell.ask({ title: paths.length === 1 ? "“" + paths[0].split("/").pop() + "” can’t be moved to the Bin." : "Some items can’t be moved to the Bin.",
                            body: "You may not have permission to change " + (paths.length === 1 ? "it." : "them.") })
            }
            if (went.length) desk.undo = { what: "Move to Bin", act: () => { unbinner.command = [Quickshell.shellDir + "/../bin/orchard", "unbin"].concat(went); unbinner.running = true } }
        }
    }
    Process {
        id: unbinner
        onExited: code => { if (code !== 0) Shell.ask({ title: "Some items can’t be put back.", body: "They may have been erased, or something with the same name is there now. Look in the Bin." }) }
    }
    // the last thing done to the files here, to take it back: Ctrl+Z or the desktop's menu
    property var undo: null
    function undoLast() { const u = undo; undo = null; if (u) u.act() }
    Connections { target: Trash; function onCountChanged() { if (Trash.count === 0 && desk.undo && desk.undo.what === "Move to Bin") desk.undo = null } }
    // anything still here after trashing failed (permissions, gone already): bring it back
    Timer {
        id: unflyTimer
        interval: 2500
        onTriggered: { for (let i = 0; i < icons.count; i++) { const it = icons.itemAt(i); if (it) it.unfly() } }
    }
    function openSelected() {
        for (let i = 0; i < icons.count; i++) { const it = icons.itemAt(i); if (it && it.sel) Apps.openFile(it.filePath, it.isApp) }
    }
    function iconOf(path) {
        for (let i = 0; i < icons.count; i++) { const it = icons.itemAt(i); if (it && it.filePath === path) return it }
        return null
    }

    // ---- Quick Look, renaming, arrows -----------------------------------------------------------
    function toggleLook() {
        if (Shell.quickLook) { Shell.quickLook = null; return }
        const f = selectedPaths()
        if (f.length) look(iconOf(f[0]))
    }
    function look(it) {
        if (!it) return
        Shell.quickLook = { screen: modelData, path: it.filePath, name: it.fileName, title: it.title, icon: String(it.icon),
                            isDir: it.fileIsDir, isApp: it.isApp, x: it.x + it.width / 2, y: it.y + 36 }
    }
    property string renaming: ""         // path of the file whose name is being typed
    function rename() {
        const f = selectedPaths(), it = f.length === 1 ? iconOf(f[0]) : null
        if (it && !it.isApp) renaming = f[0]      // a shortcut shows its app's name, not the file's
    }
    function renameTo(path, name) {
        renaming = ""
        const old = path.split("/").pop()
        name = name.trim()
        if (!name || name === old) return
        const no = why => Shell.ask({ title: "The name “" + name + "” can’t be used.", body: why })
        if (name === "." || name === ".." || name.includes("/")) return no("Try a name without “/” that isn’t only dots.")
        if (encodeURIComponent(name).replace(/%../g, "x").length > 255) return no("It is too long. Try a shorter one.")
        if (files.indexOf("file://" + path.slice(0, -old.length) + name) >= 0) return no("Another item here already has it. Choose a different name.")       // never over another file
        const p = {}, L = layout
        for (const n in L) p[n === old ? name : n] = L[n]     // it keeps its place
        renamed = { from: path, slots: p, to: path.slice(0, -old.length) + name }
        mover.command = ["mv", "-nT", "--", path, renamed.to]
        mover.running = true
    }
    property var renamed: null
    Process {
        id: mover
        onExited: code => {
            const r = desk.renamed, was = r.from.split("/").pop()
            if (code !== 0) { Shell.ask({ title: "“" + was + "” can’t be renamed.", body: "You may not have permission to change it." }); return }
            desk.positions = r.slots; afterMove.restart()
            desk.undo = r.undoing ? null : { what: "Rename", act: () => { desk.renameTo(r.to, was); if (desk.renamed) desk.renamed.undoing = true } }
        }
    }
    Timer { id: afterMove; interval: 250; onTriggered: { desk.savePositions(desk.positions); if (desk.iconOf(desk.renamed.to)) desk.selectOnly(desk.renamed.to) } }
    // the nearest icon that way; the first one when nothing is selected
    function step(dc, dr) {
        const f = selectedPaths(), from = f.length ? iconOf(f[0]) : null
        let best = null, bestD = Infinity
        for (let i = 0; i < icons.count; i++) {
            const it = icons.itemAt(i)
            if (!it || it === from) continue
            const c = it.slot[0] - (from ? from.slot[0] : 0), r = it.slot[1] - (from ? from.slot[1] : 0)
            if (from && (dc ? c * dc <= 0 : r * dr <= 0)) continue
            const d = from ? Math.abs(dc ? c : r) + 3 * Math.abs(dc ? r : c) : c * 1000 + r
            if (d < bestD) { bestD = d; best = it }
        }
        if (!best) return
        selectOnly(best.filePath)
        if (Shell.quickLook) look(best)
    }
    // Sort By: every icon gets a new place, in that order
    function sortBy(key) {
        const l = []
        for (let i = 0; i < files.count; i++)
            l.push({ n: files.get(i, "fileName"), d: files.get(i, "fileIsDir") ? 0 : 1, k: String(files.get(i, "fileSuffix")).toLowerCase(), t: files.get(i, "fileModified").getTime() })
        const name = (a, b) => a.n.localeCompare(b.n)
        l.sort(key === "date" ? (a, b) => b.t - a.t || name(a, b) : (a, b) => a.d - b.d || a.k.localeCompare(b.k) || name(a, b))
        const p = {}
        l.forEach((f, i) => p[f.n] = [Math.floor(i / rows), i % rows])
        animOn = true; dropOk = true; animOff.restart()
        savePositions(p)
    }

    // ---- right-click menus: only what can be done (context-menus.md: hide what can't, don't dim it) -------
    function deskMenu() {
        return (undo ? [{ text: "Undo " + undo.what, key: "Ctrl+Z", action: () => desk.undoLast() }, { sep: true }] : []).concat([
            { text: "New Folder", action: () => Quickshell.execDetached(["sh", "-c", "d=\"$1/untitled folder\"; n=\"$d\"; i=2; while [ -e \"$n\" ]; do n=\"$d $i\"; i=$((i+1)); done; mkdir -p \"$n\"", "sh", Settings.desktopDir]) },
            { sep: true },
            { text: "Change Wallpaper…", action: () => Shell.openSettings("wallpaper") },
            { text: "Sort By", submenu: [
                { text: "Name", action: () => desk.cleanUp() },
                { text: "Kind", action: () => desk.sortBy("kind") },
                { text: "Date Modified", action: () => desk.sortBy("date") }] },
            { sep: true },
            { text: "Open in Terminal", action: () => Apps.openTerminal() }
        ])
    }
    function iconMenu(ic) {
        const n = selCount
        return [
            { text: "Open", action: () => desk.openSelected() },
            { text: "Quick Look", action: () => desk.look(ic) },
            { sep: true },
        ].concat(n === 1 && !ic.isApp ? [{ text: "Rename", action: () => desk.rename() }] : [], [
            { text: n > 1 ? "Copy " + n + " Items" : "Copy", action: () => Quickshell.execDetached(["sh", "-c", "for f; do printf 'file://%s\\r\\n' \"$f\"; done | wl-copy -t text/uri-list", "sh"].concat(desk.selectedPaths())) },
            { sep: true },
            { text: "Show in Finder", action: () => Apps.openFinder(Settings.desktopDir) },
            { sep: true },
            { text: "Move to Bin", action: () => desk.binSelected() }
        ])
    }
    function probeMenu(name) { const it = name ? iconOf(Settings.desktopDir + "/" + name) : null; if (it) selectOnly(it.filePath); Shell.contextMenu(modelData, 900, 300, it ? iconMenu(it) : deskMenu()) }

    // ---- keyboard (only reaches us while the layer has on-demand focus) ------------------------
    Item {
        id: keys
        focus: true
        Keys.onPressed: ev => {
            const ctrl = (ev.modifiers & Qt.ControlModifier) !== 0
            if (ev.key === Qt.Key_Escape) { if (desk.dragging) desk.cancelDrag(); else if (Shell.quickLook) Shell.quickLook = null; else desk.clearSel(); ev.accepted = true }
            else if (ev.key === Qt.Key_Delete || (ctrl && ev.key === Qt.Key_Backspace)) { desk.binSelected(); ev.accepted = true }
            else if (ctrl && ev.key === Qt.Key_Z) { desk.undoLast(); ev.accepted = true }
            else if (ctrl && ev.key === Qt.Key_A) { desk.selectAll(); ev.accepted = true }
            else if (ev.key === Qt.Key_Space) { desk.toggleLook(); ev.accepted = true }
            else if (ctrl && (ev.key === Qt.Key_O || ev.key === Qt.Key_Down)) { Shell.quickLook = null; desk.openSelected(); ev.accepted = true }
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { if (Shell.quickLook) { Shell.quickLook = null; desk.openSelected() } else desk.rename(); ev.accepted = true }
            else if (ev.key === Qt.Key_Left) { desk.step(1, 0); ev.accepted = true }
            else if (ev.key === Qt.Key_Right) { desk.step(-1, 0); ev.accepted = true }
            else if (ev.key === Qt.Key_Up) { desk.step(0, -1); ev.accepted = true }
            else if (ev.key === Qt.Key_Down) { desk.step(0, 1); ev.accepted = true }
        }
    }

    // ---- empty desktop: rubber band + menu -------------------------------------------------------
    property bool banding: false
    property real bx0: 0
    property real by0: 0
    property real bx1: 0
    property real by1: 0
    property var bandBase: ({})
    function updateBand() {
        const x0 = Math.min(bx0, bx1), x1 = Math.max(bx0, bx1)
        const y0 = Math.min(by0, by1), y1 = Math.max(by0, by1)
        const s = Object.assign({}, bandBase)
        for (let i = 0; i < icons.count; i++) {
            const it = icons.itemAt(i)
            if (it && it.hits(x0, y0, x1, y1)) s[it.filePath] = true
        }
        // only reassign when it changed: every delegate rebinds on a new selection object
        const a = Object.keys(s), b = Object.keys(selection)
        if (a.length !== b.length || a.some(k => !selection[k])) selection = s
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: ev => {
            Shell.closePopup()
            desk.renameCommit()
            if (ev.button === Qt.RightButton) {
                desk.clearSel()
                Shell.contextMenu(desk.modelData, ev.x, ev.y, desk.deskMenu())
                return
            }
            const add = (ev.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0
            desk.bandBase = add ? Object.assign({}, desk.selection) : {}
            if (!add) desk.clearSel()
            desk.bx0 = desk.bx1 = ev.x
            desk.by0 = desk.by1 = ev.y
            desk.banding = Settings.s.desktopIcons
        }
        onPositionChanged: ev => {
            if (!desk.banding) return
            desk.bx1 = Math.max(0, Math.min(desk.width, ev.x))
            desk.by1 = Math.max(0, Math.min(desk.height, ev.y))
            desk.updateBand()
        }
        onReleased: desk.banding = false
        onCanceled: desk.banding = false
    }

    Item {
        id: iconLayer
        anchors.fill: parent
        visible: Settings.s.desktopIcons && desk.posReady

        Repeater {
            id: icons
            model: desk.folderThere ? files : null
            Item {
                id: ic
                required property int index
                required property string fileName
                required property string filePath
                required property bool fileIsDir
                width: desk.cellW; height: desk.cellH
                readonly property bool sel: desk.selection[filePath] === true
                readonly property var slot: desk.layout[fileName] || [Math.floor(index / desk.rows), index % desk.rows]
                readonly property bool lifted: desk.dragging && sel
                // an app's shortcut shows the app: its name and its icon
                readonly property var app: desk.apps[filePath] ?? null
                readonly property bool isApp: !!app
                readonly property string title: app ? app.name : fileName
                Accessible.role: Accessible.Button
                Accessible.name: title + (fileIsDir ? ", folder" : isApp ? ", application" : "")
                Accessible.selected: sel
                Accessible.onPressAction: Apps.openFile(filePath, isApp)
                readonly property url icon: app ? Apps.icon(app.icon) : desk.iconFor(fileName, fileIsDir)
                onFilePathChanged: if (fileName.endsWith(".desktop")) appScan.restart()
                Component.onCompleted: if (fileName.endsWith(".desktop")) appScan.restart()
                x: xs.value
                y: ys.value
                Spring { id: xs; target: desk.slotX(ic.slot[0]) + (ic.lifted ? desk.dragDx : 0); animate: desk.animOn && !ic.lifted; spec: Motion.spec(desk.dropOk ? "desktop.drop" : "desktop.back"); epsilon: 0.2 }
                Spring { id: ys; target: desk.slotY(ic.slot[1]) + (ic.lifted ? desk.dragDy : 0); animate: desk.animOn && !ic.lifted; spec: Motion.spec(desk.dropOk ? "desktop.drop" : "desktop.back"); epsilon: 0.2 }
                function glide(x0, y0, vx, vy) { xs.from(x0, vx); ys.from(y0, vy) }
                z: lifted || flying ? 10 : 0

                // band hit test: the icon tile + the label, like Finder (not the whole cell)
                function hits(x0, y0, x1, y1) {
                    const ix = x + 12, iy = y + 2
                    if (x1 >= ix && x0 <= ix + 68 && y1 >= iy && y0 <= iy + 68) return true
                    const lx = x + (width - labelBox.width) / 2, ly = y + labelBox.y
                    return x1 >= lx && x0 <= lx + labelBox.width && y1 >= ly && y0 <= ly + labelBox.height
                }

                // shrink + fade into the Dock's Bin
                property bool flying: false
                function flyTo(tx, ty) {
                    flying = true
                    flyX.to = tx - (x + width / 2)
                    flyY.to = ty - (y + 36)
                    binAnim.restart()
                }
                function unfly() {
                    if (!flying) return
                    binAnim.stop()
                    flying = false
                    shift.x = 0; shift.y = 0; shrink.xScale = 1; shrink.yScale = 1; body.opacity = 1
                }
                ParallelAnimation {
                    id: binAnim
                    NumberAnimation { id: flyX; target: shift; property: "x"; duration: Motion.ms("desktop.bin"); easing.type: Easing.InCubic }
                    NumberAnimation { id: flyY; target: shift; property: "y"; duration: Motion.ms("desktop.bin"); easing.type: Easing.InQuad }
                    NumberAnimation { target: shrink; property: "xScale"; to: 0.12; duration: Motion.ms("desktop.bin"); easing.type: Easing.InQuad }
                    NumberAnimation { target: shrink; property: "yScale"; to: 0.12; duration: Motion.ms("desktop.bin"); easing.type: Easing.InQuad }
                    NumberAnimation { target: body; property: "opacity"; to: 0; duration: Motion.ms("desktop.bin"); easing.type: Easing.InQuart }
                }

                Item {
                    id: body
                    anchors.fill: parent
                    opacity: ic.lifted ? 0.8 : 1
                    transform: [
                        Scale { id: shrink; origin.x: ic.width / 2; origin.y: 36 },
                        Translate { id: shift }
                    ]
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 2; width: 68; height: 68; radius: 6
                        color: Qt.rgba(0, 0, 0, 0.22)
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                        visible: ic.sel
                    }
                    Image {
                        id: pic
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6; width: 60; height: 60
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        sourceSize: Qt.size(128, 128)
                        // a picture still being written (screenshot, download) can't be read yet: tries again
                        // after 0.3, 0.6 … 9.6 s, meanwhile and if it never works a plain file icon
                        property int tries: 0
                        property bool broken: false
                        Connections { target: ic; function onFilePathChanged() { again.stop(); pic.tries = 0; pic.broken = false } }
                        source: desk.isImage(ic.fileName) && !ic.fileIsDir && !broken ? "file://" + ic.filePath.split("/").map(encodeURIComponent).join("/") : ic.icon
                        onStatusChanged: if (status === Image.Error && !broken) { broken = true; if (tries < 6) again.restart() }
                        Timer { id: again; interval: 300 * Math.pow(2, parent.tries); onTriggered: { parent.tries++; parent.broken = false } }
                    }
                    Rectangle {
                        id: labelBox
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 72
                        width: Math.min(parent.width, label.implicitWidth + 8); height: label.height + 2
                        radius: 4
                        color: ic.sel ? Theme.selection : "transparent"
                        // two lines like the Finder's: the first breaks between words, the second is shortened in the
                        // middle, so the end (a screenshot's time, the ending) can always be read
                        Column {
                            id: label
                            readonly property var lines: {
                                const t = ic.title, w = 88
                                if (fm.advanceWidth(t) <= w) return [t, ""]
                                let cut = 0
                                for (let k = t.indexOf(" "); k > 0; k = t.indexOf(" ", k + 1)) { if (fm.advanceWidth(t.slice(0, k)) > w) break; cut = k }
                                if (cut) return [t.slice(0, cut), t.slice(cut + 1)]
                                cut = t.length - 1
                                while (cut > 1 && fm.advanceWidth(t.slice(0, cut)) > w) cut--
                                return [t.slice(0, cut), t.slice(cut)]
                            }
                            // a third of the room for the start, the rest for the end: "2027…51.50.png"
                            function shorten(t) {
                                if (fm.advanceWidth(t) <= 88) return t
                                for (let n = t.length - 1; n > 3; n--) {
                                    const a = Math.round(n / 3), x = t.slice(0, a).replace(/\s+$/, "") + "…" + t.slice(t.length - (n - a)).replace(/^\s+/, "")
                                    if (fm.advanceWidth(x) <= 88) return x
                                }
                                return t
                            }
                            anchors.centerIn: parent
                            visible: desk.renaming !== ic.filePath
                            layer.enabled: !ic.sel
                            layer.effect: MultiEffect { shadowEnabled: true; shadowBlur: 0.3; shadowColor: Qt.rgba(0, 0, 0, 0.8); shadowVerticalOffset: 1 }
                            component Line: Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(88, Math.ceil(implicitWidth))
                                visible: text !== ""
                                textFormat: Text.PlainText
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideMiddle
                                font: fm.font
                                color: "white"
                            }
                            FontMetrics { id: fm; font.family: Theme.font; font.pixelSize: 12; font.weight: Font.Medium }
                            Line { text: label.lines[0] }
                            Line { text: label.shorten(label.lines[1]) }
                        }
                    }
                }

                // the name, being typed: Return keeps it, Esc forgets it, a click elsewhere keeps it too
                Loader {
                    active: desk.renaming === ic.filePath
                    z: 2
                    anchors.horizontalCenter: parent.horizontalCenter; y: 71
                    sourceComponent: Rectangle {
                        width: Math.max(60, Math.min(220, field.implicitWidth + 12)); height: 20
                        radius: 4
                        color: Theme.dark ? "#1e1e1e" : "white"
                        border.width: 2; border.color: Theme.accent
                        TextInput {
                            id: field
                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            text: ic.fileName
                            font.family: Theme.font; font.pixelSize: 12
                            color: Theme.text; selectionColor: Theme.selection; selectedTextColor: Theme.accentText
                            Component.onCompleted: {
                                forceActiveFocus()
                                const dot = ic.fileName.lastIndexOf(".")
                                if (dot > 0 && !ic.fileIsDir) select(0, dot); else selectAll()
                            }
                            Keys.onPressed: ev => {
                                if (ev.key === Qt.Key_Escape) { desk.renaming = ""; keys.forceActiveFocus(); ev.accepted = true }
                                else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { const t = text; keys.forceActiveFocus(); desk.renameTo(ic.filePath, t); ev.accepted = true }
                            }
                        }
                        Connections { target: desk; function onRenameCommit() { const t = field.text; keys.forceActiveFocus(); desk.renameTo(ic.filePath, t) } }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !ic.flying
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    property real px: 0
                    property real py: 0
                    property bool modClick: false
                    onPressed: ev => {
                        Shell.closePopup()
                        desk.renameCommit()
                        const p = mapToItem(iconLayer, ev.x, ev.y)
                        px = p.x; py = p.y
                        modClick = false
                        if (ev.button === Qt.RightButton) {
                            if (!ic.sel) desk.selectOnly(ic.filePath)
                            Shell.contextMenu(desk.modelData, p.x, p.y, desk.iconMenu(ic))
                            return
                        }
                        if (ev.modifiers & Qt.ControlModifier) { desk.toggleSel(ic.filePath); modClick = true }
                        else if (ev.modifiers & Qt.ShiftModifier) { desk.addSel(ic.filePath); modClick = true }
                        else if (!ic.sel) desk.selectOnly(ic.filePath)
                    }
                    onPositionChanged: ev => {
                        if (!(ev.buttons & Qt.LeftButton) || !ic.sel) return
                        const p = mapToItem(iconLayer, ev.x, ev.y)
                        const dx = p.x - px, dy = p.y - py
                        if (!desk.dragging && Math.abs(dx) + Math.abs(dy) < 5) return
                        if (!desk.dragging) { animOff.stop(); desk.animOn = false; desk.dragging = true }
                        desk.dragTo(dx, dy)
                    }
                    onReleased: ev => {
                        if (ev.button !== Qt.LeftButton) return
                        if (desk.dragging) desk.drop()
                        else if (!modClick) desk.selectOnly(ic.filePath)   // plain click inside a group: just this one
                    }
                    onCanceled: desk.cancelDrag()
                    onDoubleClicked: ev => { if (ev.button === Qt.LeftButton) Apps.openFile(ic.filePath, ic.isApp) }
                }
            }
        }
    }

    signal renameCommit()                // a click anywhere else

    // macOS selection rectangle
    Rectangle {
        visible: desk.banding && (width > 1 || height > 1)
        x: Math.min(desk.bx0, desk.bx1)
        y: Math.min(desk.by0, desk.by1)
        width: Math.abs(desk.bx1 - desk.bx0)
        height: Math.abs(desk.by1 - desk.by0)
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
        border.width: 1
        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.75)
    }
}
