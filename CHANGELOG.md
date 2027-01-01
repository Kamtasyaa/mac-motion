# Changelog

All notable changes to this project are listed here ([Keep a Changelog](https://keepachangelog.com), [SemVer](https://semver.org)).

## [Unreleased]

- Everything works from the keyboard: Super+F2 menu bar, Super+F3 Dock, Super+, System Settings; arrows, Tab, Space,
  Return and Esc in menus (typing finds an item), panels, alerts, the Dock, the app grid and Mission Control (the
  arrows go from window to window and up into the Spaces). A ring shows where you are; controls have names for a
  screen reader.
- System Settings: new Accessibility, Lock Screen and Software Update panes; the sidebar search finds single
  settings. Asked for again, the window comes to the front, out of the Dock too; it used to do nothing visible.
- Restart, Shut Down and Log Out close the apps first and stop, by name, if one stays open.
- Desktop: Ctrl+Z (or the right-click menu) takes back Move to Bin and Rename; a name that can't be used and a file
  that can't be moved say why instead of doing nothing.
- Text on glass reads at 4.5 to 1 with a window of the opposite colour behind it; selections and buttons use the
  shade of the accent that carries white text. Increase contrast makes panels solid, lines and borders strong.
- Notifications: their buttons, the time the app asked for, stacks that open, nothing shown while the screen is shared.
- Wi-Fi: a wrong password says so, the password can be shown, open networks join without one.
- Fixed: Fill, Left, Right … (Super+arrows, Window ▸ Move & Resize) put the title bar under the menu bar.
- Fixed: a window chosen from a menu with the keyboard, or in Mission Control, lost the focus again at once.
- Fixed: Force Quit on System Settings took the whole shell down.
- Fixed: `orchard lock --immediate` (`lock_on_start`) did not lock with hyprlock 0.9.8; a lock screen that can't read
  its look falls back to hyprlock's own.
- Fixed: a restart of the shell pulled every window onto one Space; names in the Dock could stay file names after login.
- Security: window titles, file, network and device names are shown as plain text. A web page's title could load a
  remote picture into Mission Control. Notifications load no remote pictures.
- Fixed: Mission Control flashed the app's icon over the windows as it opened, and as it closed after a
  quick swipe down; a hard flick no longer shrinks the windows a fifth too much and back.
- Mission Control: title bars fly along with their windows, the Spaces bar shows real pictures of the
  windows, and what the pointer is on answers softly.
- Quick Look on the desktop: Space (or right-click) shows pictures, PDFs, films and texts; the arrows go
  on to the next file, Return opens it. Return on an icon renames it. Sort By Kind and Date Modified work.
- App shortcuts on the desktop show the app's name and icon (only files that may be run).
- After Apple's Human Interface Guidelines: new Increase contrast and Reduce motion (System Settings →
  Accessibility), text that reads at 4.5 to 1 in light mode too, nothing smaller than 10 pt, right-click
  menus without dimmed items, no "Reopen windows" box that did nothing, denser glass behind Settings.
- The volume and brightness panel slides in and out; buttons and switches answer to the pointer.
- Fixed: "Switch to …" in the Apple menu stopped half-way (your own desktop came up without its
  bar and `rice` still said orchard). The shell ran `rice` itself, and stopping
  orchard-session.target killed it along with the shell; it runs from Hyprland now.
- Fixed: the wallpaper stayed on the old day/night picture after a second Light/Dark change.
- `rice switch` takes a lock, so two switches at once (menu plus shortcut) wait for each other.
- Terminal is glass: kitty at 78 % with a compositor blur (`background_blur`: kitty 0.51 and GTK
  4.24 speak ext-background-effect, and an app that asks for no region gets no blur from
  Hyprland 0.57) and a matching translucent title bar (hyprbars `bar_blur`). Reduce Transparency
  keeps it solid. hyprglass stays off windows with a hyprbars bar (it drew a dark band under it).
- Optional real refraction via the hyprglass plugin (`orchard glass on|off|stats`, or System
  Settings → Appearance → Liquid Glass refraction): built pinned to your Hyprland on first use,
  glass on the shell's layers and on orchard's own windows; the shell's rim steps back while it
  runs. System Settings and About This Mac are glass windows now, with Tahoe's floating sidebar.
- Liquid Glass: menus, popovers, notifications and the Dock get a specular rim (lit from the top
  left and the opposite corner), a lens band along the edge and a faint sheen, from one static
  shader (`widgets/Glass.qml`, no texture reads, nothing animates). Clearer tints and blur
  vibrancy 0.40. Reduce Transparency keeps the plain hairline.
- One Space per screen: `orchard gather` (runs at start) pulls windows from a screen's other
  workspaces onto the one it shows; Super+1…9 / Ctrl+Super+arrows / sideways swipes are gone, so
  switching apps never hops workspaces. Restored windows go back to their own Space and screen.
- `rice.conf` `default_enter`: a command run after switching back to your own desktop. Things your
  `hyprland.lua` starts only in `hyprland.start` (a plain `swaybg` wallpaper) never came back,
  because a reload doesn't fire it and a login into orchard never ran it.

### Added

- Discord banners and sounds stay quiet while the screen is shared (portal capture by anything
  but an always-on recorder like OBS); they still land in Notification Center. Toggle in Settings → Focus.

- App looks: `orchard apps-look orchard|restore|status`. Vivaldi and Discord (through pattern's new
  `tahoe-dark` / `tahoe-light` themes) and Spotify (Spicetify theme `Orchard`) look like macOS while
  orchard runs, follow Light / Dark, and get their own theme back when you leave. State is saved and
  the touched files backed up under `~/.local/state/orchard/app-looks/`.
- `orchard leave`: the rice `leave` hook (restores windows and app looks). Older installs are
  migrated on the next `look-apply`.

### Changed

- Keys follow Windows / Linux instead of macOS: Alt+Tab, Alt+F4, Super+S Spotlight, Super+arrows
  snap, Super+Tab Mission Control, Ctrl+Super+arrows Spaces, Super+L lock, Ctrl+Shift+Esc Force
  Quit, Print / Super+Shift+S screenshots, Super+Space keyboard layout. Ctrl and Alt are no longer
  remapped, so apps keep their own shortcuts; menu labels show the key the app really gets.

### Fixed

- Units in `replace_units` that live in `~/.config/systemd/user` (like a custom waybar.service)
  came back as soon as the desktop's session target started: `mask --runtime` loses to that
  directory. Masks now go in `$XDG_RUNTIME_DIR/systemd/user.control`.
- orchard-snap window edges: the grab band is now 5 px outside to 4 px inside the frame (a bit more
  at the corners) and reaches into the top of the title bar without hyprbars taking the press.
  Clicks always reach the window you see: windows hidden behind a fullscreen app, popups, the menu
  bar and the Dock no longer catch them. Letting go of a title-bar drag anywhere on the menu bar
  fills the screen. Only real fullscreen sends the other windows behind when you pick it.
- orchard-snap can be reloaded: it was built with unique symbols, so glibc never unloaded it and
  `hyprctl plugin unload` + `load` of the same file quietly brought the old build back.

## [0.1.0] - 2026-12-12

- First release.
