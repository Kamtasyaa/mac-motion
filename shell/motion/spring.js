.pragma library
// Closed-form damped spring, mass 1. The same maths as plugins/mac-motion/Spring.hpp;
// tests/spring-vectors.json holds both to the same numbers.
// stiffness = (2π/response)², damping = 4π·dampingFraction/response

// state after dt seconds, as [value, velocity]
function step(x, v, target, response, zeta, dt) {
    if (!(dt > 0)) return [x, v]
    if (!(response > 0)) return [target, 0]
    var w = 2 * Math.PI / response
    var y = x - target
    var e = Math.exp(-zeta * w * dt)
    var d = 1 - zeta * zeta
    if (Math.abs(d) < 1e-6) {
        var b = v + w * y
        return [target + e * (y + b * dt), e * (v - b * w * dt)]
    }
    var wd = w * Math.sqrt(Math.abs(d))
    var c = d > 0 ? Math.cos(wd * dt) : Math.cosh(wd * dt)
    var s = d > 0 ? Math.sin(wd * dt) : Math.sinh(wd * dt)
    return [target + e * (y * c + (v + zeta * w * y) / wd * s),
            e * (v * c - (zeta * w * v + w * w * y) / wd * s)]
}

// close enough to stop: neither the distance left nor what the speed can still add is visible
function settled(x, v, target, response, epsilon) {
    return Math.abs(x - target) < epsilon && Math.abs(v) * response / (2 * Math.PI) < epsilon
}
