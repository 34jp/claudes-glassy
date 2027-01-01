pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather

Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: panelRoot
        required property var modelData

        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"

        StyledImage {
            anchors.fill: parent
            source: Config.options.background.wallpaperPath
            fillMode: Image.PreserveAspectCrop
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: menuLoader.active = false
            onClicked: event => {
                if (event.button !== Qt.RightButton) return;
                menuLoader.at = Qt.point(event.x, event.y);
                menuLoader.active = true;
            }
        }
        Loader { // jedes Mal neu, sonst greift das Schliessen bei Klick daneben nicht
            id: menuLoader
            property point at
            active: false
            sourceComponent: DesktopMenu {
                anchor.window: panelRoot
                at: menuLoader.at
                onDone: menuLoader.active = false
            }
        }
    }
}
