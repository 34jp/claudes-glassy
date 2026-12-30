//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic

// claudes-glassy (Windows-Look): Einstellungen im Stil von Windows 11
// Start: qs -p ~/.config/quickshell/ii/winsettings.qml   (Seite: WINSET_PAGE=accounts)
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.waffle.looks

ApplicationWindow {
    id: root
    visible: true
    title: Translation.tr("Settings")
    width: 1100; height: 760
    minimumWidth: 800; minimumHeight: 520
    color: Looks.colors.bgPanelFooterBase
    onClosing: Qt.quit()

    readonly property var pages: [
        { id: "system", name: "System", icon: "desktop" },
        { id: "bluetooth", name: "Bluetooth & devices", icon: "bluetooth" },
        { id: "network", name: "Network & internet", icon: "wifi-1" },
        { id: "personalization", name: "Personalization", icon: "paint-brush" },
        { id: "apps", name: "Apps", icon: "apps" },
        { id: "accounts", name: "Accounts", icon: "person" },
        { id: "time", name: "Time & language", icon: "clock" },
        { id: "update", name: "Windows Update", icon: "arrow-sync" }
    ]
    property string page: Quickshell.env("WINSET_PAGE") || "system"
    readonly property var current: pages.find(p => p.id === page) ?? pages[0]
    property string avatarFile: Quickshell.env("HOME") + "/.face"
    property int avatarStamp: 0
    property string host: ""
    property string kernel: ""
    property string updates: ""

    function run(cmd) { Quickshell.execDetached(["bash", "-c", cmd]); }
    function terminal(cmd) { Quickshell.execDetached(["kitty", "--hold", "bash", "-c", cmd]); }

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme();
        Config.readWriteDelay = 0;
    }

    Process {
        running: true
        command: ["bash", "-c", "cat /etc/hostname 2>/dev/null || uname -n; uname -r"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                root.host = l[0]; root.kernel = l[1] ?? "";
            }
        }
    }
    Process {
        id: avatarPick
        command: ["bash", "-c", 'f=$(kdialog --getopenfilename "$HOME" "image/png image/jpeg") || exit 1; cp "$f" "$HOME/.face" && busctl call org.freedesktop.Accounts /org/freedesktop/Accounts/User$(id -u) org.freedesktop.Accounts.User SetIconFile s "$HOME/.face"; true']
        onExited: { root.avatarStamp = -1; root.avatarStamp = 0; }
    }
    Process {
        id: updateCheck
        command: ["bash", "-c", "if command -v checkupdates >/dev/null; then checkupdates | wc -l; else pacman -Qu | wc -l; fi"]
        stdout: StdioCollector {
            onStreamFinished: root.updates = text.trim()
        }
    }

    Rectangle { id: shotRoot; anchors.fill: parent; color: Looks.colors.bgPanelFooterBase

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ---------------------------------------------------------- Seitenleiste
        ColumnLayout {
            Layout.preferredWidth: 300
            Layout.maximumWidth: 300
            Layout.fillHeight: true
            Layout.margins: 12
            spacing: 4
            WButton {
                Layout.fillWidth: true
                implicitHeight: 72
                color: hovered ? Looks.colors.bg2Hover : "transparent"
                onClicked: root.page = "accounts"
                contentItem: RowLayout {
                    spacing: 12
                    Avatar { size: 56 }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: SystemInfo.username; font.weight: Looks.font.weight.strong; font.pixelSize: Looks.font.pixelSize.larger }
                        WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: Translation.tr("Local account"); color: Looks.colors.fg1 }
                    }
                }
            }
            Repeater {
                model: root.pages
                delegate: WButton {
                    id: nav
                    required property var modelData
                    readonly property bool active: root.page === modelData.id
                    Layout.fillWidth: true
                    implicitHeight: 38
                    color: active || hovered ? Looks.colors.bg2Hover : "transparent"
                    onClicked: root.page = modelData.id
                    contentItem: RowLayout {
                        spacing: 14
                        Rectangle { implicitWidth: 3; implicitHeight: 16; radius: 2; color: nav.active ? Looks.colors.accent : "transparent" }
                        FluentIcon { icon: nav.modelData.icon; implicitSize: 18 }
                        WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: Translation.tr(nav.modelData.name) }
                    }
                }
            }
            Item { Layout.fillHeight: true }
        }

        // ---------------------------------------------------------- Inhalt
        ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ColumnLayout {
                x: 24
                width: scroll.availableWidth - 48
                spacing: 4
                WText {
                    Layout.topMargin: 20; Layout.bottomMargin: 16
                    text: Translation.tr(root.current.name)
                    font.pixelSize: 28; font.weight: Looks.font.weight.strong
                }

                // ----- System
                Card {
                    visible: root.page === "system"
                    icon: "desktop"; title: root.host
                    subtitle: SystemInfo.distroName + "  |  Kernel " + root.kernel
                }
                Card {
                    visible: root.page === "system"
                    icon: "speaker"; title: Translation.tr("Sound")
                    subtitle: Audio.sink ? Audio.friendlyDeviceName(Audio.sink) : ""
                    WSlider {
                        implicitWidth: 220
                        from: 0; to: 1
                        value: Audio.value
                        onMoved: if (Audio.sink?.audio) Audio.sink.audio.volume = value
                    }
                }
                Card {
                    visible: root.page === "system"
                    icon: "settings"; title: Translation.tr("Task Manager")
                    Btn { text: Translation.tr("Open"); onClicked: root.run(Config.options.apps.taskManager) }
                }

                // ----- Bluetooth
                Card {
                    visible: root.page === "bluetooth"
                    icon: "bluetooth"; title: "Bluetooth"
                    subtitle: BluetoothStatus.available ? "" : Translation.tr("No adapter found")
                    WSwitch {
                        enabled: BluetoothStatus.available
                        checked: BluetoothStatus.enabled
                        onClicked: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = checked
                    }
                }
                Repeater {
                    model: root.page === "bluetooth" ? BluetoothStatus.friendlyDeviceList : []
                    delegate: Card {
                        required property var modelData
                        icon: "bluetooth"; title: modelData.name
                        subtitle: modelData.connected ? Translation.tr("Connected") : (modelData.paired ? Translation.tr("Paired") : "")
                        Btn {
                            text: modelData.connected ? Translation.tr("Disconnect") : Translation.tr("Connect")
                            onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()
                        }
                    }
                }

                // ----- Netzwerk
                Card {
                    visible: root.page === "network"
                    icon: Network.ethernet ? "ethernet" : "wifi-1"
                    title: Network.ethernet ? "Ethernet" : (Network.networkName || Translation.tr("Not connected"))
                    subtitle: Network.ethernet ? Translation.tr("Connected") : Network.wifiStatus
                }
                Card {
                    visible: root.page === "network"
                    icon: "wifi-1"; title: "Wi-Fi"
                    WSwitch { checked: Network.wifiEnabled; onClicked: Network.enableWifi(checked) }
                }
                Card {
                    visible: root.page === "network"
                    icon: "globe-shield"; title: Translation.tr("Advanced network settings")
                    subtitle: "IP, DNS, VPN"
                    Btn { text: Translation.tr("Open"); onClicked: root.run("nm-connection-editor || kitty nmtui") }
                }

                // ----- Personalisierung
                Card {
                    visible: root.page === "personalization"
                    icon: "image"; title: Translation.tr("Background")
                    Btn { text: Translation.tr("Browse"); onClicked: Quickshell.execDetached([Directories.wallpaperSwitchScriptPath]) }
                }
                Card {
                    visible: root.page === "personalization"
                    icon: "dark-theme"; title: Translation.tr("Dark mode")
                    WSwitch {
                        checked: Looks.dark
                        onClicked: Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", checked ? "dark" : "light", "--noswitch"])
                    }
                }
                Card {
                    visible: root.page === "personalization"
                    icon: "settings-cog-multiple"; title: Translation.tr("Advanced glassy settings")
                    subtitle: Translation.tr("Theme, look, taskbar")
                    Btn { text: Translation.tr("Open"); onClicked: Quickshell.execDetached(["qs", "-p", Quickshell.shellPath("settings.qml")]) }
                }

                // ----- Apps
                Card {
                    visible: root.page === "apps"
                    icon: "apps"; title: Translation.tr("Default apps")
                    Btn { text: Translation.tr("Open"); onClicked: root.run("XDG_CURRENT_DESKTOP=KDE kcmshell6 kcm_componentchooser") }
                }
                Card {
                    visible: root.page === "apps"
                    icon: "store-microsoft"; title: Translation.tr("Installed apps")
                    subtitle: Translation.tr("List of installed packages")
                    Btn { text: Translation.tr("Show"); onClicked: root.terminal("pacman -Qe | less") }
                }

                // ----- Konten
                RowLayout {
                    visible: root.page === "accounts"
                    Layout.bottomMargin: 12
                    spacing: 16
                    Avatar { size: 96 }
                    ColumnLayout {
                        Layout.fillWidth: true
                        WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: SystemInfo.username; font.pixelSize: 20; font.weight: Looks.font.weight.strong }
                        WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: Translation.tr("Local account"); color: Looks.colors.fg1 }
                    }
                }
                Card {
                    visible: root.page === "accounts"
                    icon: "image-edit"; title: Translation.tr("Profile picture")
                    Btn { text: Translation.tr("Browse"); onClicked: avatarPick.running = true }
                }
                Card {
                    visible: root.page === "accounts"
                    icon: "lock-closed"; title: Translation.tr("Password")
                    subtitle: Translation.tr("Opens a terminal, you type it there")
                    Btn { text: Translation.tr("Change"); onClicked: root.terminal("passwd") }
                }
                Card {
                    visible: root.page === "accounts"
                    icon: "people"; title: Translation.tr("Sign out")
                    Btn { text: Translation.tr("Sign out"); onClicked: root.run("hyprctl dispatch 'hl.dsp.exit()'") }
                }

                // ----- Zeit
                Card {
                    visible: root.page === "time"
                    icon: "clock"; title: DateTime.time
                    subtitle: DateTime.longDate
                }

                // ----- Updates
                Card {
                    visible: root.page === "update"
                    icon: "arrow-sync"
                    title: updateCheck.running ? Translation.tr("Checking for updates...")
                        : (root.updates === "" ? Translation.tr("Updates") : (root.updates === "0" ? Translation.tr("You're up to date") : root.updates + " " + Translation.tr("updates available")))
                    Btn { text: Translation.tr("Check for updates"); onClicked: updateCheck.running = true }
                    Btn { text: Translation.tr("Install"); onClicked: root.terminal("sudo pacman -Syu") }
                }
                Item { implicitHeight: 20 }
            }
        }
    }

    }

    component Btn: WBorderedButton { implicitHeight: 32; horizontalPadding: 16 }

    component Avatar: Rectangle {
        id: av
        property int size: 48
        implicitWidth: size; implicitHeight: size; radius: size / 2
        color: Looks.colors.accent
        WText { anchors.centerIn: parent; visible: pic.status !== Image.Ready; text: SystemInfo.username.slice(0, 1).toUpperCase(); color: Looks.colors.accentFg; font.pixelSize: av.size / 2 }
        Image {
            id: pic
            anchors.fill: parent
            cache: false
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(av.size * 2, av.size * 2)
            source: root.avatarStamp >= 0 ? "file://" + root.avatarFile : ""
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle { width: av.size; height: av.size; radius: av.size / 2 }
            }
        }
    }

    component Card: Rectangle {
        id: card
        property string icon: ""
        property string title: ""
        property string subtitle: ""
        default property alias controls: slot.data
        Layout.fillWidth: true
        implicitHeight: 68
        radius: Looks.radius.large
        color: Looks.colors.bg1
        border.width: 1
        border.color: Looks.colors.bg2Border
        RowLayout {
            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
            spacing: 16
            FluentIcon { icon: card.icon; implicitSize: 20 }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: card.title }
                WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; visible: card.subtitle.length > 0; text: card.subtitle; color: Looks.colors.fg1; font.pixelSize: Looks.font.pixelSize.normal }
            }
            RowLayout { id: slot; spacing: 8 }
        }
    }

    // Nur zum Testen ohne sichtbares Fenster: WINSET_SHOT=/ordner
    Timer {
        property int i: 0
        running: !!Quickshell.env("WINSET_SHOT")
        interval: 1500; repeat: true
        onTriggered: {
            const list = ["system", "accounts", "network"];
            const name = list[i];
            console.log("shot", name, root.contentItem.width, root.contentItem.height);
            const ok = shotRoot.grabToImage(r => {
                r.saveToFile(Quickshell.env("WINSET_SHOT") + "/" + name + ".png");
                i++;
                if (i >= list.length) Qt.quit(); else root.page = list[i];
            });
            console.log("grab", ok);
        }
    }
}
