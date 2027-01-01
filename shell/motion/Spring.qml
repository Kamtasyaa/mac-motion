import QtQuick
import "spring.js" as Solver

// One animated number: position + velocity + target. Changing `target` mid-flight keeps both the
// position and the velocity. Asks for frames only while it moves.
FrameAnimation {
    id: root
    property real target: 0
    property real value: 0
    property real velocity: 0                     // units per second
    property var spec: ({ response: 0.4, damping: 1 })
    property real epsilon: 0.001                  // distance that no longer shows
    property bool animate: true                   // false: follow the target without moving
    property var initial: undefined               // where to start from when created (default: at the target)
    property bool ready: false
    property bool held: false                     // a hand has it: `value` is set from outside, nothing moves by itself
    property bool fresh: false                    // no frame shown yet since it started
    signal settled()

    running: false
    onTargetChanged: if (ready) go()
    onAnimateChanged: if (ready && !animate) jump(target)
    Component.onCompleted: { value = initial === undefined ? target : initial; ready = true; go() }

    function go() {
        if (held) return
        if (!animate) { jump(target); return }
        if (value === target && velocity === 0) return
        if (!running) { fresh = true; start() }
    }
    // be there now, standing still
    function jump(v) {
        const moving = running
        stop()
        velocity = 0
        value = v
        if (target !== v) target = v
        if (moving) settled()
    }
    // start from somewhere else (a release, an entrance), optionally already moving
    function from(v, speed) {
        value = v
        velocity = speed || 0
        go()
    }
    function hold() { held = true; stop(); velocity = 0 }
    function release(speed) { held = false; velocity = speed || 0; go() }
    // push without changing the target
    function kick(speed) { velocity += speed; go() }
    function advance(dt) {
        const s = Solver.step(value, velocity, target, spec.response, spec.damping, dt)
        if (Solver.settled(s[0], s[1], target, spec.response, epsilon)) {
            stop()
            velocity = 0
            value = target
            settled()
            return
        }
        velocity = s[1]
        value = s[0]
    }
    // a stall (> 50 ms) must not swallow the whole motion
    // ... and whatever was loaded before the first frame is not part of the motion either
    onTriggered: {
        const dt = Math.min(frameTime, fresh ? 1 / 60 : 0.05)
        fresh = false
        advance(dt)
    }
}
