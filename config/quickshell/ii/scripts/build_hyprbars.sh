#!/usr/bin/env bash
# claudes-glassy: Titelleisten-Plugin (hyprbars) passend zum installierten Hyprland bauen.
# Quelle: https://github.com/hyprwm/hyprland-plugins (Stand laut deren hyprpm.toml)
set -euo pipefail
dir="$HOME/.local/share/glassy/plugins"
rev="$(Hyprland --version 2>/dev/null | grep -oE '[0-9a-f]{40}' | head -1)"
[ -n "$rev" ] || { echo "Hyprland-Version nicht lesbar" >&2; exit 1; }
[ -f "$dir/hyprbars.so" ] && [ "$(cat "$dir/hyprbars.rev" 2>/dev/null)" = "$rev" ] && exit 0

mkdir -p "$dir"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git clone -q https://github.com/hyprwm/hyprland-plugins "$tmp/r"
pin="$(sed -n "s/.*\[\"$rev\", *\"\([0-9a-f]\{40\}\)\"\].*/\1/p" "$tmp/r/hyprpm.toml")"
[ -n "$pin" ] || { echo "hyprbars: kein passender Stand fuer dieses Hyprland" >&2; exit 1; }
git -C "$tmp/r" checkout -q "$pin"
nice -n 19 make -s -C "$tmp/r/hyprbars"
# mv statt cp: ein geladenes Plugin darf nicht ueberschrieben werden
cp "$tmp/r/hyprbars/hyprbars.so" "$dir/.hyprbars.new"
mv -f "$dir/.hyprbars.new" "$dir/hyprbars.so"
echo "$rev" > "$dir/hyprbars.rev"
