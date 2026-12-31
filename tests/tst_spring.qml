import QtQuick
import QtTest
import "../orchard/shell/motion"
import "../orchard/shell/motion/spring.js" as Solver

TestCase {
    id: tc
    name: "Spring"
    when: windowShown
    width: 100; height: 100; visible: true

    // plugins/mac-motion/Spring.hpp must give the same numbers (tests/spring_vectors.cpp wrote them)
    function test_same_as_plugin() {
        const x = new XMLHttpRequest(); x.open("GET", Qt.resolvedUrl("spring-vectors.json"), false); x.send()
        const rows = JSON.parse(x.responseText)
        verify(rows.length > 100)
        for (const [p, v, to, r, z, dt, p2, v2] of rows) {
            const s = Solver.step(p, v, to, r, z, dt)
            verify(Math.abs(s[0] - p2) < 1e-9 && Math.abs(s[1] - v2) < 1e-7, [p, v, to, r, z, dt, s, p2, v2].join(" "))
        }
    }
    function run(z, r, hz, secs, x, v, to) {
        let s = [x, v]
        for (let i = 0; i < Math.round(secs * hz); i++) s = Solver.step(s[0], s[1], to, r, z, 1 / hz)
        return s
    }
    function test_arrives_data() { return [{ z: 0.5 }, { z: 0.8 }, { z: 1 }, { z: 1.4 }] }
    function test_arrives(d) {
        const s = run(d.z, 0.4, 60, 4, 0, 0, 100)
        fuzzyCompare(s[0], 100, 1e-3); fuzzyCompare(s[1], 0, 1e-2)
    }
    function test_rate_independent_data() { return test_arrives_data() }
    function test_rate_independent(d) {
        const ref = Solver.step(0, 250, 100, 0.4, d.z, 0.2)
        for (const hz of [30, 60, 120, 240]) {
            const s = run(d.z, 0.4, hz, 0.2, 0, 250, 100)
            fuzzyCompare(s[0], ref[0], 1e-6); fuzzyCompare(s[1], ref[1], 1e-5)
        }
    }
    // the closed form really solves y'' = -w²y - 2ζwy'
    function test_equation_of_motion_data() { return test_arrives_data() }
    function test_equation_of_motion(d) {
        const w = 2 * Math.PI / 0.4, h = 1e-5
        for (const t of [0.03, 0.1, 0.3]) {
            const a = Solver.step(0, 50, 100, 0.4, d.z, t - h), b = Solver.step(0, 50, 100, 0.4, d.z, t), c = Solver.step(0, 50, 100, 0.4, d.z, t + h)
            fuzzyCompare((c[0] - a[0]) / (2 * h), b[1], 1e-2)
            fuzzyCompare((c[1] - a[1]) / (2 * h), -w * w * (b[0] - 100) - 2 * d.z * w * b[1], 1)
        }
    }
    function test_critical_has_no_jump_in_damping() {
        const a = Solver.step(0, 30, 100, 0.4, 0.9999, 0.1), b = Solver.step(0, 30, 100, 0.4, 1, 0.1), c = Solver.step(0, 30, 100, 0.4, 1.0001, 0.1)
        fuzzyCompare(a[0], b[0], 0.02); fuzzyCompare(c[0], b[0], 0.02)
    }
    function test_critical_never_overshoots() {
        let s = [0, 0]
        for (let i = 0; i < 600; i++) { s = Solver.step(s[0], s[1], 1, 0.4, 1, 1 / 120); verify(s[0] <= 1 + 1e-12) }
    }

    Spring { id: sp; spec: ({ response: 0.4, damping: 0.8 }) }
    function test_interrupt_keeps_position_and_velocity() {
        sp.jump(0); sp.target = 100; sp.stop()
        for (let i = 0; i < 6; i++) sp.advance(1 / 60)
        const x = sp.value, v = sp.velocity
        verify(v > 100)
        sp.target = 0; sp.stop()
        compare(sp.value, x); compare(sp.velocity, v)
        sp.advance(1e-4)
        fuzzyCompare(sp.value, x + v * 1e-4, 1e-3)
        verify(sp.value > x)                       // still carried forward, then turns
        for (let i = 0; i < 240; i++) if (sp.velocity !== 0 || sp.value !== 0) sp.advance(1 / 60)
        compare(sp.value, 0)
    }
    SignalSpy { id: spy; target: sp; signalName: "settled" }
    function test_live_run_stops_asking_for_frames() {
        sp.jump(0); spy.clear()
        sp.target = 100
        verify(sp.running)
        tryCompare(sp, "running", false, 4000)
        compare(sp.value, 100); compare(sp.velocity, 0); compare(spy.count, 1)
    }
    function test_not_animated_follows() {
        sp.animate = false; sp.target = 42
        compare(sp.value, 42); verify(!sp.running)
        sp.animate = true
    }
}
