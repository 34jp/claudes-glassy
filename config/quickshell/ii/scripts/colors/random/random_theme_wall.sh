#!/usr/bin/env bash
# ==================================================================
#  claudes-glassy: Wallpaper zum Theme Lilith, Femme Soule oder Mita
#  Verwendet wird die gemeinsame Liste (wall_lists/) plus was du selbst
#  annimmst. Abgelehnte Bilder bleiben weg.
#
#    random_theme_wall.sh               ein anderes angenommenes Bild setzen
#    random_theme_wall.sh --review      lokale Seite zum Annehmen/Ablehnen
#                                       (wall_review.py)
#    random_theme_wall.sh --startup     beim Hyprland-Start: Liste abgleichen, wechseln
#                                       nur wenn eingeschaltet
#    random_theme_wall.sh --export      eigene Bilder zeigen, die noch nicht in
#                                       wall_lists/ stehen
#
#  Angenommene Bilder: <Bilder>/Wallpapers/<theme>/ok/  (eigene Dateien
#  kannst du einfach dazulegen).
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
    command -v notify-send >/dev/null 2>&1 && notify-send -a "Theme-Wallpaper" -i preferences-desktop-wallpaper "Theme-Wallpaper" "$*" >/dev/null 2>&1 9>&- &
}

startup=0
review=0
start=""
while [ $# -gt 0 ]; do
    case "$1" in
        --startup) startup=1 ;;
        --review)  review=1 ;;
        --export)  exec python3 "$SCRIPT_DIR/wall_review.py" --export ;;
        lilith|femme|mita) start="$1" ;;
    esac
    shift
done

theme="$(setting theme tokyo)"
if [ "$review" = 1 ]; then
    exec python3 "$SCRIPT_DIR/wall_review.py" "${start:-$theme}" 9>&-   # Sperre nicht mitnehmen
fi
case "$theme" in
    lilith|femme|mita) ;;
    *) [ "$startup" = 1 ] || say "Nur fuer die Themes Lilith, Femme Soule und Mita."; exit 0 ;;
esac

pictures="$HOME/Pictures"
command -v xdg-user-dir >/dev/null 2>&1 && pictures="$(xdg-user-dir PICTURES)"
WALL_DIR="$pictures/Wallpapers/$theme/ok"
mkdir -p "$STATE_DIR" "$WALL_DIR"
exec 9>"$STATE_DIR/theme-wall.lock"
flock -n 9 || exit 0   # laeuft schon

# gemeinsame Liste aus dem Repo: ohne Bild erst eins holen, den Rest im Hintergrund
sync_list() { python3 "$SCRIPT_DIR/wall_review.py" --sync "$theme" "$@" 9>&-; }
[ -n "$(find "$WALL_DIR" -maxdepth 1 -type f ! -name '*.part' -print -quit)" ] || sync_list 1
( sync_list </dev/null >/dev/null 2>&1 & )

# beim Start nur wechseln, wenn eingeschaltet
if [ "$startup" = 1 ] && [ "$(setting themeWallOnStart false)" != true ]; then exit 0; fi

current="$(jq -r '.background.wallpaperPath // empty' "$SHELL_CONFIG" 2>/dev/null)"
apply_wall() { bash "$SCRIPT_DIR/../switchwall.sh" --image "$1" >/dev/null 2>&1; }

pick="$(find "$WALL_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) 2>/dev/null \
    | grep -vxF -- "$current" | shuf -n 1)"
if [ -z "$pick" ]; then
    case "$current" in "$WALL_DIR"/*) exit 0 ;; esac   # das einzige angenommene ist schon aktiv
    [ "$startup" = 1 ] || say "Noch kein Bild angenommen: glassy --theme-wall --review (oder Bilder nach $WALL_DIR legen)"
    exit 0
fi
exec 9>&-   # Sperre vorher freigeben: switchwall.sh kann an einer Benachrichtigung haengen
apply_wall "$pick"
echo "Wallpaper gesetzt: $pick"
exit 0
