#!/bin/sh
# Arch-rice – power menu (Waybar power button, Super+Shift+E)
# loginctl works with systemd-logind and elogind (runit/OpenRC); if polkit refuses,
# fall back to the init system's own command via sudo (non-interactive).
power() {
    loginctl "$1" 2>/dev/null && return 0
    case $1 in
        poweroff) sudo -n /usr/bin/poweroff 2>/dev/null || sudo -n /sbin/poweroff ;;
        reboot)   sudo -n /usr/bin/reboot 2>/dev/null || sudo -n /sbin/reboot ;;
        suspend)  sudo -n /usr/bin/loginctl suspend 2>/dev/null || sudo -n /usr/bin/zzz ;;
    esac || notify-send -a Arch-rice "Power menu" "Not allowed: $1 (polkit/sudo)"
}

choice=$(printf '%s\n' "  Sperren" "  Abmelden" "  Ruhezustand" "  Neu starten" "  Ausschalten" |
    rofi -dmenu -i -p "" -theme "$HOME/.config/rofi/menu.rasi")
case "$choice" in
    *Sperren)      loginctl lock-session 2>/dev/null || hyprlock ;;
    *Abmelden)     "$(dirname "$(readlink -f "$0")")/hl-dispatch.sh" 'hl.dsp.exit()' exit ;;
    *Ruhezustand)  power suspend ;;
    *"Neu starten") power reboot ;;
    *Ausschalten)  power poweroff ;;
esac
