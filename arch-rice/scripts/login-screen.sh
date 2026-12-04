#!/usr/bin/env bash
# Arch-rice – grafischer Login-Screen: SDDM (Wayland über Weston) + eigenes Theme
# Copyright (C) 2026 3rr0r303YT – GPL-3.0-or-later
#
# Nutzung: ./scripts/login-screen.sh [--theme arch-rice|minecraft|mac]
#          ./install.sh --login            ./install.sh --login=minecraft
# Rückgängig: ./scripts/login-screen-uninstall.sh
# Notausgang, falls der Login-Screen nicht startet:
#   Strg+Alt+F2 → einloggen → ./scripts/login-screen-uninstall.sh → sudo reboot
set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

THEME=arch-rice
while (($#)); do
    case $1 in
        --theme) THEME=${2:-}; shift ;;
        --theme=*) THEME=${1#*=} ;;
        -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
        *) printf 'Unbekannte Option: %s\n' "$1" >&2; exit 1 ;;
    esac
    shift
done
case $THEME in
    minecraft|blocks|arch-rice-blocks) THEME=arch-rice-blocks ;;
    mac|macos|apple|arch-rice-mac) THEME=arch-rice-mac ;;
    ""|default|arch-rice) THEME=arch-rice ;;
    *) printf 'Unbekanntes Theme: %s (arch-rice | minecraft | mac)\n' "$THEME" >&2; exit 1 ;;
esac

TOTAL=7 STEP_LABEL=login
# shellcheck source=scripts/links.sh
source "$REPO/scripts/links.sh"
# shellcheck source=scripts/lib.sh
source "$REPO/scripts/lib.sh"

USER_NAME=$(id -un)
STAMP=$(date +%Y-%m-%d_%H-%M-%S)
BACKUP_DIR=$LOGIN_STATE/backup/$STAMP
MANIFEST=$LOGIN_STATE/backup/manifest
SDDM_SHARE=$LOGIN_STATE/sddm
SESSION_WRAPPER=/usr/local/bin/arch-rice-session
SESSION_FILE=/usr/share/wayland-sessions/arch-rice.desktop

# ── Backup-Helfer ─────────────────────────────────────────
# Manifest-Zeilen: "M <backupdir> <pfad>" = verändert (Original gesichert)
#                  "N - <pfad>"           = neu angelegt (wird beim Deinstallieren gelöscht)
recorded() { [[ -f $MANIFEST ]] && awk -v p="$1" '$3 == p { f = 1 } END { exit !f }' "$MANIFEST"; }
record() { # record <pfad> – vor dem ersten Ändern sichern
    local f=$1
    recorded "$f" && return 0
    $SUDO mkdir -p "$(dirname "$MANIFEST")"
    if [[ -e $f || -L $f ]]; then
        $SUDO mkdir -p "$BACKUP_DIR$(dirname "$f")"
        $SUDO cp -a "$f" "$BACKUP_DIR$f"
        echo "M $BACKUP_DIR $f" | $SUDO tee -a "$MANIFEST" >/dev/null
        info "Backup: $f"
    else
        echo "N - $f" | $SUDO tee -a "$MANIFEST" >/dev/null
    fi
}
root_write() { # root_write <ziel> [modus] – Inhalt von stdin, mit Backup, nur bei Änderung
    local f=$1 mode=${2:-0644} tmp
    tmp=$(mktemp)
    cat > "$tmp"
    if [[ -f $f ]] && cmp -s "$tmp" "$f"; then rm -f "$tmp"; return 0; fi
    record "$f"
    $SUDO install -D -m "$mode" "$tmp" "$f"
    rm -f "$tmp"
    info "geschrieben: $f"
}

printf '%s\n' "${B}Arch-rice${N} ${D}– Login-Screen (SDDM, Theme: $THEME)${N}"

# ── 1. Pakete ─────────────────────────────────────────────
step "Pakete: SDDM, Weston (Greeter-Compositor)"
# Artix: Dienstpaket für das Init-System (z. B. sddm-runit) gleich mit
install_pkgs sddm $(init_pkg sddm)
install_pkgs --optional weston qt6-wayland qt6-declarative qt6-svg
installed sddm || die "SDDM konnte nicht installiert werden – Details: $LOG"
ok "SDDM installiert"

# ── 2. Hyprland-Sitzung ───────────────────────────────────
step "Hyprland-Sitzung"
if [[ -f /usr/share/wayland-sessions/hyprland.desktop ]]; then
    ok "vorhanden: /usr/share/wayland-sessions/hyprland.desktop"
else
    warn "/usr/share/wayland-sessions/hyprland.desktop fehlt – nutze eigene Sitzung"
fi
# Eigene Sitzung mit dbus-Sitzungsbus (runit/OpenRC haben keinen systemd-User-Bus)
root_write "$SESSION_WRAPPER" 0755 <<'EOF'
#!/bin/sh
# Arch-rice – Hyprland-Sitzung für SDDM (OpenRC)
if command -v start-hyprland >/dev/null 2>&1; then H=start-hyprland; else H=Hyprland; fi
if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-run-session >/dev/null 2>&1; then
    exec dbus-run-session "$H"
fi
exec "$H"
EOF
root_write "$SESSION_FILE" <<EOF
[Desktop Entry]
Name=Hyprland (Arch-rice)
Comment=Hyprland mit dem Arch-rice
Exec=$SESSION_WRAPPER
Type=Application
DesktopNames=Hyprland
EOF
ok "Sitzung 'Hyprland (Arch-rice)' ist Standard im Login-Screen"

# ── 3. Themes ─────────────────────────────────────────────
step "SDDM-Themes"
$SUDO install -d -m 0755 "$LOGIN_STATE"
$SUDO install -d -m 0755 -o "$USER_NAME" "$SDDM_SHARE"
$SUDO mkdir -p /usr/share/sddm/themes
for t in arch-rice arch-rice-blocks arch-rice-mac; do
    dst=/usr/share/sddm/themes/$t
    record "$dst"
    $SUDO rm -rf "$dst"
    $SUDO cp -r "$REPO/sddm/$t" "$dst"
    # Farben/Wallpaper/Avatar kommen aus $SDDM_SHARE (vom Benutzer aktualisierbar)
    $SUDO ln -sfn "$SDDM_SHARE/theme.conf.user" "$dst/theme.conf.user"
    ok "Theme $t → $dst"
done
# Mauszeiger systemweit, damit SDDM ihn findet
for cur in Bibata-Modern-Ice Bibata-Modern-Classic Bibata-Modern-Amber; do
    if [[ ! -d /usr/share/icons/$cur && -d $HOME/.local/share/icons/$cur ]]; then
        record "/usr/share/icons/$cur"
        $SUDO cp -r "$HOME/.local/share/icons/$cur" /usr/share/icons/
        info "Cursor $cur nach /usr/share/icons"
    fi
done

# ── 4. SDDM-Konfiguration ─────────────────────────────────
step "SDDM-Konfiguration (Wayland, deutsche Tastatur)"
if command -v weston >/dev/null; then
    root_write /etc/sddm/arch-rice-weston.ini <<'EOF'
# Arch-rice – Weston als Compositor für den SDDM-Greeter
[core]
idle-time=0

[keyboard]
keymap_layout=de
numlock-on=true

[libinput]
enable-tap=true
EOF
    root_write /etc/sddm.conf.d/10-arch-rice.conf <<EOF
# Arch-rice – von scripts/login-screen.sh erzeugt
[General]
DisplayServer=wayland
InputMethod=
Numlock=on

[Theme]
Current=$THEME
CursorTheme=Bibata-Modern-Ice
CursorSize=24

[Users]
RememberLastUser=true
RememberLastSession=true

[Wayland]
CompositorCommand=weston --shell=kiosk -c /etc/sddm/arch-rice-weston.ini
SessionDir=/usr/share/wayland-sessions
EOF
    ok "Wayland-Modus (Greeter läuft in Weston, Tastatur: de)"
else
    warn "Weston nicht verfügbar – SDDM läuft im X11-Modus"
    root_write /etc/X11/xorg.conf.d/00-arch-rice-keyboard.conf <<'EOF'
# Arch-rice – deutsches Tastaturlayout für den Login-Screen (X11)
Section "InputClass"
    Identifier "keyboard-de"
    MatchIsKeyboard "on"
    Option "XkbLayout" "de"
EndSection
EOF
    root_write /etc/sddm.conf.d/10-arch-rice.conf <<EOF
# Arch-rice – von scripts/login-screen.sh erzeugt (X11-Fallback, Weston fehlt)
[General]
DisplayServer=x11
InputMethod=
Numlock=on

[Theme]
Current=$THEME
CursorTheme=Bibata-Modern-Ice
CursorSize=24

[Users]
RememberLastUser=true
RememberLastSession=true

[Wayland]
SessionDir=/usr/share/wayland-sessions
EOF
    command -v Xorg >/dev/null || warn "Xorg fehlt ebenfalls – Login-Screen startet so nicht (xorg-server oder weston installieren)"
fi

# ── 5. Dienste ────────────────────────────────────────────
step "Dienste ($INIT): dbus, sddm"
for s in dbus display-manager; do
    svc_exists "$s" || { warn "Dienst $(svc_name "$s") fehlt"; continue; }
    if svc_enabled "$s"; then info "$(svc_name "$s") ist aktiviert"
    elif [[ $s == display-manager ]] && svc_enable "$s" --no-start; then ok "$(svc_name "$s") aktiviert (startet beim nächsten Boot)"
    elif svc_enable "$s"; then ok "$(svc_name "$s") aktiviert"
    else die "Dienst $(svc_name "$s") konnte nicht aktiviert werden"; fi
done

# ── 6. TTY1-Autostart entfernen ───────────────────────────
step "TTY1-Autostart entfernen (sonst startet Hyprland doppelt)"
for prof in "$HOME/.bash_profile" "$HOME/.zprofile"; do
    { [[ -f $prof ]] && grep -qF "$PROFILE_BEGIN" "$prof"; } || continue
    mkdir -p "$BACKUP_ROOT/login-$STAMP"
    cp -a "$prof" "$BACKUP_ROOT/login-$STAMP/"
    sed -i "/$PROFILE_BEGIN/,/$PROFILE_END/d" "$prof"
    ok "entfernt aus ${prof/#$HOME/\~} (Backup: ${BACKUP_ROOT/#$HOME/\~}/login-$STAMP)"
done
printf 'theme=%s\nuser=%s\ndate=%s\n' "$THEME" "$USER_NAME" "$STAMP" | $SUDO tee "$LOGIN_MARKER" >/dev/null

# ── 7. Wallpaper, Farben, Avatar übertragen ───────────────
step "Login-Screen an das Rice angleichen"
if "$REPO/scripts/sddm-sync.sh"; then
    ok "Wallpaper (unscharf), Palette und Avatar übertragen"
else
    warn "sddm-sync.sh fehlgeschlagen – Theme nutzt Standardfarben"
fi
[[ -s $HOME/.face ]] || info "Eigenes Profilbild: Bild als ~/.face speichern, dann scripts/sddm-sync.sh"

print_problems
printf '\n%s╭─ Login-Screen eingerichtet ───────────────────╮%s\n' "$B" "$N"
printf '  Theme: %s · Wayland: %s\n' "$THEME" "$(command -v weston >/dev/null && echo ja || echo 'nein (X11)')"
printf '  Wird beim nächsten Neustart aktiv:  %ssudo reboot%s\n' "$B" "$N"
printf '  %sNotausgang:%s Strg+Alt+F2 → einloggen →\n' "$Y$B" "$N"
printf '    ./scripts/login-screen-uninstall.sh && sudo reboot\n'
printf '  Rückgängig: ./scripts/login-screen-uninstall.sh\n'
printf '%s╰───────────────────────────────────────────────╯%s\n' "$B" "$N"
