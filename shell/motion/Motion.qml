pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.config

// The one place motion values come from: motion.json next to shell/. Saving the file applies it live.
Singleton {
    id: root
    property var values: ({})
    readonly property var fallback: ({ response: 0.35, damping: 1, duration: 0.3 })

    // spec("dock.gap") → { response, damping, … }
    function spec(path) {
        let v = values
        for (const k of path.split(".")) v = v ? v[k] : undefined
        v = v || fallback
        return reduced && !path.endsWith(".finger") ? calm(v) : v
    }
    // Reduce Motion: no bounce, nothing grows or slides in from somewhere, and what still moves is there
    // sooner. What is stuck to the hand stays stuck to it.
    readonly property bool reduced: Settings.s.reduceMotion
    function calm(v) {
        const o = Object.assign({}, v)
        if (o.damping !== undefined) o.damping = 1
        if (o.response !== undefined) o.response = Math.min(0.2, o.response)
        if (o.from !== undefined) o.from = 1
        if (o.slide !== undefined) o.slide = 0.001
        if (o.kick !== undefined) o.kick = 0
        if (o.height !== undefined) o.height = 0
        return o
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
