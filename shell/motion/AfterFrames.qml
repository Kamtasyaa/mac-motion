import QtQuick

// Runs `done` after a number of frames, however long those take (hand-overs between two pictures
// must wait for frames, not for milliseconds).
FrameAnimation {
    id: root
    property int count: 2
    property int seen: 0
    signal done()
    running: false
    function begin() { seen = 0; restart() }
    onTriggered: if (++seen > count) { stop(); done() }
}
