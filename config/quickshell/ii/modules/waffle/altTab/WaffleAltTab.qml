pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.modules.common
import qs.modules.waffle.looks

// claudes-glassy: Alt+Tab wie in Windows 11. Alt halten, Tab/Umschalt+Tab waehlt, Loslassen wechselt.
Scope {
    id: root
    property bool active: false     // Alt ist noch gedrueckt
    property var windows: []        // beim Oeffnen eingefroren, zuletzt benutzte zuerst
    property int index: 0

    function address(t) { return `0x${t.HyprlandToplevel?.address}`; }
    function step(direction) {
        if (!root.active) {
            const order = t => HyprlandData.windowByAddress[root.address(t)]?.focusHistoryID ?? 9999;
            root.windows = [...ToplevelManager.toplevels.values].filter(t => t.HyprlandToplevel).sort((a, b) => order(a) - order(b));
            if (root.windows.length === 0) return;
            root.index = root.windows[0].activated ? 0 : -1;
            root.active = true;
            showTimer.restart();
        }
        root.index = (root.index + direction + root.windows.length * 2) % root.windows.length;
    }
    function commit() {
        if (!root.active) return;
        const target = root.windows[root.index];
        switchTimer.address = target ? root.address(target) : "";
        switchTimer.interval = panelLoader.active ? 90 : 1;
        root.cancel();
        switchTimer.restart();
    }
    function cancel() {
        showTimer.stop();
        root.active = false;
        panelLoader.active = false;
    }

    GlobalShortcut { name: "altTabNext"; description: "Alt+Tab: next window"; onPressed: root.step(1) }
    GlobalShortcut { name: "altTabPrevious"; description: "Alt+Tab: previous window"; onPressed: root.step(-1) }
    GlobalShortcut { name: "altTabCommit"; description: "Alt released: switch"; onPressed: root.commit(); onReleased: root.commit() }

    Timer { // erst wechseln, wenn das Auswahlfenster weg ist: sonst gibt Hyprland den Fokus ans alte Fenster zurueck
        id: switchTimer
        property string address: ""
        onTriggered: if (address) Quickshell.execDetached(["hyprctl", "eval", `glassy_switch_to("${address}")`])
    }

    Timer { // kurzes Antippen wechselt direkt, ohne dass etwas aufblitzt
        id: showTimer
        interval: 110
        onTriggered: panelLoader.active = true
    }

    Loader {
        id: panelLoader
        active: false
        sourceComponent: PanelWindow {
            id: panel
            WlrLayershell.namespace: "quickshell:wAltTab"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            Component.onCompleted: {
                const target = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name);
                if (target) panel.screen = target;
            }

            MouseArea { anchors.fill: parent; onClicked: root.cancel() }

            WRectangularShadow { target: box }
            Rectangle {
                id: box
                anchors.centerIn: parent
                focus: true
                Component.onCompleted: forceActiveFocus()
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) root.cancel();
                    else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) root.step(1);
                    else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) root.step(-1);
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.commit();
                    event.accepted = true;
                }
                Keys.onReleased: event => {
                    if (event.key === Qt.Key_Alt) root.commit();
                }
                color: Looks.colors.bg1Base
                radius: Looks.radius.large
                border.width: 1
                border.color: Looks.colors.bg2Border
                implicitWidth: flow.width + 32
                implicitHeight: flow.height + 32

                Flow {
                    id: flow
                    readonly property real tileWidth: 264
                    readonly property int columns: Math.max(1, Math.min(root.windows.length, Math.floor((panel.width * 0.85) / (tileWidth + spacing))))
                    // viele Fenster: kleinere Vorschau, damit alles auf den Schirm passt
                    readonly property int rows: Math.ceil(root.windows.length / columns)
                    readonly property real previewHeight: Math.max(60, Math.min(150, (panel.height * 0.85) / Math.max(1, rows) - 60))
                    anchors.centerIn: parent
                    width: columns * (tileWidth + spacing) - spacing
                    spacing: 12
                    Repeater {
                        model: root.windows
                        delegate: Rectangle {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property bool selected: index === root.index
                            width: flow.tileWidth
                            height: flow.previewHeight + 52
                            radius: Looks.radius.large
                            color: hover.containsMouse ? Looks.colors.bg2Hover : Looks.colors.bg1
                            border.width: selected ? 3 : 0
                            border.color: Looks.colors.accent

                            RowLayout {
                                id: header
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                height: 20
                                spacing: 8
                                WAppIcon {
                                    iconName: AppSearch.guessIcon(tile.modelData?.appId ?? "")
                                    implicitSize: 18
                                    tryCustomIcon: false
                                }
                                WText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignLeft
                                    elide: Text.ElideRight
                                    text: AppSearch.displayTitle(tile.modelData?.appId, tile.modelData?.title)
                                }
                            }
                            ScreencopyView {
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
                                captureSource: tile.modelData
                                live: false
                                constraintSize: Qt.size(tile.width - 24, flow.previewHeight)
                            }
                            MouseArea {
                                id: hover
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: { root.index = tile.index; root.commit(); }
                            }
                        }
                    }
                }
            }
        }
    }
}
