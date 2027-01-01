#!/usr/bin/env bash
# ==================================================================
#  claudes-glassy: zufaelliges Wallpaper zum Theme Lilith, Femme Soule oder Mita
#
#    random_theme_wall.sh               jetzt ein neues zum aktiven Theme holen
#    random_theme_wall.sh --startup     beim Hyprland-Start (nur wenn eingeschaltet)
#    random_theme_wall.sh --res 2560x1440   Aufloesung erzwingen
#
#  Mita, Femme Soule: wallhaven.cc (nur SFW). Erst exakt deine Aufloesung,
#  sonst ein groesseres Querformat-Bild (wird nur verkleinert).
#  Lilith: wallhaven hat keine Bilder, darum die Screenshots der Steam-Seite
#  (1920x1080, auf groesseren Bildschirmen also hochskaliert).
#  Die Bilder werden nur auf deinen PC geladen, nicht mit dem Repo verteilt.
#
#  ~/.config/illogical-impulse/config.json -> .glassy:
#    themeWallOnStart  true/false
#    themeWallKeep     wie viele alte Bilder je Theme behalten (Standard 15)
# ==================================================================
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/claudes-glassy"

setting() {   # $1 = Schluessel unter .glassy, $2 = Standardwert
    local v
    v="$(jq -r --arg k "$1" '.glassy[$k] // empty' "$SHELL_CONFIG" 2>/dev/null)"
    [ -n "$v" ] && echo "$v" || echo "$2"
}

say() {
    echo "$*"
    command -v notify-send >/dev/null 2>&1 && notify-send -a "Theme-Wallpaper" -i preferences-desktop-wallpaper "Theme-Wallpaper" "$*" >/dev/null 2>&1 &
}

detect_res() {
    hyprctl monitors -j 2>/dev/null | jq -r '
        map(if (.transform % 2) == 1 then {w: .height, h: .width} else {w: .width, h: .height} end)
        | max_by(.w * .h) | "\(.w)x\(.h)"' 2>/dev/null
}

startup=0
res=""
while [ $# -gt 0 ]; do
    case "$1" in
        --startup) startup=1 ;;
        --res)     res="${2:-}"; shift ;;
    esac
    shift
done

if [ "$startup" = 1 ]; then
    [ "$(setting themeWallOnStart false)" = true ] || exit 0
fi

theme="$(setting theme tokyo)"
case "$theme" in
    mita)   query="miside" ;;
    femme)  query="drunken goddess" ;;
    lilith) query="" ;;
    *) [ "$startup" = 1 ] || say "Nur fuer die Themes Lilith, Femme Soule und Mita."; exit 0 ;;
esac

pictures="$HOME/Pictures"
command -v xdg-user-dir >/dev/null 2>&1 && pictures="$(xdg-user-dir PICTURES)"
WALL_DIR="$pictures/Wallpapers/$theme"
mkdir -p "$STATE_DIR" "$WALL_DIR"
exec 9>"$STATE_DIR/theme-wall.lock"
flock -n 9 || exit 0   # laeuft schon

if ! [[ "$res" =~ ^[0-9]+x[0-9]+$ ]]; then
    for _ in $(seq 1 20); do
        res="$(detect_res)"
        [[ "$res" =~ ^[0-9]+x[0-9]+$ ]] && break
        sleep 0.5
    done
fi
[[ "$res" =~ ^[0-9]+x[0-9]+$ ]] || res="1920x1080"

if [ "$startup" = 1 ]; then   # auf Netz warten (max. ~60 s)
    for _ in $(seq 1 30); do
        curl -s -m 3 -o /dev/null "https://wallhaven.cc" && break
        sleep 2
    done
fi

# Liste "id url" der passenden Bilder
wallhaven() {   # $@ = zusaetzliche Filter
    local args=() a
    for a in "$@"; do args+=(--data-urlencode "$a"); done
    curl -s -f -m 20 -A claudes-glassy -G "https://wallhaven.cc/api/v1/search" \
        --data-urlencode "q=$query" --data-urlencode "categories=111" \
        --data-urlencode "purity=100" --data-urlencode "sorting=random" "${args[@]}" \
        | jq -r '.data[] | "\(.id) \(.path)"' 2>/dev/null
}

if [ "$theme" = lilith ]; then
    list="$(curl -s -f -m 20 -A claudes-glassy "https://store.steampowered.com/api/appdetails?appids=2873080" \
        | jq -r '."2873080".data.screenshots[] | "\(.id) \(.path_full)"' 2>/dev/null)"
else
    list="$(wallhaven "resolutions=$res")"
    [ -n "$list" ] || list="$(wallhaven "atleast=$res" "ratios=landscape")"
fi
if [ -z "$list" ]; then
    say "Kein Bild gefunden oder Seite nicht erreichbar - Wallpaper bleibt wie es ist."
    exit 1
fi

current="$(jq -r '.background.wallpaperPath // empty' "$SHELL_CONFIG" 2>/dev/null)"
pick=""; url=""
while read -r id u; do
    case "$current" in *"$theme-$id."*) continue ;; esac
    pick="$id"; url="$u"; break
done < <(echo "$list" | shuf)
[ -n "$pick" ] || { say "Kein anderes Bild gefunden."; exit 1; }

ext="${url%%\?*}"; ext="${ext##*.}"
dest="$WALL_DIR/$theme-$pick.$ext"
if [ ! -s "$dest" ]; then
    curl -s -f -m 60 -A claudes-glassy "$url" -o "$dest.part" && mv "$dest.part" "$dest" || {
        rm -f "$dest.part"
        say "Download fehlgeschlagen - Wallpaper bleibt wie es ist."
        exit 1
    }
fi

bash "$SCRIPT_DIR/../switchwall.sh" --image "$dest" >/dev/null 2>&1
echo "Wallpaper gesetzt: $dest"

keep="$(setting themeWallKeep 15)"
[[ "$keep" =~ ^[0-9]+$ ]] || keep=15
ls -1t "$WALL_DIR/$theme-"* 2>/dev/null | tail -n +"$((keep + 1))" | while read -r f; do
    [ "$f" = "$dest" ] || rm -f "$f"
done
exit 0
