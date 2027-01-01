import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.waffle.looks
import qs.modules.waffle.bar
import Quickshell
import Quickshell.Hyprland

AppButton {
    id: root

    required property var appEntry
    readonly property bool isSeparator: appEntry.appId === "SEPARATOR"
    property var desktopEntry: DesktopEntries.heuristicLookup(appEntry.appId)

    // Aendert sich die App-Liste (Installation, Update), werden alle Eintraege neu erzeugt und der alte ist tot:
    // neu nachschlagen, sonst fehlt der Name und ein Klick startet nichts
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() {
            if (!root.isSeparator) root.desktopEntry = DesktopEntries.heuristicLookup(root.appEntry.appId);
        }
    }

    Timer {
        // Retry looking up the desktop entry if it failed (e.g. database not loaded yet)
        property int retryCount: 5
        interval: 1000
        running: !root.isSeparator && root.desktopEntry === null && retryCount > 0
        repeat: true
        onTriggered: {
            retryCount--;
            root.desktopEntry = DesktopEntries.heuristicLookup(root.appEntry.appId);
        }
    }

    property bool active: root.appEntry.toplevels.some(t => t.activated)
    property bool hasWindows: appEntry.toplevels.length > 0

    // Symbol huepft beim Minimieren kurz nach unten, beim Zurueckholen nach oben
    function isMinimized(t) { return (t?.HyprlandToplevel?.workspace?.name ?? "").includes("minimized"); }
    function toggleWindow(top) {
        const address = `0x${top.HyprlandToplevel?.address}`;
        if (root.isMinimized(top)) { // activate() weckt versteckte Fenster nicht
            Hyprland.dispatch(`hl.dsp.focus({window = "address:${address}"})`);
        } else if (top.activated) { // Wie Windows: Klick auf das aktive Fenster minimiert es
            Quickshell.execDetached(["hyprctl", "eval", `glassy_minimize("${address}")`]);
        } else {
            top.activate();
        }
    }
    readonly property int minimizedCount: appEntry.toplevels.filter(t => root.isMinimized(t)).length
    property int lastMinimizedCount: 0
    onMinimizedCountChanged: {
        if (minimizedCount !== lastMinimizedCount && appEntry.toplevels.length > 0) {
            bounceAnim.distance = minimizedCount > lastMinimizedCount ? 5 : -5;
            bounceAnim.restart();
        }
        lastMinimizedCount = minimizedCount;
    }
    SequentialAnimation {
        id: bounceAnim
        property real distance: 5
        NumberAnimation { target: root; property: "iconShift"; to: bounceAnim.distance; duration: 167; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.85, 0, 0, 1, 1, 1] }
        NumberAnimation { target: root; property: "iconShift"; to: -bounceAnim.distance * 0.3; duration: 167; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.85, 0, 0.75, 1, 1, 1] }
        NumberAnimation { target: root; property: "iconShift"; to: 0; duration: 333; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.85, 0, 0, 1, 1, 1] }
    }

    signal hoverPreviewRequested()
    signal hoverPreviewDismissed()

    multiple: appEntry.toplevels.length > 1
    checked: active
    iconName: AppSearch.guessIcon(appEntry.appId)
    tryCustomIcon: false
    
    onHoverTimedOut: {
        root.hoverPreviewRequested()
    }

    onClicked: {
        root.hoverTimer.stop() // Prevents preview showing up when clicking to focus
        if (root.multiple) {
            root.hoverPreviewRequested()
        } else if (root.appEntry.toplevels.length === 1) {
            root.hoverPreviewDismissed()
            root.toggleWindow(root.appEntry.toplevels[0])
        } else {
            AppSearch.launch(root.desktopEntry)
        }
    }

    middleClickAction: () => {
        if (root.desktopEntry) {
            AppSearch.launch(root.desktopEntry)
        }
    }

    altAction: () => {
        root.hoverPreviewDismissed()
        root.hoverTimer.stop()
        contextMenu.active = true;
    }

    // Active indicator
    Rectangle {
        id: activeIndicator
        opacity: root.hasWindows ? 1 : 0
        anchors {
            horizontalCenter: root.background.horizontalCenter
            bottom: root.background.bottom
            bottomMargin: 1
        }

        implicitWidth: root.active ? 16 : 6
        implicitHeight: 3
        radius: height / 2

        color: root.active ? Looks.colors.accent : Looks.colors.accentUnfocused

        Behavior on implicitWidth {
            animation: Looks.transition.enter.createObject(this)
        }
        Behavior on color {
            animation: Looks.transition.color.createObject(this)
        }
        Behavior on opacity {
            animation: Looks.transition.opacity.createObject(this)
        }
    }

    BarToolTip {
        extraVisibleCondition: root.shouldShowTooltip && !root.hasWindows
        text: appEntry.appId === "glassy-settings" ? Translation.tr("Settings") : AppSearch.windowsName(appEntry.appId) || (desktopEntry ? Looks.appName(desktopEntry) : appEntry.appId)
    }

    BarMenu {
        id: contextMenu
        noSmoothClosing: false // On the real thing this is always smooth

        model: [
            ...((AppSearch.actions(root.desktopEntry).length > 0) ? AppSearch.actions(root.desktopEntry).map(action =>({
                iconName: action.icon,
                text: action.name,
                action: () => {
                    action.execute()
                }
            })).concat({ type: "separator" }) : []),
            {
                iconName: root.iconName,
                text: root.appEntry.appId === "glassy-settings" ? Translation.tr("Settings") : AppSearch.windowsName(root.appEntry.appId) || (root.desktopEntry ? Looks.appName(root.desktopEntry) : StringUtils.toTitleCase(appEntry.appId)),
                monochromeIcon: false,
                action: () => {
                    if (root.desktopEntry) {
                        AppSearch.launch(root.desktopEntry)
                    }
                }
            },
            {
                iconName: root.appEntry.pinned ? "pin-off" : "pin",
                text: root.appEntry.pinned ? Translation.tr("Unpin from taskbar") : Translation.tr("Pin to taskbar"),
                action: () => {
                    TaskbarApps.togglePin(root.appEntry.appId);
                }
            },
            ...(root.appEntry.toplevels.length > 0 ? [{
                iconName: "dismiss",
                text: root.multiple ? Translation.tr("Close all windows") : Translation.tr("Close window"),
                action: () => {
                    for (let toplevel of root.appEntry.toplevels) {
                        toplevel.close();
                    }
                }
            }] : []),
        ]
    }
}
