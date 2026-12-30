#!/usr/bin/env bash
# claudes-glassy: Windows-11-Icons fest einbauen (https://github.com/yeyushengfan258/Win11-icon-theme, GPL-3.0)
set -euo pipefail
rev=a5b460a407da143b32f19a503d7fcebb3edf2371
base="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
dest="$base/Win11-dark"

mkdir -p "$base"
exec 9>"$base/.glassy-icons.lock"
flock -n 9 || exit 0

if [ ! -f "$dest/index.theme" ]; then
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"' EXIT
    git init -q "$tmp/repo"
    git -C "$tmp/repo" fetch -q --depth 1 https://github.com/yeyushengfan258/Win11-icon-theme "$rev"
    git -C "$tmp/repo" checkout -q FETCH_HEAD
    out="$tmp/Win11-dark"
    mkdir "$out"
    cp -a "$tmp/repo/src/." "$out/"
    cp -a "$tmp/repo/links/." "$out/"
    cp "$tmp/repo/COPYING" "$tmp/repo/AUTHORS" "$out/"
    sed -i 's/^Name=.*/Name=Win11-dark/' "$out/index.theme"
    find "$out" -type f -name '*.svg' \( -path '*/symbolic/*' -o -path '*/actions/*' -o -path '*/devices/*' -o -path '*/places/1*' -o -path '*/places/2*' \) \
        -exec sed -i 's/#363636/#dedede/g' {} +
    [ -e "$out/apps/scalable/kitty.svg" ] || ln -s org.kde.konsole.svg "$out/apps/scalable/kitty.svg"
    rm -rf "$dest"
    mv "$out" "$dest"
    gtk-update-icon-cache -q "$dest" 2>/dev/null || true
fi

# Nur aktivieren, solange der Windows-Look noch gewaehlt ist
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
[ "$(jq -r '.glassy.platform // "linux"' "$cfg" 2>/dev/null)" = windows ] || exit 0
gsettings set org.gnome.desktop.interface.icon-theme Win11-dark 2>/dev/null || true
kwriteconfig6 --file kdeglobals --group Icons --key Theme Win11-dark 2>/dev/null || true
