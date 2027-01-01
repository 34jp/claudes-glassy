pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import Quickshell

/**
 * - Eases fuzzy searching for applications by name
 * - Guesses icon name for window class name
 */
Singleton {
    id: root
    property bool sloppySearch: Config.options?.search.sloppy ?? false
    property real scoreThreshold: 0.2
    property var substitutions: ({
        "code-url-handler": "visual-studio-code",
        "Code": "visual-studio-code",
        "gnome-tweaks": "org.gnome.tweaks",
        "pavucontrol-qt": "pavucontrol",
        "wps": "wps-office2019-kprometheus",
        "wpsoffice": "wps-office2019-kprometheus",
        "footclient": "foot",
        "glassy-settings": "preferences-system",
    })
    property var regexSubstitutions: [
        {
            "regex": /^steam_app_(\d+)$/,
            "replace": "steam_icon_$1"
        },
        {
            "regex": /Minecraft.*/,
            "replace": "minecraft"
        },
        {
            "regex": /.*polkit.*/,
            "replace": "system-lock-screen"
        },
        {
            "regex": /gcr.prompter/,
            "replace": "system-lock-screen"
        }
    ]

    // claudes-glassy: Im Windows-Look heissen bekannte Programme wie ihr Windows-Gegenstueck (nur die Anzeige)
    readonly property bool windowsLook: Config.options?.glassy?.platform === "windows"
    readonly property var windowsNames: ({
        "org.kde.dolphin": "File Explorer", "org.gnome.nautilus": "File Explorer", "thunar": "File Explorer", "nemo": "File Explorer",
        "kitty": "Terminal", "foot": "Terminal", "org.kde.konsole": "Terminal", "alacritty": "Terminal",
        "org.kde.ark": "7-Zip", "org.kde.spectacle": "Snipping Tool", "org.kde.plasma-systemmonitor": "Task Manager",
        "org.kde.kate": "Notepad", "org.kde.kwrite": "Notepad", "org.xfce.mousepad": "Notepad", "mousepad": "Notepad",
        "org.kde.kcalc": "Calculator", "org.gnome.calculator": "Calculator", "systemsettings": "Control Panel"
    })
    function windowsName(id) {
        if (!root.windowsLook || !id) return "";
        const name = root.windowsNames[String(id).replace(/\.desktop$/, "").toLowerCase()];
        return name ? Translation.tr(name) : "";
    }
    function displayName(entry) {
        return entry ? (root.windowsName(entry.id) || entry.name) : "";
    }
    // Programme starten. Spectacle braucht KDE Plasma und zeigt unter Hyprland nur eine Fehlermeldung,
    // darum oeffnet sein Symbol das eingebaute Screenshot-Tool (kurz warten, bis das Menue zu ist).
    function isSnip(entry) { return String(entry?.id ?? "").replace(/\.desktop$/, "") === "org.kde.spectacle"; }
    function launch(entry) {
        if (!entry) return;
        if (root.isSnip(entry))
            Quickshell.execDetached(["bash", "-c", "sleep 0.4; hyprctl dispatch 'hl.dsp.global(\"quickshell:regionScreenshot\")'"]);
        else
            entry.execute();
    }
    function actions(entry) { return entry && !root.isSnip(entry) ? [...entry.actions] : []; }

    // Fenstertitel "Ordner - Dolphin" -> "Ordner - File Explorer"
    function displayTitle(appId, title) {
        const name = root.windowsName(appId);
        const text = String(title ?? "");
        if (!name) return text;
        const own = [DesktopEntries.byId(appId)?.name, String(appId).split(".").pop()].filter(Boolean).map(n => n.toLowerCase());
        if (own.includes(text.trim().toLowerCase())) return name;
        const m = text.match(/^(.*) [\u2014\u2013-] ([^\u2014\u2013-]+)$/);
        return m && own.includes(m[2].trim().toLowerCase()) ? `${m[1]} - ${name}` : text;
    }

    // Deduped list to fix double icons
    readonly property list<DesktopEntry> list: Array.from(DesktopEntries.applications.values)
        .filter((app, index, self) => 
            index === self.findIndex((t) => (
                t.id === app.id
            ))
    )
    
    readonly property var preppedNames: list.map(a => ({
        name: Fuzzy.prepare(`${a.name} ${root.windowsName(a.id)} `),   // beide Namen finden
        entry: a
    }))

    readonly property var preppedIcons: list.map(a => ({
        name: Fuzzy.prepare(`${a.icon} `),
        entry: a
    }))

    // Passt die Suche auf einen Windows-Namen, steht dieses Programm oben ("explorer" -> File Explorer)
    function matchesWindowsName(entry, search) {
        const q = search.trim().toLowerCase();
        return q.length >= 3 && root.windowsName(entry?.id).toLowerCase().split(/\s+/).concat(root.windowsName(entry?.id).toLowerCase()).some(w => w.startsWith(q));
    }
    function fuzzyQuery(search: string): var {
        const found = root.rawQuery(search);
        if (!root.windowsLook) return found;
        return [...found.filter(e => root.matchesWindowsName(e, search)), ...found.filter(e => !root.matchesWindowsName(e, search))];
    }

    function rawQuery(search: string): var { // Idk why list<DesktopEntry> doesn't work
        if (root.sloppySearch) {
            const results = list.map(obj => ({
                entry: obj,
                score: Math.max(Levendist.computeScore(obj.name.toLowerCase(), search.toLowerCase()),
                    Levendist.computeScore(root.windowsName(obj.id).toLowerCase(), search.toLowerCase()))
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, preppedNames, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function iconExists(iconName) {
        if (!iconName || iconName.length == 0) return false;
        return (Quickshell.iconPath(iconName, true).length > 0) 
            && !iconName.includes("image-missing");
    }

    function getReverseDomainNameAppName(str) {
        return str.split('.').slice(-1)[0]
    }

    function getKebabNormalizedAppName(str) {
        return str.toLowerCase().replace(/\s+/g, "-");
    }

    function getUndescoreToKebabAppName(str) {
        return str.toLowerCase().replace(/_/g, "-");
    }

    function guessIcon(str) {
        if (!str || str.length == 0) return "image-missing";

        // Quickshell's desktop entry lookup
        const entry = DesktopEntries.byId(str);
        if (entry) return entry.icon;

        // Normal substitutions
        if (substitutions[str]) return substitutions[str];
        if (substitutions[str.toLowerCase()]) return substitutions[str.toLowerCase()];

        // Regex substitutions
        for (let i = 0; i < regexSubstitutions.length; i++) {
            const substitution = regexSubstitutions[i];
            const replacedName = str.replace(
                substitution.regex,
                substitution.replace,
            );
            if (replacedName != str) return replacedName;
        }

        // Icon exists -> return as is
        if (iconExists(str)) return str;


        // Simple guesses
        const lowercased = str.toLowerCase();
        if (iconExists(lowercased)) return lowercased;

        const reverseDomainNameAppName = getReverseDomainNameAppName(str);
        if (iconExists(reverseDomainNameAppName)) return reverseDomainNameAppName;

        const lowercasedDomainNameAppName = reverseDomainNameAppName.toLowerCase();
        if (iconExists(lowercasedDomainNameAppName)) return lowercasedDomainNameAppName;

        const kebabNormalizedGuess = getKebabNormalizedAppName(str);
        if (iconExists(kebabNormalizedGuess)) return kebabNormalizedGuess;

        const undescoreToKebabGuess = getUndescoreToKebabAppName(str);
        if (iconExists(undescoreToKebabGuess)) return undescoreToKebabGuess;

        // Search in desktop entries
        const iconSearchResults = Fuzzy.go(str, preppedIcons, {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
        if (iconSearchResults.length > 0) {
            const guess = iconSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }

        const nameSearchResults = root.fuzzyQuery(str);
        if (nameSearchResults.length > 0) {
            const guess = nameSearchResults[0].icon
            if (iconExists(guess)) return guess;
        }

        // Quickshell's desktop entry lookup
        const heuristicEntry = DesktopEntries.heuristicLookup(str);
        if (heuristicEntry) return heuristicEntry.icon;

        // Give up
        return "application-x-executable";
    }
}
