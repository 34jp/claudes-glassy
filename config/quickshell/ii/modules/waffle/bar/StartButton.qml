import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.waffle.looks

// TODO: Replace the icon with QMLized svg (with /usr/lib/qt6/bin/svgtoqml) for proper micro-animation
AppButton {
    id: root

    leftInset: Config.options.waffles.bar.leftAlignApps ? 12 : 0
    iconName: down ? "start-here-pressed" : "start-here"

    checked: GlobalStates.searchOpen && LauncherSearch.query === ""
    onClicked: {
        GlobalStates.searchOpen = !GlobalStates.searchOpen;
    }

    BarToolTip {
        id: tooltip
        text: Translation.tr("Start")
        extraVisibleCondition: root.shouldShowTooltip
    }

    function openSettings(page) {
        Quickshell.execDetached(["env", `WINSET_PAGE=${page}`, "qs", "-p", Quickshell.shellPath("winsettings.qml")]);
    }

    altAction: () => {
        contextMenu.active = true;
    }

    BarMenu {
        id: contextMenu

        // Reihenfolge wie Win+X in Windows 11
        model: [
            { text: Translation.tr("Installed apps"), action: () => { root.openSettings("apps"); } },
            { text: Translation.tr("System"), action: () => { root.openSettings("system"); } },
            { text: Translation.tr("Network Connections"), action: () => { root.openSettings("network"); } },
            { type: "separator" },
            { text: Translation.tr("Terminal"), action: () => { Quickshell.execDetached(["bash", "-c", Config.options.apps.terminal]); } },
            { text: Translation.tr("Terminal (Admin)"), action: () => { Quickshell.execDetached(["kitty", "sudo", "-i"]); } },
            { type: "separator" },
            { text: Translation.tr("Task Manager"), action: () => { Quickshell.execDetached(["bash", "-c", Config.options.apps.taskManager]); } },
            { text: Translation.tr("Settings"), action: () => { root.openSettings("system"); } },
            { text: Translation.tr("File Explorer"), action: () => { Qt.openUrlExternally(Directories.home); } },
            { text: Translation.tr("Search"), action: () => { GlobalStates.searchOpen = true; } },
            { type: "separator" },
            { text: Translation.tr("Shut down or sign out"), action: () => { GlobalStates.sessionOpen = true; } },
            { text: Translation.tr("Desktop"), action: () => { Quickshell.execDetached(["hyprctl", "eval", "glassy_show_desktop()"]); } },
        ]
    }
}
