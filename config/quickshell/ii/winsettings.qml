//@ pragma UseQApplication
//@ pragma AppId glassy-settings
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
        { id: "update", name: "Windows Update", icon: "arrow-sync" },
        { id: "taskbar", name: "Taskbar", icon: "desktop", parentPage: "personalization" },
        { id: "display", name: "Display", icon: "desktop", parentPage: "system" }
    ]
    property string page: Quickshell.env("WINSET_PAGE") || "system"
    readonly property var current: pages.find(p => p.id === page) ?? pages[0]
    property string avatarFile: Quickshell.env("HOME") + "/.face"
    property int avatarStamp: 0
    property string host: ""
    property string kernel: ""
    property string updates: ""

    function run(cmd) { Quickshell.execDetached(["bash", "-c", cmd]); }
    property string disk: ""
    property var monitors: []
    property string ram: ""
    property string ipInfo: ""
    property bool pwOpen: false
    property string pwMessage: ""
    property bool installing: false
    property string updateLog: ""
    property var defaults: ({})
    readonly property string logFile: Quickshell.env("XDG_RUNTIME_DIR") + "/glassy-update.log"
    readonly property var defaultKinds: [
        { name: "Web browser", icon: "globe-shield", category: "WebBrowser", mime: "x-scheme-handler/https", mimes: "x-scheme-handler/https x-scheme-handler/http text/html" },
        { name: "File manager", icon: "folder", category: "FileManager", mime: "inode/directory", mimes: "inode/directory" },
        { name: "Text editor", icon: "scan-text", category: "TextEditor", mime: "text/plain", mimes: "text/plain" },
        { name: "Photos", icon: "image", category: "Viewer", mime: "image/png", mimes: "image/png image/jpeg image/webp image/gif" },
        { name: "Video player", icon: "play", category: "Video", mime: "video/mp4", mimes: "video/mp4 video/x-matroska video/webm" }
    ]

    function setDefault(mimes, id) {
        setMime.command = ["bash", "-c", 'id="$1"; shift; xdg-mime default "$id" "$@"', "_", id.endsWith(".desktop") ? id : id + ".desktop", ...mimes.split(" ")];
        setMime.running = true;
    }
    function changePassword() {
        if (passwd.running) return;
        if (!pwNew.text || pwNew.text !== pwAgain.text) { root.pwMessage = Translation.tr("Passwords don't match"); return; }
        root.pwMessage = "";
        passwd.running = true;
    }
    function installUpdates() {
        root.installing = true;
        root.updateLog = "";
        // laeuft weiter, auch wenn das Fenster geschlossen wird
        Quickshell.execDetached(["setsid", "-f", "bash", "-c", 'pkexec pacman -Syu --noconfirm --noprogressbar > "$1" 2>&1; echo "glassy-exit $?" >> "$1"', "_", root.logFile]);
    }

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
        running: true
        command: ["bash", "-c", "df -h --output=used,size / | tail -1 | awk '{print $1\" / \"$2}'; free -h | awk 'NR==2{print $2}'; nmcli -t -f IP4.ADDRESS,IP4.GATEWAY,IP4.DNS device show $(nmcli -t -f DEVICE,STATE device | awk -F: '$2==\"connected\"{print $1; exit}') 2>/dev/null | cut -d: -f2 | paste -sd' '"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                root.disk = l[0] ?? ""; root.ram = l[1] ?? ""; root.ipInfo = l[2] ?? "";
            }
        }
    }
    Process {
        id: readMime
        running: true
        command: ["bash", "-c", 'for m in "$@"; do echo "$m $(xdg-mime query default "$m")"; done', "_", ...root.defaultKinds.map(k => k.mime)]
        stdout: StdioCollector {
            onStreamFinished: {
                const d = {};
                for (const l of text.trim().split("\n")) { const [m, id] = l.split(" "); d[m] = id ?? ""; }
                root.defaults = d;
            }
        }
    }
    Process { id: setMime; onExited: readMime.running = true }
    Process {
        id: passwd
        // setsid: ohne Terminal liest passwd von stdin, das Passwort steht nie in einer Befehlszeile
        command: ["setsid", "-w", "env", "LC_ALL=C", "passwd"]
        stdinEnabled: true
        onStarted: {
            write(pwOld.text + "\n" + pwNew.text + "\n" + pwAgain.text + "\n");
            stdinEnabled = false;
        }
        onExited: code => {
            stdinEnabled = true;
            root.pwMessage = code === 0 ? Translation.tr("Password changed") : Translation.tr("Password was not changed");
            if (code === 0) { pwOld.text = ""; pwNew.text = ""; pwAgain.text = ""; root.pwOpen = false; }
        }
    }
    Timer {
        running: root.installing
        interval: 1000; repeat: true
        onTriggered: if (!readLog.running) readLog.running = true
    }
    Process {
        id: readLog
        command: ["tail", "-n", "14", root.logFile]
        stdout: StdioCollector {
            onStreamFinished: {
                root.updateLog = text.trim();
                if (/glassy-exit \d+$/.test(root.updateLog)) { root.installing = false; updateCheck.running = true; }
            }
        }
    }
    Process {
        running: root.page === "display"
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.monitors = JSON.parse(text); } catch (e) { root.monitors = []; } }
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
                model: root.pages.filter(p => !p.parentPage)
                delegate: WButton {
                    id: nav
                    required property var modelData
                    readonly property bool active: root.page === modelData.id || root.current.parentPage === modelData.id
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
                id: pageColumn
                // Seitenwechsel wie in Windows: neue Seite gleitet von unten herein
                Connections { target: root; function onPageChanged() { scroll.contentItem.contentY = 0; pageIn.restart(); } }
                ParallelAnimation {
                    id: pageIn
                    NumberAnimation { target: pageColumn; property: "y"; from: 60; to: 0; duration: 333; easing.type: Easing.BezierSpline; easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn }
                    NumberAnimation { target: pageColumn; property: "opacity"; from: 0; to: 1; duration: 83 }
                }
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
                    icon: "apps"; title: Translation.tr("Storage")
                    subtitle: root.disk
                }
                Card {
                    visible: root.page === "system"
                    icon: "desktop"; title: Translation.tr("Installed RAM")
                    subtitle: root.ram
                }

                Card {
                    visible: root.page === "system"
                    icon: "desktop"; title: Translation.tr("Display")
                    subtitle: Translation.tr("Resolution, refresh rate, scale")
                    Btn { text: Translation.tr("Open"); onClicked: root.page = "display" }
                }

                // ----- Anzeige
                Repeater {
                    model: root.page === "display" ? root.monitors : []
                    delegate: Card {
                        required property var modelData
                        icon: "desktop"
                        title: `${modelData.name}  ${modelData.make ?? ""} ${modelData.model ?? ""}`.trim()
                        subtitle: `${modelData.width} x ${modelData.height}  |  ${Math.round(modelData.refreshRate)} Hz  |  ${Math.round(modelData.scale * 100)} %`
                    }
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
                    icon: "globe-shield"; title: Translation.tr("IP settings")
                    subtitle: root.ipInfo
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
                    icon: "desktop"; title: Translation.tr("Look")
                    subtitle: "Linux, Windows, Mac"
                    Btn { text: "Linux"; onClicked: root.run("glassy --platform linux && glassy --reload") }
                    Btn { text: "Mac"; onClicked: root.run("glassy --platform mac && glassy --reload") }
                }

                Card {
                    visible: root.page === "personalization"
                    icon: "desktop"; title: Translation.tr("Taskbar")
                    subtitle: Translation.tr("Taskbar alignment and position")
                    Btn { text: Translation.tr("Open"); onClicked: root.page = "taskbar" }
                }

                // ----- Taskleiste
                Card {
                    visible: root.page === "taskbar"
                    icon: "apps"; title: Translation.tr("Taskbar alignment")
                    ChoiceBtn { text: Translation.tr("Left"); active: Config.options.waffles.bar.leftAlignApps; onClicked: Config.options.waffles.bar.leftAlignApps = true }
                    ChoiceBtn { text: Translation.tr("Center"); active: !Config.options.waffles.bar.leftAlignApps; onClicked: Config.options.waffles.bar.leftAlignApps = false }
                }
                Card {
                    visible: root.page === "taskbar"
                    icon: "desktop"; title: Translation.tr("Taskbar position")
                    ChoiceBtn { text: Translation.tr("Bottom"); active: Config.options.waffles.bar.bottom; onClicked: Config.options.waffles.bar.bottom = true }
                    ChoiceBtn { text: Translation.tr("Top"); active: !Config.options.waffles.bar.bottom; onClicked: Config.options.waffles.bar.bottom = false }
                }

                // ----- Apps
                WText { visible: root.page === "apps"; text: Translation.tr("Default apps"); font.weight: Looks.font.weight.strong }
                Repeater {
                    model: root.page === "apps" ? root.defaultKinds : []
                    delegate: Card {
                        id: kind
                        required property var modelData
                        icon: modelData.icon; title: Translation.tr(modelData.name)
                        Btn {
                            id: pickBtn
                            readonly property var entry: DesktopEntries.applications.values.find(e => e.id + ".desktop" === root.defaults[kind.modelData.mime] || e.id === root.defaults[kind.modelData.mime])
                            text: entry?.name ?? Translation.tr("Choose")
                            onClicked: menu.popup(pickBtn, 0, pickBtn.height)
                            WMenu {
                                id: menu
                                Repeater {
                                    model: DesktopEntries.applications.values.filter(e => e.categories.includes(kind.modelData.category))
                                    delegate: WMenuItem {
                                        required property var modelData
                                        text: modelData.name
                                        onTriggered: root.setDefault(kind.modelData.mimes, modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
                WText { visible: root.page === "apps"; Layout.topMargin: 16; text: Translation.tr("Installed apps"); font.weight: Looks.font.weight.strong }
                Repeater {
                    model: root.page === "apps" ? [...DesktopEntries.applications.values].sort((a, b) => a.name.localeCompare(b.name)) : []
                    delegate: Card {
                        required property var modelData
                        appIcon: modelData.icon
                        title: modelData.name
                        subtitle: modelData.genericName ?? ""
                        Btn { text: Translation.tr("Open"); onClicked: modelData.execute() }
                    }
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
                    subtitle: root.pwMessage
                    Btn { text: Translation.tr("Change"); onClicked: { root.pwOpen = !root.pwOpen; root.pwMessage = ""; } }
                }
                ColumnLayout {
                    visible: root.page === "accounts" && root.pwOpen
                    Layout.leftMargin: 54
                    spacing: 6
                    PwField { id: pwOld; placeholderText: Translation.tr("Current password") }
                    PwField { id: pwNew; placeholderText: Translation.tr("New password") }
                    PwField { id: pwAgain; placeholderText: Translation.tr("Confirm password"); onAccepted: root.changePassword() }
                    Btn { text: Translation.tr("Save"); enabled: !passwd.running; onClicked: root.changePassword() }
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
                    Btn { text: Translation.tr("Install"); enabled: !root.installing; onClicked: root.installUpdates() }
                }
                WText {
                    visible: root.page === "update" && root.updateLog.length > 0
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    wrapMode: Text.WrapAnywhere
                    color: Looks.colors.fg1
                    text: root.updateLog
                }
                Item { implicitHeight: 20 }
            }
        }
    }

    }

    component ChoiceBtn: Btn {
        id: choice
        property bool active: false
        Rectangle {
            visible: choice.active
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 2 }
            width: 16; height: 3; radius: 2
            color: Looks.colors.accent
        }
    }

    component PwField: WTextField { implicitWidth: 280; echoMode: TextInput.Password }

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
        property string appIcon: ""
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
            FluentIcon { visible: card.appIcon.length === 0; icon: card.icon; implicitSize: 20 }
            WAppIcon { visible: card.appIcon.length > 0; iconName: card.appIcon; implicitSize: 28; tryCustomIcon: false }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; text: card.title }
                WText { Layout.fillWidth: true; horizontalAlignment: Text.AlignLeft; visible: card.subtitle.length > 0; text: card.subtitle; color: Looks.colors.fg1; font.pixelSize: Looks.font.pixelSize.normal }
            }
            RowLayout { id: slot; spacing: 8 }
        }
    }
}
