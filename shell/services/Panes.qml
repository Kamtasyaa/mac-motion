pragma Singleton
import QtQuick
import Quickshell
import qs.config

// The panes of System Settings: its sidebar and Spotlight both read them from here.
// id, t(itle), g(lyph), c(olour), k(eywords to find it by); a string is a gap in the sidebar.
Singleton {
    readonly property var all: [
        { id: "wifi", t: "Wi-Fi", g: "wifi", c: Theme.blue, k: "wireless internet network password" },
        { id: "bluetooth", t: "Bluetooth", g: "bluetooth", c: Theme.blue, k: "headphones devices accessories" },
        { id: "network", t: "Network", g: "globe", c: Theme.blue, k: "ethernet vpn internet" },
        { id: "battery", t: "Battery", g: "bolt.fill", c: Theme.green, k: "power energy low power mode percentage" },
        { sep: true },
        { id: "general", t: "General", g: "gearshape.fill", c: Theme.gray, k: "about desktop switch" },
        { id: "update", t: "Software Update", g: "arrow.clockwise", c: Theme.gray, k: "upgrade packages app store" },
        { id: "accessibility", t: "Accessibility", g: "person.fill", c: Theme.blue, k: "contrast motion transparency pointer shake vision keyboard" },
        { id: "appearance", t: "Appearance", g: "circle.lefthalf", c: "#1c1c1e", k: "dark mode light theme accent colour color glass" },
        { id: "controlcenter", t: "Control Centre", g: "switch.2", c: Theme.gray, k: "menu bar clock seconds battery percentage 24 hour center" },
        { id: "desktop", t: "Desktop & Dock", g: "macwindow", c: "#1c1c1e", k: "magnification hide minimise genie icons screenshots thumbnail zoom mission control" },
        { id: "displays", t: "Displays", g: "display", c: Theme.blue, k: "brightness resolution scale monitor screen" },
        { id: "wallpaper", t: "Wallpaper", g: "sun.min", c: "#00a0b8", k: "background desktop picture" },
        { sep: true },
        { id: "notifications", t: "Notifications", g: "bell.fill", c: Theme.red, k: "banners sound alerts" },
        { id: "sound", t: "Sound", g: "speaker.3", c: Theme.pink, k: "volume output input microphone audio effects" },
        { id: "focus", t: "Focus", g: "moon.fill", c: Theme.indigo, k: "do not disturb sharing silence" },
        { sep: true },
        { id: "lockscreen", t: "Lock Screen", g: "lock.fill", c: "#1c1c1e", k: "password sleep idle inactive display off minutes" },
        { id: "keyboard", t: "Keyboard", g: "keyboard", c: Theme.gray, k: "input sources layout shortcuts language" },
        { id: "trackpad", t: "Trackpad", g: "hand.point", c: Theme.gray, k: "mouse scroll natural tap tracking speed gestures" }
    ].filter(p => p.id !== "battery" || Sys.hasBattery)
    function find(id) { return all.find(p => p.id === id) ?? null }
    function search(q) { return all.filter(p => p.t && (p.t.toLowerCase().includes(q) || p.k.split(" ").some(w => w.startsWith(q)))) }
}
