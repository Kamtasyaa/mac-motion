pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import qs.config

Singleton {
    readonly property string home: (Quickshell.env("XDG_DATA_HOME") || Settings.home + "/.local/share") + "/Trash"
    readonly property bool full: files.count > 0
    readonly property int count: files.count
    FolderListModel {
        id: files
        folder: "file://" + home + "/files"
        showHidden: true
        showDirs: true
    }
    function empty() {
        Quickshell.execDetached(["sh", "-c", 'for d in "$1/files" "$1/info"; do [ -d "$d" ] && find "$d" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +; done; rm -f "$1/directorysizes"', "sh", home])
        Shell.sound("trash")
    }
}
