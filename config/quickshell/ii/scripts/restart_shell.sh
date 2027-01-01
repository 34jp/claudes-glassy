#!/usr/bin/env bash
# claudes-glassy: laufende Shell einmal sauber neu starten (z. B. nach einem Icon-Wechsel).
# Laeuft keine, passiert nichts. Es laeuft danach nie mehr als eine.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/glassy-restart-shell.lock"
flock -n 9 || exit 0
running() { qs -c ii list 2>/dev/null | grep -q 'Process ID'; }

sleep "${1:-0}"
running || exit 0
qs -c ii kill >/dev/null 2>&1
for _ in $(seq 50); do running || break; sleep 0.1; done
for _ in 1 2 3; do
    setsid -f qs -n -c ii </dev/null >/dev/null 2>&1 9>&-
    sleep 1.5
    running && exit 0
done
exit 1
