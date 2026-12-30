import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.modules.common
import qs.modules.waffle.looks

// claudes-glassy: Rechtsklick auf den Desktop, wie in Windows 11
PopupWindow {
    id: root
    required property point at
    signal done
    readonly property real shadowMargin: 12
    readonly property list<var> model: [
        { icon: "desktop", text: Translation.tr("Display settings"), action: () => root.openSettings("display") },
        { icon: "paint-brush", text: Translation.tr("Personalize"), action: () => root.openSettings("personalization") },
        null,
        { icon: "open", text: Translation.tr("Open in Terminal"), action: () => Quickshell.execDetached(["bash", "-c", 'cd "$(xdg-user-dir DESKTOP)" 2>/dev/null || cd; exec kitty']) },
    ]

    function openSettings(page) {
        Quickshell.execDetached(["env", `WINSET_PAGE=${page}`, "qs", "-p", Quickshell.shellPath("winsettings.qml")]);
    }
    visible: true
    Component.onCompleted: openAnim.start()
    color: "transparent"
    implicitWidth: pane.implicitWidth + shadowMargin * 2
    implicitHeight: pane.implicitHeight + shadowMargin * 2
    anchor {
        rect.x: root.at.x - root.shadowMargin
        rect.y: root.at.y - root.shadowMargin
        gravity: Edges.Bottom | Edges.Right
        edges: Edges.Top | Edges.Left
        adjustment: PopupAdjustment.Flip | PopupAdjustment.Slide
    }

    HyprlandFocusGrab {
        active: true
        windows: [root]
        onCleared: root.done()
    }

    WAmbientShadow { target: pane }
    Rectangle {
        id: pane
        x: root.shadowMargin
        y: root.shadowMargin
        implicitWidth: Math.max(240, column.implicitWidth + 8)
        implicitHeight: column.implicitHeight + 8
        color: Looks.colors.bg1Base
        radius: Looks.radius.large
        clip: true

        ColumnLayout {
            id: column
            property real slide: 0
            x: 4
            y: 4 + slide
            width: parent.width - 8
            spacing: 0
            Repeater {
                model: root.model
                delegate: Loader {
                    id: entry
                    required property var modelData
                    Layout.fillWidth: true
                    sourceComponent: modelData ? itemComp : lineComp
                    Component {
                        id: lineComp
                        Item {
                            implicitHeight: 5
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: Looks.colors.bg0Border }
                        }
                    }
                    Component {
                        id: itemComp
                        WButton {
                            inset: 2
                            forceShowIcon: true
                            monochromeIcon: true
                            icon.name: entry.modelData.icon
                            text: entry.modelData.text
                            onClicked: {
                                entry.modelData.action();
                                root.done();
                            }
                        }
                    }
                }
            }
        }
        ParallelAnimation {
            id: openAnim
            NumberAnimation { target: column; property: "slide"; from: -24; to: 0; duration: 167; easing.type: Easing.BezierSpline; easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn }
            NumberAnimation { target: pane; property: "opacity"; from: 0; to: 1; duration: 83 }
        }
    }
}
