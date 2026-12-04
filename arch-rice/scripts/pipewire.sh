#!/bin/sh
# Arch-rice – PipeWire für die Hyprland-Sitzung starten
#   pipewire.sh [start|restart|stop]
# Mit systemd starten pipewire/wireplumber als User-Dienste von selbst.
# Ohne systemd (runit, OpenRC, dinit, s6 – z. B. Artix/Kryon) startet dieses Skript sie pro Sitzung.
# Copyright (C) 2026 3rr0r303YT – GPL-3.0-or-later

if [ -d /run/systemd/system ] && command -v systemctl >/dev/null; then
    case ${1:-start} in
        restart) systemctl --user restart pipewire pipewire-pulse wireplumber 2>/dev/null ;;
        stop)    systemctl --user stop pipewire pipewire-pulse wireplumber 2>/dev/null ;;
    esac
    exit 0
fi

stop() {
    pkill -u "$(id -u)" -x wireplumber 2>/dev/null
    pkill -u "$(id -u)" -x pipewire-pulse 2>/dev/null
    pkill -u "$(id -u)" -x pipewire 2>/dev/null
    sleep 1
}

start() {
    command -v pipewire >/dev/null || { echo "pipewire ist nicht installiert" >&2; exit 1; }
    if pgrep -u "$(id -u)" -x pipewire >/dev/null; then return 0; fi
    log=${XDG_STATE_HOME:-$HOME/.local/state}/arch-rice
    mkdir -p "$log"
    pipewire >>"$log/pipewire.log" 2>&1 &
    sleep 1
    if command -v pipewire-pulse >/dev/null; then pipewire-pulse >>"$log/pipewire.log" 2>&1 & fi
    if command -v wireplumber >/dev/null; then wireplumber >>"$log/pipewire.log" 2>&1 & fi
}

case ${1:-start} in
    start)   start ;;
    restart) stop; start ;;
    stop)    stop ;;
    *) echo "Nutzung: $0 [start|restart|stop]" >&2; exit 1 ;;
esac
