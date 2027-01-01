pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// macOS Tahoe look: system colours, materials (glass), type and metrics.
Singleton {
    id: root

    property date now: new Date()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.now = new Date() }

    readonly property string appearance: Settings.s.appearance
    readonly property bool dark: appearance === "dark"
        || (appearance === "auto" && (now.getHours() < 7 || now.getHours() >= 19))

    // ---- accent -------------------------------------------------------------------------
    // current wallpaper as a URL (the Tahoe day/night pair unless a picture is chosen)
    readonly property string wallpaperUrl: {
        const w = Settings.s.wallpaper
        if (!w) return "file://" + Settings.dataDir + "/wallpapers/" + (dark ? "MacTahoe-night.jpeg" : "MacTahoe-day.jpeg")
        return w.startsWith("/") ? "file://" + w : w
    }
    // The system colours of Apple's guide (color.md). Each has a second set for Increase Contrast; its light
    // half is also what carries white text at 4.5 to 1, so selections and buttons are filled with that one.
    readonly property var palette: ({       // light, dark, more contrast light, more contrast dark
        red:    ["#ff383c", "#ff4245", "#e9152d", "#ff6165"],
        orange: ["#ff8d28", "#ff9230", "#c55300", "#ffa056"],
        yellow: ["#ffcc00", "#ffd600", "#a16a00", "#fedf43"],
        green:  ["#34c759", "#30d158", "#008932", "#4ad968"],
        blue:   ["#0088ff", "#0091ff", "#1e6ef4", "#5cb8ff"],
        indigo: ["#6155f5", "#6d7cff", "#564ade", "#a7aaff"],
        purple: ["#cb30e0", "#db34f2", "#b02fc2", "#ea8dff"],
        pink:   ["#ff2d55", "#ff375f", "#e7124d", "#ff8ac4"],
        gray:   ["#8e8e93", "#8e8e93", "#6c6c70", "#aeaeb2"]
    })
    function system(name) { return palette[name][(strong ? 2 : 0) + (dark ? 1 : 0)] }
    readonly property color blue: system("blue")
    readonly property color indigo: system("indigo")
    readonly property color purple: system("purple")
    readonly property color pink: system("pink")
    readonly property color gray: system("gray")
    readonly property string accentName: ({ multicolor: "blue", graphite: "gray" })[Settings.s.accent] || (palette[Settings.s.accent] ? Settings.s.accent : "blue")
    readonly property var accents: ({
        multicolor: system("blue"), blue: blue, purple: purple, pink: pink, red: red,
        orange: orange, yellow: yellow, green: green, graphite: gray
    })
    readonly property color accent: system(accentName)
    readonly property color selection: palette[accentName][2]     // the fill under accentText
    readonly property color accentText: "#ffffff"

    // ---- text ---------------------------------------------------------------------------
    readonly property color text:       dark ? Qt.rgba(1, 1, 1, 0.88) : Qt.rgba(0, 0, 0, 0.85)
    // measured by tests/contrast.py: 4.5 to 1 for anything to be read, hints included; on glass too, with a window
    // of the opposite colour behind it (tests/glass_text.py)
    readonly property bool strong: Settings.s.increaseContrast
    readonly property color textSecondary: dark ? Qt.rgba(1, 1, 1, strong ? 0.92 : 0.81) : Qt.rgba(0, 0, 0, strong ? 0.84 : 0.72)
    readonly property color textTertiary:  dark ? Qt.rgba(1, 1, 1, strong ? 0.80 : 0.68) : Qt.rgba(0, 0, 0, strong ? 0.76 : 0.65)
    readonly property color textDisabled:  dark ? Qt.rgba(1, 1, 1, strong ? 0.48 : 0.34) : Qt.rgba(0, 0, 0, strong ? 0.45 : 0.28)

    // ---- materials ----------------------------------------------------------------------
    // Hyprland blurs everything behind these layers; the fill only tints the glass and
    // widgets/Glass.qml adds the Liquid Glass rim + lens band on top.
    readonly property bool solid: Settings.s.reduceTransparency || strong     // more contrast: no glass either, as on a Mac
    // hyprglass (`orchard glass on`) bends the light behind the layers: the shell's own rim
    // steps back so the two don't stack
    property bool glassPlugin: false
    function refreshGlassPlugin() { glassFlag.reload() }
    FileView {
        id: glassFlag
        path: Settings.configDir + "/glass-plugin"
        printErrors: false
        onLoaded: root.glassPlugin = true
        onLoadFailed: root.glassPlugin = false
    }
    readonly property color menu:        solid ? (dark ? "#2a2a2c" : "#ececec")
                                               : (dark ? Qt.rgba(0.12, 0.12, 0.13, glassPlugin ? 0.36 : 0.56) : Qt.rgba(0.97, 0.97, 0.98, glassPlugin ? 0.54 : 0.60))
    readonly property color popover:     solid ? (dark ? "#2a2a2c" : "#f0f0f0")
                                               : (dark ? Qt.rgba(0.11, 0.11, 0.12, glassPlugin ? 0.36 : 0.52) : Qt.rgba(0.96, 0.96, 0.97, glassPlugin ? 0.52 : 0.58))
    readonly property color hud:         dark ? Qt.rgba(0.10, 0.10, 0.11, 0.62) : Qt.rgba(0.97, 0.97, 0.98, 0.66)
    readonly property color dock:        solid ? (dark ? "#323234" : "#e6e6e6")
                                               : (dark ? Qt.rgba(0.17, 0.17, 0.18, glassPlugin ? 0.13 : 0.28) : Qt.rgba(1, 1, 1, glassPlugin ? 0.13 : 0.20))
    readonly property color module:      dark ? Qt.rgba(1, 1, 1, glassPlugin ? 0.05 : 0.10) : Qt.rgba(1, 1, 1, 0.55)
    readonly property color moduleHover: dark ? Qt.rgba(1, 1, 1, glassPlugin ? 0.11 : 0.16) : Qt.rgba(1, 1, 1, 0.75)
    readonly property color fill:        dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color fillStrong:  dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color separator:   dark ? Qt.rgba(1, 1, 1, strong ? 0.35 : 0.12) : Qt.rgba(0, 0, 0, strong ? 0.35 : 0.10)
    // the hairline + inner highlight that make Tahoe glass read as glass
    readonly property color rim:         dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.75)
    readonly property color outline:     strong ? (dark ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.55)) : dark ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.14)
    readonly property color shadow:      Qt.rgba(0, 0, 0, dark ? 0.55 : 0.28)

    // windows (System Settings, About This Mac, dialogs)
    readonly property color window:      dark ? "#1e1e1e" : "#ffffff"
    readonly property color sidebar:     dark ? Qt.rgba(0.16, 0.16, 0.17, 0.80) : Qt.rgba(0.93, 0.93, 0.94, 0.80)
    // Liquid Glass windows (System Settings, About): translucent body Hyprland blurs, with a
    // floating glass sidebar on top
    readonly property color windowGlass: solid ? window
                                               : (dark ? Qt.rgba(0.11, 0.11, 0.12, glassPlugin ? 0.68 : 0.80) : Qt.rgba(0.985, 0.985, 0.99, glassPlugin ? 0.78 : 0.82))
    readonly property color sidebarGlass: solid ? sidebar
                                                : (dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(1, 1, 1, 0.50))
    readonly property color group:       dark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.035)
    readonly property color groupBorder: dark ? Qt.rgba(1, 1, 1, strong ? 0.35 : 0.07) : Qt.rgba(0, 0, 0, strong ? 0.35 : 0.06)
    readonly property color control:     dark ? Qt.rgba(1, 1, 1, 0.16) : "#ffffff"
    readonly property color controlBorder: dark ? Qt.rgba(1, 1, 1, strong ? 0.5 : 0.08) : Qt.rgba(0, 0, 0, strong ? 0.5 : 0.12)
    readonly property color switchOff:   dark ? Qt.rgba(1, 1, 1, strong ? 0.35 : 0.16) : Qt.rgba(0, 0, 0, strong ? 0.35 : 0.09)

    // traffic lights
    readonly property color close:    "#ff5f57"
    readonly property color minimize: "#febc2e"
    readonly property color zoom:     "#28c840"
    readonly property color lightsIdle: dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.14)

    readonly property color red: system("red")
    readonly property color green: system("green")
    readonly property color orange: system("orange")
    readonly property color yellow: system("yellow")

    // red words on a surface: the plain red is a fill, as text it is too light on white
    readonly property color redText: dark ? palette.red[3] : "#d0122a"

    // ---- menu bar -----------------------------------------------------------------------
    // Tahoe has no menu bar background: the text colour follows the wallpaper behind it.
    property real wallpaperTopLuma: 0.3
    readonly property bool barLight: Settings.s.menuBarBackground ? !dark : wallpaperTopLuma > 0.58
    readonly property color barText: barLight ? Qt.rgba(0, 0, 0, 0.86) : Qt.rgba(1, 1, 1, 0.96)
    readonly property color barTextDim: barLight ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.5)
    readonly property color barHighlight: barLight ? Qt.rgba(0, 0, 0, 0.10) : Qt.rgba(1, 1, 1, 0.22)
    readonly property color barBackground: dark ? Qt.rgba(0.08, 0.08, 0.09, 0.55) : Qt.rgba(1, 1, 1, 0.55)

    // ---- type ---------------------------------------------------------------------------
    readonly property string font: "SF Pro Text"
    readonly property string fontDisplay: "SF Pro Display"
    readonly property string fontRounded: "SF Pro Rounded"
    readonly property string fontMono: "SF Mono"
    readonly property string appleLogo: ""

    // ---- metrics (logical px = macOS points) ---------------------------------------------
    readonly property int barHeight: 25
    readonly property int menuRadius: 12
    readonly property int menuItemHeight: 24
    readonly property int menuItemRadius: 7
    readonly property int menuPad: 5
    readonly property int popoverRadius: 22
    readonly property int moduleRadius: 18
    readonly property int windowRadius: 16

    // ---- motion -------------------------------------------------------------------------
    readonly property int fast: 120
    readonly property int medium: 220
    readonly property int slow: 380
}
