#!/usr/bin/env bash
# Arch-rice – Installer
# Copyright (C) 2026 3rr0r303YT
# This program is free software: GNU GPL-3.0-or-later (siehe LICENSE)
set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DEV=0 WE=0 DRY_RUN=0 CLAUDE=1 LOGIN=0 LOGIN_THEME=arch-rice GRUB=0 APPS=1 AV=1
# GRUB (blaues Theme, 5 s Menü) standardmäßig, wenn GRUB der Bootloader ist
if [[ -f /etc/default/grub ]]; then GRUB=1; fi
for arg in "$@"; do
    case $arg in
        --dev)     DEV=1 ;;
        --we)      WE=1 ;;
        --dry-run) DRY_RUN=1 ;;
        --no-claude) CLAUDE=0 ;;
        --login|--login=default|--login=arch-rice) LOGIN=1 LOGIN_THEME=arch-rice ;;
        --login=minecraft|--login=blocks) LOGIN=1 LOGIN_THEME=arch-rice-blocks ;;
        --login=mac|--login=macos) LOGIN=1 LOGIN_THEME=arch-rice-mac ;;
        --grub)    GRUB=1 ;;
        --no-grub) GRUB=0 ;;
        --no-apps) APPS=0 ;;
        --no-av)   AV=0 ;;
        -h|--help)
            printf 'Nutzung: ./install.sh [--dev] [--we] [--login[=minecraft|mac]] [--no-grub] [--no-apps] [--no-av] [--no-claude] [--dry-run]\n'
            printf '  --dev      zusätzlich Entwickler-Setup (scripts/dev-setup.sh)\n'
            printf '  --we       zusätzlich Wallpaper Engine (scripts/wallpaperengine.sh)\n'
            printf '  --login    grafischer Login-Screen (SDDM, Wayland); --login=minecraft (Klötzchen) / --login=mac (macOS-Stil)\n'
            printf '  --no-grub  GRUB nicht anfassen (Standard: Klötzchen-Theme, Menü 5 s, Windows-Eintrag)\n'
            printf '  --no-apps  ohne Spotify + Spicetify, Gaming-Apps (Minecraft, CurseForge, Sober), Proton/OpSec-Apps, OBS\n'
            printf '  --no-av    ohne Virenschutz (ClamAV + Echtzeit-Wächter für Downloads/Minecraft-Mods)\n'
            printf '  --no-claude  Claude Code nicht installieren\n'
            printf '  --dry-run  nur anzeigen, was installiert/geändert würde (keine Änderungen)\n'
            exit 0 ;;
        *) printf 'Unbekannte Option: %s (siehe --help)\n' "$arg" >&2; exit 1 ;;
    esac
done

TOTAL=$((13 + CLAUDE + APPS + AV + LOGIN + GRUB + DEV + WE))
# shellcheck source=scripts/links.sh
source "$REPO/scripts/links.sh"
# shellcheck source=scripts/lib.sh
source "$REPO/scripts/lib.sh"

USER_NAME="$(id -un)"
DONE=()

# ── Paketlisten (Arch-Repos, AUR über paru) ────────────────
# "a|b" = Alternativen (erstes verfügbare Paket wird genommen)
PKGS_BASE=( git base-devel pacman-contrib )
PKGS_DESKTOP=(
    hyprland hyprlock hypridle
    xdg-desktop-portal-hyprland xdg-desktop-portal xdg-desktop-portal-gtk
    waybar rofi mako kitty xdg-utils
    "awww|swww" mpvpaper mpv ffmpeg
    playerctl grim slurp wl-clipboard
    brightnessctl libnotify xdg-user-dirs
    dconf imagemagick curl xz
    dbus polkit
)
PKGS_TOYS=( fastfetch cava btop cmatrix tty-clock python-pipx python-pywal16 )
PKGS_OPTIONAL=(
    hyprpolkitagent pavucontrol thunar networkmanager
    bluez bluez-utils blueman papirus-icon-theme bibata-cursor-theme-bin
)
PKGS_FONTS=( inter-font ttf-jetbrains-mono ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols ttf-font-awesome noto-fonts noto-fonts-emoji noto-fonts-cjk )
PKGS_FIREFOX=( firefox )
PKGS_AUDIO=( pipewire wireplumber pipewire-pulse pipewire-alsa )
PKGS_GPU=( linux-firmware mesa vulkan-radeon vulkan-icd-loader libva-mesa-driver vulkan-tools mesa-utils )
PKGS_GAMING=( gamemode mangohud flatpak )
ALL_GROUPS=(PKGS_BASE PKGS_DESKTOP PKGS_TOYS PKGS_OPTIONAL PKGS_FONTS PKGS_FIREFOX PKGS_AUDIO PKGS_GPU PKGS_GAMING)

# ── Dry-Run ────────────────────────────────────────────────
dry_run() {
    local spec a group
    TOTAL=3
    printf '%s\n' "${B}Arch-rice – Dry-Run${N} ${D}(keine Änderungen, kein sudo)${N}"

    step "System"
    ok "Distribution: $DISTRO · Init: $INIT"
    if command -v paru >/dev/null || command -v yay >/dev/null; then ok "AUR-Helfer vorhanden"
    else info "kein AUR-Helfer → würde paru-bin aus dem AUR bauen"; fi

    step "Pakete"
    for group in "${ALL_GROUPS[@]}"; do
        local -n list=$group
        printf '  %s%s%s\n' "$B" "${group#PKGS_}" "$N"
        for spec in "${list[@]}"; do
            if ! a=$(resolve_spec "$spec"); then
                printf '    %s✘%s %-45s nicht verfügbar\n' "$R" "$N" "${spec//|/ | }"; SKIPPED+=("${spec//|/ oder }")
            elif installed "$a"; then printf '    %s✔%s %-45s installiert\n' "$G" "$N" "$a"
            elif in_repos "$a"; then printf '    %s+%s %-45s wird installiert (pacman)\n' "$C" "$N" "$a"; PLAN_NEW+=("$a")
            else printf '    %s+%s %-45s wird installiert (AUR)\n' "$Y" "$N" "$a"; PLAN_NEW+=("$a"); fi
        done
        unset -n list
    done

    step "Weitere Aktionen"
    grep -qE '^\s*de_DE\.UTF-8' /etc/locale.gen 2>/dev/null || info "würde de_DE.UTF-8 in /etc/locale.gen ergänzen"
    for entry in "${LINKS[@]}"; do info "Symlink ~/${entry#*|} → ${entry%%|*}"; done
    info "Bibata-Cursor + sptlrx, Platzhalter-Wallpaper → $WALLPAPER_DIR"
    info "Firefox-Policies nach /etc/firefox/policies (+ /usr/lib/firefox/distribution), Standardbrowser"
    info "Dienste ($INIT): dbus, bluetooth (falls bluez)"
    info "Flatpak: Flathub (user), com.valvesoftware.Steam, MangoHud-Vulkan-Layer"
    info "Proton/.exe: ${PROTON_FLATPAKS[*]}; .exe-Dateien öffnen mit Bottles"
    info "Themes: Standard lofi (Farben aus dem Wallpaper), Wechsel mit Super+Shift+T"
    info "Autostart: Hyprland auf TTY1 (~/.bash_profile), fastfetch in kitty (~/.bashrc)"
    if ((CLAUDE)); then info "Claude Code: nativer Installer (claude.ai/install.sh), PATH in ~/.bashrc, Super+K"; fi
    if ((LOGIN)); then info "Login-Screen: SDDM, Theme $LOGIN_THEME, Dienst sddm ($INIT), TTY1-Autostart entfällt"; fi
    if ((DEV)); then info "Dev-Setup: scripts/dev-setup.sh"; fi
    if ((WE)); then info "Wallpaper Engine: scripts/wallpaperengine.sh"; fi
    print_problems
    printf '\n%sDry-Run beendet – nichts wurde geändert. Log: %s%s\n' "$B" "$LOG" "$N"
}

if [[ $DRY_RUN -eq 1 ]]; then dry_run; exit 0; fi

printf '%s\n' "${B}Arch-rice${N} ${D}– Hyprland Setup für $USER_NAME auf $DISTRO ($INIT) · Log: $LOG${N}"

# ── 1. Grundwerkzeuge + AUR-Helfer ─────────────────────────
step "Grundwerkzeuge (git, base-devel, AUR-Helfer)"
install_pkgs "${PKGS_BASE[@]}"
command -v git >/dev/null || die "git konnte nicht installiert werden."
ensure_aur_helper || warn "kein AUR-Helfer – AUR-Pakete werden übersprungen"
ok "git + ${AUR_HELPER##*/} vorhanden"
DONE+=("Grundwerkzeuge, AUR-Helfer ${AUR_HELPER##*/}")

# ── 2. Locale ──────────────────────────────────────────────
step "Locale"
if ! grep -qE '^\s*de_DE\.UTF-8' /etc/locale.gen 2>/dev/null; then
    echo "de_DE.UTF-8 UTF-8" | $SUDO tee -a /etc/locale.gen >/dev/null
    $SUDO locale-gen >>"$LOG" 2>&1 || warn "locale-gen fehlgeschlagen"
    info "Locale de_DE.UTF-8 erzeugt"
fi
ok "Locale bereit"

# ── 4. Desktop-Pakete ──────────────────────────────────────
step "Hyprland & Desktop-Pakete"
install_pkgs "${PKGS_DESKTOP[@]}"
installed hyprland || die "Hyprland wurde nicht installiert – Details im Log ($LOG)."
install_pkgs "${PKGS_TOYS[@]}"
install_pkgs --optional "${PKGS_OPTIONAL[@]}"
ok "Desktop-Pakete installiert"
DONE+=("Hyprland, hyprlock, hypridle, Waybar, rofi, mako, kitty, swww, mpvpaper, cava, btop, cmatrix, tty-clock")

# ── 5. Fonts ───────────────────────────────────────────────
step "Fonts (JetBrains Mono, Font Awesome, Noto CJK/Emoji)"
install_pkgs "${PKGS_FONTS[@]}"
fc-cache -f >/dev/null 2>&1 || true
ok "Fonts installiert"
DONE+=("Fonts JetBrains Mono, Font Awesome, Noto CJK")

# ── 6. Themes ──────────────────────────────────────────────
step "Themes: Adwaita-dark, Papirus-Dark, Bibata-Cursor"
if [[ -d /usr/share/icons/Papirus-Dark || -d $HOME/.local/share/icons/Papirus-Dark ]]; then ok "Icons: Papirus-Dark"
else warn "Papirus-Dark nicht installiert (papirus-icon-theme)"; fi
# Bibata-Mauszeiger: Ice (weiß), Classic (schwarz), Amber – je nach Theme
mkdir -p "$HOME/.local/share/icons"
for cur in Bibata-Modern-Ice Bibata-Modern-Classic Bibata-Modern-Amber; do
    if [[ -d $HOME/.local/share/icons/$cur/cursors ]]; then ok "Cursor: $cur"; continue; fi
    tmp=$(mktemp -d)
    if curl -fsSL -o "$tmp/c.tar.xz" "https://github.com/ful1e5/Bibata_Cursor/releases/latest/download/$cur.tar.xz" \
        && tar -xJf "$tmp/c.tar.xz" -C "$HOME/.local/share/icons"; then
        ok "Cursor: $cur"
    else
        warn "$cur konnte nicht geladen werden"; SKIPPED+=("$cur (Download)")
    fi
    rm -rf "$tmp"
done
"$REPO/scripts/cursor.sh" Bibata-Modern-Ice 24 >/dev/null || warn "Standard-Cursor bleibt"
DONE+=("Themes: Adwaita-dark, Papirus-Dark, Bibata-Cursor (Ice/Classic/Amber)")

# ── 7. Configs verlinken ───────────────────────────────────
step "Configs sichern & verlinken"
STAMP=$(date +%Y-%m-%d_%H-%M-%S)
BACKUP="$BACKUP_ROOT/$STAMP"
backed=0
link_one() { # link_one <quelle> <ziel relativ zu $HOME>  – sichert Vorhandenes, dann Symlink
    local src=$1 rel=$2 dst="$HOME/$2"
    if [[ -L $dst && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
        info "ok: ~/$rel"; return 0
    fi
    if [[ -e $dst || -L $dst ]]; then
        mkdir -p "$BACKUP/$(dirname "$rel")"
        mv "$dst" "$BACKUP/$rel"
        backed=1; info "gesichert: ~/$rel"
    fi
    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
    ok "verlinkt: ~/$rel"
}
# Aufräumen: Links früherer Rice-Versionen (wofi, mako, Dock)
for rel in "${LEGACY_LINKS[@]}"; do
    if [[ -L $HOME/$rel && "$(readlink "$HOME/$rel")" == "$REPO"/* ]]; then rm "$HOME/$rel"; info "alt entfernt: ~/$rel"; fi
done
for entry in "${LINKS[@]}"; do
    src="$REPO/${entry%%|*}"; src="${src%/.}"
    link_one "$src" "${entry#*|}"
done
# Links im Repo auf die generierten Farben (gitignored)
# GTK-Farben des aktiven Themes (wal/templates/gtk-colors.css)
for entry in "${CACHE_LINKS[@]}"; do
    link_one "$HOME/${entry%%|*}" "${entry#*|}"
done
for entry in "${GENERATED_LINKS[@]}"; do
    ln -sfn "$HOME/${entry#*|}" "$REPO/${entry%%|*}"
done
if [[ $backed -eq 1 ]]; then DONE+=("Backup: $BACKUP"); fi
"$REPO/scripts/hypr-version.sh"
xdg-user-dirs-update >/dev/null 2>&1 || true
gsettings set org.gnome.desktop.interface gtk-theme 'Adwaita-dark'          2>/dev/null || true
gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'         2>/dev/null || true
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'        2>/dev/null || true
gsettings set org.gnome.desktop.interface font-name 'JetBrains Mono 10'     2>/dev/null || true
gsettings set org.gnome.desktop.interface monospace-font-name 'JetBrains Mono 11' 2>/dev/null || true
DONE+=("Configs verlinkt nach ~/.config")

# ── 8. Wallpaper & Farben ──────────────────────────────────
step "Wallpaper & dynamische Farben (pywal16)"
if command -v wal >/dev/null; then
    ok "pywal16 vorhanden"
elif "$REPO/scripts/ensure-pipx.sh" >>"$LOG" 2>&1 && pipx install pywal16 >>"$LOG" 2>&1; then
    ok "pywal16 installiert (pipx: $(command -v pipx))"
else
    warn "pywal16 nicht installierbar – festes Fallback-Farbschema wird genutzt"; FAILED+=("pywal16 (pipx)")
fi
mkdir -p "$WALLPAPER_DIR"
for f in "$REPO"/wallpapers/*.jpg; do
    [[ -e $WALLPAPER_DIR/$(basename "$f") ]] || { cp "$f" "$WALLPAPER_DIR/"; info "Wallpaper: $(basename "$f")"; }
done
"$REPO/scripts/wallpaper.sh" init || die "Farbschema konnte nicht erzeugt werden."
[[ -f $HOME/.cache/wal/colors-hyprland.conf ]] || die "$HOME/.cache/wal/colors-hyprland.conf fehlt."
ok "Farbschema aus $(basename "$(cat "$HOME/.cache/rice/wallpaper")")"

# btop: Terminal-Farben (folgen pywal)
BTOP="$HOME/.config/btop/btop.conf"; mkdir -p "$(dirname "$BTOP")"
if [[ -f $BTOP ]]; then
    sed -i -e 's/^color_theme *=.*/color_theme = "TTY"/' -e 's/^theme_background *=.*/theme_background = False/' "$BTOP"
    grep -q '^color_theme' "$BTOP" || echo 'color_theme = "TTY"' >> "$BTOP"
else
    printf 'color_theme = "TTY"\ntheme_background = False\nrounded_corners = True\n' > "$BTOP"
fi
ok "btop: TTY-Theme (pywal-Farben)"

# Songtext-Overlay (optional): sptlrx aus GitHub-Release
if command -v sptlrx >/dev/null; then
    ok "sptlrx vorhanden"
else
    url=$(curl -fsSL https://api.github.com/repos/raitonoberu/sptlrx/releases/latest 2>/dev/null |
        grep -oE '"browser_download_url": *"[^"]+linux_(amd64|x86_64)[^"]*\.tar\.gz"' | head -n1 | grep -oE 'https[^"]+' || true)
    tmp=$(mktemp -d)
    if [[ -n $url ]] && curl -fsSL "$url" | tar -xz -C "$tmp" && [[ -f $tmp/sptlrx ]]; then
        install -Dm755 "$tmp/sptlrx" "$HOME/.local/bin/sptlrx"; ok "sptlrx installiert (Songtexte, Super+Y)"
    else
        warn "sptlrx nicht installiert (optional)"; SKIPPED+=("sptlrx (Download, optional)")
    fi
    rm -rf "$tmp"
fi
DONE+=("Wallpaper in ~/Pictures/wallpapers, Farben via pywal16")

# ── 8. Firefox ─────────────────────────────────────────────
step "Firefox"
install_pkgs "${PKGS_FIREFOX[@]}"
FF_BIN=$(command -v firefox || true)
if [[ -z $FF_BIN ]]; then
    warn "Firefox nicht installiert – Firefox-Einrichtung übersprungen"
else
    ok "Firefox: $FF_BIN"

    # Policies: Telemetrie aus, Tracking-Schutz streng, uBlock Origin
    FF_POLICY_DIRS=(/etc/firefox/policies)
    [[ -d /usr/lib/firefox ]] && FF_POLICY_DIRS+=(/usr/lib/firefox/distribution)
    for d in "${FF_POLICY_DIRS[@]}"; do write_root "$d/policies.json" < "$REPO/firefox/policies.json"; done
    ok "policies.json (${FF_POLICY_DIRS[*]})"

    # Standardbrowser
    FF_DESKTOP=firefox.desktop
    [[ -f /usr/share/applications/$FF_DESKTOP ]] || FF_DESKTOP=firefox.desktop
    xdg-mime default "$FF_DESKTOP" x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml \
        || warn "xdg-mime fehlgeschlagen"
    XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-Hyprland} xdg-settings set default-web-browser "$FF_DESKTOP" 2>/dev/null || true
    ok "Standardbrowser: $FF_DESKTOP"

    # Profil finden bzw. einmalig headless anlegen lassen
    ff_profile() {
        local base ini p
        for base in "$HOME/.config/mozilla/firefox" "$HOME/.mozilla/firefox"; do
            ini="$base/profiles.ini"; [[ -f $ini ]] || continue
            p=$(awk -F= '/^\[Install/{s=1;next} /^\[/{s=0} s && $1=="Default"{print $2; exit}' "$ini")
            [[ -n $p ]] || p=$(awk -F= '/^\[/{path="";def=0} $1=="Path"{path=$2} $1=="Default"&&$2=="1"{def=1} def&&path!=""{print path; exit}' "$ini")
            [[ -n $p ]] || continue
            [[ $p == /* ]] || p="$base/$p"
            [[ -d $p ]] && { echo "$p"; return 0; }
        done
        return 1
    }
    if ! FF_PROFILE=$(ff_profile); then
        info "lege Firefox-Profil an (headless) …"
        timeout 20 "$FF_BIN" --headless --no-remote about:blank >/dev/null 2>&1 || true
        sleep 1
    fi
    if FF_PROFILE=$(ff_profile); then
        FF_REL=${FF_PROFILE#"$HOME"/}
        link_one "$REPO/firefox/user.js" "$FF_REL/user.js"
        link_one "$REPO/firefox/userChrome.css" "$FF_REL/chrome/userChrome.css"
        mkdir -p "$(dirname "$EXTRA_LINKS_FILE")"; touch "$EXTRA_LINKS_FILE"
        for rel in "$FF_REL/user.js" "$FF_REL/chrome/userChrome.css"; do
            grep -qxF "$rel" "$EXTRA_LINKS_FILE" || echo "$rel" >> "$EXTRA_LINKS_FILE"
        done
        ok "Rice-Look im Profil ${FF_PROFILE/#$HOME/\~}"
    else
        warn "Kein Firefox-Profil gefunden – Firefox einmal starten und ./install.sh erneut ausführen"
    fi
fi
if [[ $backed -eq 1 && ! " ${DONE[*]} " == *"Backup: $BACKUP"* ]]; then DONE+=("Backup: $BACKUP"); fi
DONE+=("Firefox (Standardbrowser, Policies, uBlock Origin, userChrome.css)")

# ── 8. Audio ───────────────────────────────────────────────
step "PipeWire + WirePlumber"
install_pkgs "${PKGS_AUDIO[@]}"
for g in audio video input pipewire seat gamemode plugdev; do
    if getent group "$g" >/dev/null && ! id -nG "$USER_NAME" | grep -w "$g" >/dev/null; then
        if $SUDO usermod -aG "$g" "$USER_NAME"; then info "Gruppe $g hinzugefügt"; else warn "usermod -aG $g fehlgeschlagen"; fi
    fi
done
for s in dbus bluetooth; do
    svc_exists "$s" || continue
    if svc_enabled "$s"; then info "Dienst $s aktiv ($INIT)"
    elif svc_enable "$s"; then info "Dienst $s aktiviert ($INIT)"
    else warn "Dienst $s konnte nicht aktiviert werden"; fi
done
command -v pipewire >/dev/null || warn "pipewire fehlt"
if [[ $INIT == systemd ]]; then ok "PipeWire startet über systemd --user"
else ok "PipeWire startet mit Hyprland (scripts/pipewire.sh)"; fi
DONE+=("PipeWire/WirePlumber")

# ── 9. Autostart ───────────────────────────────────────────
step "Hyprland-Autostart auf TTY1"
if [[ $LOGIN -eq 1 || -f $LOGIN_MARKER ]]; then
    # Login-Screen übernimmt den Start – TTY1-Autostart würde Hyprland doppelt starten
    info "Login-Screen aktiv – kein TTY1-Autostart"
else
    for prof in "$HOME/.bash_profile" "$HOME/.zprofile"; do
        [[ $prof == *zprofile && ! -f $prof ]] && continue
        touch "$prof"
        if grep -qF "$PROFILE_BEGIN" "$prof"; then
            sed -i "/$PROFILE_BEGIN/,/$PROFILE_END/d" "$prof"
        fi
        printf '\n%s\n' "$PROFILE_SNIPPET" >> "$prof"
        ok "Autostart in ${prof/#$HOME/\~}"
    done
fi
touch "$HOME/.bashrc"
grep -qF "$FASTFETCH_BEGIN" "$HOME/.bashrc" && sed -i "/$FASTFETCH_BEGIN/,/$FASTFETCH_END/d" "$HOME/.bashrc"
cat >> "$HOME/.bashrc" <<EOF
$FASTFETCH_BEGIN
if [[ \$- == *i* && -n \${KITTY_WINDOW_ID:-} && -z \${ARCH_RICE_FASTFETCH:-} ]] && command -v fastfetch >/dev/null; then
    export ARCH_RICE_FASTFETCH=1
    fastfetch
fi
$FASTFETCH_END
EOF
ok "fastfetch beim Öffnen von kitty (~/.bashrc)"
rice_prompt
ok "Prompt: nur Benutzername + Ordner (~/.bashrc)"
DONE+=("Autostart Hyprland auf TTY1, fastfetch in kitty")

# ── 10. Grafik ─────────────────────────────────────────────
step "Mesa / Vulkan (AMD Radeon)"
install_pkgs "${PKGS_GPU[@]}"
if installed vulkan-radeon; then ok "Mesa (radeonsi + RADV) installiert"
else warn "vulkan-radeon fehlt"; fi
command -v vulkaninfo >/dev/null && info "Test: vulkaninfo --summary"
DONE+=("Mesa/Vulkan (RADV) für AMD Radeon")

# ── 11. Gaming ─────────────────────────────────────────────
step "Gaming: gamemode, mangohud, Flatpak, Steam"
install_pkgs "${PKGS_GAMING[@]}"
if ! command -v flatpak >/dev/null; then
    warn "flatpak nicht verfügbar – Steam übersprungen"; FAILED+=("Steam (flatpak fehlt)")
elif ! flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo; then
    warn "Flathub konnte nicht eingerichtet werden"; FAILED+=("Flathub")
else
    ok "Flathub (user) eingerichtet"
    if flatpak info --user com.valvesoftware.Steam >/dev/null 2>&1; then
        ok "Steam bereits installiert"
    elif flatpak install --user -y --noninteractive flathub com.valvesoftware.Steam; then
        ok "Steam installiert (Super+G)"
    else
        warn "Steam-Flatpak konnte nicht installiert werden"; FAILED+=("com.valvesoftware.Steam (Flatpak)")
    fi
    RT=$(flatpak info --user com.valvesoftware.Steam 2>/dev/null | awk -F/ '/Runtime:/{print $NF}' || true)
    if [[ -n $RT ]]; then
        if flatpak install --user -y --noninteractive flathub "org.freedesktop.Platform.VulkanLayer.MangoHud//$RT"; then
            ok "MangoHud-Layer für Steam ($RT)"
        else
            warn "MangoHud-Flatpak-Layer nicht installiert"; FAILED+=("org.freedesktop.Platform.VulkanLayer.MangoHud//$RT")
        fi
        flatpak override --user --filesystem=xdg-config/MangoHud:ro --talk-name=com.feralinteractive.GameMode \
            com.valvesoftware.Steam || warn "flatpak override fehlgeschlagen"
    fi

    # Proton & .exe-Spiele: Proton-GE für Steam, ProtonUp-Qt, Bottles
    for app in "${PROTON_FLATPAKS[@]}"; do
        if flatpak info --user "$app" >/dev/null 2>&1; then ok "$app vorhanden"
        elif flatpak install --user -y --noninteractive flathub "$app"; then ok "$app installiert"
        else warn "$app nicht installiert"; FAILED+=("$app (Flatpak)"); fi
    done
    # .exe-Dateien per Doppelklick mit Bottles öffnen
    if flatpak info --user com.usebottles.bottles >/dev/null 2>&1; then
        if xdg-mime default com.usebottles.bottles.desktop application/x-ms-dos-executable \
            application/x-msdownload application/vnd.microsoft.portable-executable application/x-msi 2>/dev/null; then
            ok ".exe/.msi → Bottles"
        else
            warn "xdg-mime für .exe fehlgeschlagen"
        fi
        # Bottles darf Spiele aus dem Home-Ordner und von weiteren Laufwerken starten
        flatpak override --user --filesystem=home --filesystem=/run/media com.usebottles.bottles || true
    fi
fi
DONE+=("gamemode, mangohud, Flatpak + Flathub, Steam, Proton-GE, ProtonUp-Qt, Bottles")

# ── Apps: Spotify + Spicetify, Minecraft Java, Sober, OBS ──
if [[ $APPS -eq 1 ]]; then
    step "Apps: Spotify, Gaming, OpSec (Proton), OBS Studio"
    if [[ $DRY_RUN -eq 1 ]]; then info "würde ausführen: ./scripts/apps.sh"
    elif "$REPO/scripts/apps.sh"; then DONE+=("Spotify + Spicetify, Minecraft, CurseForge, Sober, Mullvad VPN, Proton Pass/Mail/Calendar, Tor Browser, Signal, OBS")
    else warn "Apps unvollständig"; FAILED+=("Apps (einzeln: ./scripts/apps.sh)"); fi
fi

# ── Virenschutz: ClamAV + Echtzeit-Wächter ─────────────────
if [[ $AV -eq 1 ]]; then
    step "Virenschutz (ClamAV)"
    if [[ $DRY_RUN -eq 1 ]]; then info "würde ausführen: ./scripts/antivirus.sh setup"
    elif "$REPO/scripts/antivirus.sh" setup; then DONE+=("Virenschutz: ClamAV, Echtzeit-Wächter (Downloads, Minecraft, CurseForge), Quarantäne")
    else warn "Virenschutz unvollständig"; FAILED+=("Virenschutz (einzeln: ./scripts/antivirus.sh setup)"); fi
fi

# ── Claude Code ────────────────────────────────────────────
if [[ $CLAUDE -eq 1 ]]; then
    step "Claude Code (nativer Installer)"
    if out=$("$REPO/scripts/install-claude-code.sh" 2>&1); then
        while IFS= read -r l; do info "$l"; done <<<"$out"
        ok "Claude Code bereit – im Terminal: claude  ·  Taste: Super+K"
        DONE+=("Claude Code ($(claude --version 2>/dev/null || echo installiert))")
    else
        printf '%s\n' "$out" >> "$LOG"
        warn "Claude Code konnte nicht installiert werden"; FAILED+=("Claude Code (einzeln: ./scripts/install-claude-code.sh)")
    fi
fi

# ── Login-Screen (optional) ────────────────────────────────
if [[ $LOGIN -eq 1 ]]; then
    step "Login-Screen (SDDM)"
    if "$REPO/scripts/login-screen.sh" --theme "$LOGIN_THEME"; then
        DONE+=("Login-Screen: SDDM mit Theme $LOGIN_THEME (Notausgang: Strg+Alt+F2 → ./scripts/login-screen-uninstall.sh)")
    else
        warn "Login-Screen-Einrichtung fehlgeschlagen – TTY1-Autostart wird wieder eingetragen"
        FAILED+=("Login-Screen (einzeln: ./scripts/login-screen.sh)")
        if [[ ! -f $LOGIN_MARKER ]] && ! grep -qF "$PROFILE_BEGIN" "$HOME/.bash_profile" 2>/dev/null; then
            printf '\n%s\n' "$PROFILE_SNIPPET" >> "$HOME/.bash_profile"
            ok "TTY1-Autostart in ~/.bash_profile"
        fi
    fi
fi

# ── GRUB ───────────────────────────────────────────────────
if [[ $GRUB -eq 1 ]]; then
    step "GRUB-Bootmenü (Klötzchen-Theme, 5 s, Windows-Eintrag)"
    if [[ $DRY_RUN -eq 1 ]]; then info "würde ausführen: ./scripts/grub-setup.sh --timeout 5"
    elif "$REPO/scripts/grub-setup.sh" --timeout 5; then DONE+=("GRUB: Klötzchen-Theme, Menü 5 s sichtbar, Windows über os-prober")
    else warn "GRUB-Einrichtung fehlgeschlagen"; FAILED+=("GRUB (einzeln: ./scripts/grub-setup.sh)"); fi
fi

# ── Wallpaper Engine (optional) ────────────────────────────
if [[ $WE -eq 1 ]]; then
    step "Wallpaper Engine (linux-wallpaperengine)"
    if "$REPO/scripts/wallpaperengine.sh"; then DONE+=("Wallpaper Engine: linux-wallpaperengine in ~/.local/bin")
    else warn "Wallpaper-Engine-Setup fehlgeschlagen"; FAILED+=("Wallpaper Engine (einzeln: ./scripts/wallpaperengine.sh)"); fi
fi

# ── Dev-Setup (optional) ───────────────────────────────────
if [[ $DEV -eq 1 ]]; then
    step "Entwickler-Setup"
    if "$REPO/scripts/dev-setup.sh"; then DONE+=("Dev-Setup: VS Code, Claude Code, Python, Dev-Tools")
    else warn "Dev-Setup fehlgeschlagen"; FAILED+=("Dev-Setup (einzeln: ./scripts/dev-setup.sh)"); fi
fi

# ── 12. Fertig ─────────────────────────────────────────────
step "Abschluss"
fc-cache -f >/dev/null 2>&1 || true
ok "Alles erledigt"

printf '\n%s╭─ Zusammenfassung ─────────────────────────────╮%s\n' "$B" "$N"
for d in "${DONE[@]}"; do printf '  %s✔%s %s\n' "$G" "$N" "$d"; done
printf '%s╰───────────────────────────────────────────────╯%s\n' "$B" "$N"
print_problems
printf '\n%sLog:%s %s\n' "$B" "$N" "$LOG"
printf '\n%sJetzt neu starten:%s %s\n' "$B$Y" "$N" "sudo reboot"
printf '%sNach dem Login auf TTY1 startet Hyprland automatisch.%s\n' "$D" "$N"
printf '%sSteam in Spielen: Startoptionen  →  gamemoderun mangohud %%command%%%s\n\n' "$D" "$N"
if [[ -t 0 ]]; then
    read -r -p "Jetzt neu starten? [j/N] " a || a=""
    if [[ $a =~ ^[jJyY]$ ]]; then $SUDO reboot; fi
fi
exit 0
