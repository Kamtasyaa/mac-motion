pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The one place motion values come from: motion.json next to shell/. Saving the file applies it live.
Singleton {
    id: root
    property var values: ({})
    readonly property var fallback: ({ response: 0.35, damping: 1, duration: 0.3 })

    // spec("dock.gap") → { response, damping, … }
    function spec(path) {
        let v = values
        for (const k of path.split(".")) v = v ? v[k] : undefined
        return v || fallback
    }
    // the few things that are not springs: a time in ms
    function ms(path) { return 1000 * (spec(path).duration || 0.3) }
    FileView {
        path: Quickshell.shellDir + "/../motion.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.values = JSON.parse(text()) }
            catch (e) { console.warn("motion.json: " + e + " (keeping the previous values)") }
        }
    }
}
