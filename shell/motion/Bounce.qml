import QtQuick

// The Dock's launch bounce: a ball under constant gravity. Told to stop in mid-air, it finishes
// the hop it is in and lands.
FrameAnimation {
    id: root
    property bool bouncing: false
    property real period: 0.62
    property real height: 24
    property real phase: 0
    readonly property real lift: 4 * height * phase * (1 - phase)
    running: false
    onBouncingChanged: if (bouncing && !running) { phase = 0; start() }
    onTriggered: {
        const p = phase + Math.min(frameTime, 0.05) / period
        if (p < 1) phase = p
        else if (bouncing) phase = p % 1
        else { phase = 0; stop() }
    }
}
