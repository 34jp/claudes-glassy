#!/usr/bin/env bash
# ==================================================================
#  claudes-glassy: Wallpaper zum Theme Lilith, Femme Soule oder Mita
#  Es wird NUR verwendet, was du selbst angenommen hast.
#
#    random_theme_wall.sh               ein anderes angenommenes Bild setzen
#    random_theme_wall.sh --review      Vorschlaege von wallhaven.cc ansehen und
#                                       einzeln annehmen oder ablehnen (im Terminal)
#    random_theme_wall.sh --startup     beim Hyprland-Start (nur wenn eingeschaltet)
#    random_theme_wall.sh --res 2560x1440   Aufloesung fuer --review
#
#  Angenommene Bilder: <Bilder>/Wallpapers/<theme>/ok/  (eigene Dateien
#  kannst du einfach dazulegen). wallhaven hat fuer Lilith nichts, dort
#  geht nur der eigene Ordner.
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
review=0
res=""
while [ $# -gt 0 ]; do
    case "$1" in
        --startup) startup=1 ;;
        --review)  review=1 ;;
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
WALL_DIR="$pictures/Wallpapers/$theme/ok"
mkdir -p "$STATE_DIR" "$WALL_DIR"
exec 9>"$STATE_DIR/theme-wall.lock"
flock -n 9 || exit 0   # laeuft schon

current="$(jq -r '.background.wallpaperPath // empty' "$SHELL_CONFIG" 2>/dev/null)"
apply_wall() { bash "$SCRIPT_DIR/../switchwall.sh" --image "$1" >/dev/null 2>&1; }

if [ "$review" = 0 ]; then
    pick="$(find "$WALL_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) 2>/dev/null \
        | grep -vxF -- "$current" | shuf -n 1)"
    if [ -z "$pick" ]; then
        case "$current" in "$WALL_DIR"/*) exit 0 ;; esac   # das einzige angenommene ist schon aktiv
        [ "$startup" = 1 ] || say "Noch kein Bild angenommen: glassy --theme-wall --review (oder Bilder nach $WALL_DIR legen)"
        exit 0
    fi
    apply_wall "$pick"
    echo "Wallpaper gesetzt: $pick"
    exit 0
fi

# ---------------------------------------------------------------- --review
if [ -z "$query" ]; then
    echo "Fuer Lilith gibt es auf wallhaven.cc nichts. Lege eigene Bilder nach $WALL_DIR"
    exit 0
fi
if ! [[ "$res" =~ ^[0-9]+x[0-9]+$ ]]; then res="$(detect_res)"; fi
[[ "$res" =~ ^[0-9]+x[0-9]+$ ]] || res="1920x1080"

wallhaven() {   # $@ = zusaetzliche Filter, Ausgabe "id url"
    local args=() a
    for a in "$@"; do args+=(--data-urlencode "$a"); done
    curl -s -f -m 20 -A claudes-glassy -G "https://wallhaven.cc/api/v1/search" \
        --data-urlencode "q=$query" --data-urlencode "categories=111" \
        --data-urlencode "purity=100" "${args[@]}" \
        | jq -r '.data[] | "\(.id) \(.path)"' 2>/dev/null
}

# erst exakt deine Aufloesung, danach groessere Querformate
list="$( { wallhaven "resolutions=$res"; wallhaven "atleast=$res" "ratios=landscape"; } | awk '!seen[$1]++' )"
[ -n "$list" ] || { say "Keine Vorschlaege gefunden oder wallhaven.cc nicht erreichbar."; exit 1; }

rejected="$STATE_DIR/wall-rejected-$theme"
touch "$rejected"
tmp="$(mktemp -d)"
keep_wall="$current"
trap 'apply_wall "$keep_wall"; rm -rf "$tmp"' EXIT
trap 'exit 130' INT TERM

echo "Jedes Bild wird kurz als Wallpaper gezeigt. j = annehmen, n = ablehnen, q = fertig"
while read -r id url <&3; do
    grep -qxF -- "$id" "$rejected" && continue
    ext="${url##*.}"
    [ -e "$WALL_DIR/$theme-$id.$ext" ] && continue
    img="$tmp/$theme-$id.$ext"
    curl -s -f -m 60 -A claudes-glassy "$url" -o "$img" || continue
    apply_wall "$img"
    answer=""
    while [[ ! "$answer" =~ ^[jynq]$ ]]; do
        read -r -p "https://wallhaven.cc/w/$id  [j/n/q] " answer || answer=q
    done
    case "$answer" in
        j|y) cp "$img" "$WALL_DIR/" && keep_wall="$WALL_DIR/$theme-$id.$ext" ;;
        n)   echo "$id" >> "$rejected" ;;
        q)   break ;;
    esac
done 3<<< "$list"
echo "Fertig. Angenommen liegen in $WALL_DIR"
exit 0
