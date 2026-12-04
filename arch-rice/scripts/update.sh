#!/usr/bin/env bash
# Arch-rice – Rice (und optional das System) aktualisieren
# Copyright (C) 2026 3rr0r303YT – GPL-3.0-or-later
#
# Nutzung: ./scripts/update.sh            Rice: git pull, Links prüfen, Farben, Hyprland/Waybar/mako neu laden;
#                                         installiert Hyprland (+ hyprlock, hypridle, Portal), falls es fehlt
#          ./scripts/update.sh --system   zusätzlich: ganzes System (pacman -Syu), AUR-Pakete
#                                         (paru/yay) + Flatpaks
#          --no-relogin                   danach NICHT zum Login-Screen zurückkehren
#          (Standard: am Ende startet der Login-Screen neu → neu anmelden, alles frisch geladen)
set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SYSTEM=0 RELOGIN=1
for arg in "$@"; do
    case $arg in
        --system) SYSTEM=1 ;;
        --no-relogin) RELOGIN=0 ;;
        -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
        *) printf 'Unbekannte Option: %s\n' "$arg" >&2; exit 1 ;;
    esac
done

# Hyprland-Kern: wird installiert, falls etwas fehlt (mit --system auch aktualisiert)
HYPR_PKGS=(hyprland hyprlock hypridle xdg-desktop-portal-hyprland)
HYPR_MISSING=()
for p in "${HYPR_PKGS[@]}"; do
    pacman -Qq "$p" >/dev/null 2>&1 || HYPR_MISSING+=("$p")
done
HYPR_STEP=0
if ((${#HYPR_MISSING[@]})); then HYPR_STEP=1; fi

TOTAL=$((4 + HYPR_STEP + SYSTEM * 2)) STEP_LABEL=update
# sudo nur, wenn pacman gebraucht wird → sonst keine Passwortabfrage
if ((HYPR_STEP == 0 && SYSTEM == 0)); then export ARCH_RICE_SUDO_LOOP=1; fi
# shellcheck source=scripts/links.sh
source "$REPO/scripts/links.sh"
# shellcheck source=scripts/lib.sh
source "$REPO/scripts/lib.sh"

printf '%s\n' "${B}Arch-rice${N} ${D}– Update${N}"

# ── 1. Rice von GitHub ────────────────────────────────────
step "Rice aktualisieren (git)"
cd "$REPO"
before=$(git rev-parse --short HEAD)
branch=$(git branch --show-current)
if [[ -n $(git status --porcelain --untracked-files=no) ]]; then
    warn "Lokale Änderungen im Repo – werden vorübergehend beiseitegelegt (git stash)"
    git stash push -q -m "arch-rice update $(date +%F_%T)"
    info "Zurückholen mit: git stash pop"
fi
# Automatisch erzeugte Standard-Config von Hyprland würde den Pull blockieren
if ! git ls-files --error-unmatch hypr/hyprland.lua >/dev/null 2>&1 && [[ -f hypr/hyprland.lua ]]; then
    mv hypr/hyprland.lua "hypr/hyprland.lua.auto-$(date +%s)"
fi
git fetch -q origin
# Alter, bereits gemergter Feature-Branch → auf main wechseln; sonst den aktuellen Branch aktualisieren
if [[ $branch != main ]] && git merge-base --is-ancestor HEAD origin/main; then
    info "'$branch' ist bereits in main enthalten – wechsle auf main"
    git checkout -q main
    branch=main
fi
if git rev-parse -q --verify "origin/$branch" >/dev/null; then
    git pull -q --ff-only origin "$branch" || die "git pull fehlgeschlagen (lokale Commits?). Details: git status"
else
    warn "Branch '$branch' gibt es auf GitHub nicht – bleibe auf dem lokalen Stand"
fi
after=$(git rev-parse --short HEAD)
if [[ $before == "$after" ]]; then ok "bereits aktuell ($after)"
else ok "$before → $after"; git --no-pager log --oneline "$before..$after" | sed 's/^/    /' | head -15; fi

# ── Hyprland installieren / aktualisieren ─────────────────
if ((HYPR_STEP)); then
    step "Hyprland installieren"
    info "fehlt: ${HYPR_MISSING[*]}"
    install_pkgs "${HYPR_MISSING[@]}"
    if pacman -Qq hyprland >/dev/null 2>&1; then
        ok "$(Hyprland --version 2>/dev/null | head -n1 || echo 'Hyprland installiert')"
    else
        warn "Hyprland ist nicht installiert – Details im Log"; FAILED+=("hyprland")
    fi
fi

# ── 2. Links & generierte Dateien ─────────────────────────
step "Config-Links prüfen"
missing=0
for entry in "${LINKS[@]}"; do
    src="$REPO/${entry%%|*}"; src="${src%/.}"
    dst="$HOME/${entry#*|}"
    if [[ -L $dst && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then continue; fi
    if [[ ! -e $dst && ! -L $dst ]]; then
        mkdir -p "$(dirname "$dst")"; ln -s "$src" "$dst"; ok "neu verlinkt: ~/${entry#*|}"
    else
        warn "$dst ist kein Link auf das Repo – ./install.sh sichert und verlinkt es"; missing=1
    fi
done
for entry in "${GENERATED_LINKS[@]}"; do ln -sfn "$HOME/${entry#*|}" "$REPO/${entry%%|*}"; done
for entry in "${CACHE_LINKS[@]}"; do
    dst="$HOME/${entry#*|}"
    [[ -e $dst || -L $dst ]] || { mkdir -p "$(dirname "$dst")"; ln -s "$HOME/${entry%%|*}" "$dst"; }
done
"$REPO/scripts/hypr-version.sh" || true
"$REPO/scripts/launchers.sh"
rice_prompt
((missing)) || ok "alle Links in Ordnung"

# ── 3. Farben, Login-Screen, Zeiger ───────────────────────
step "Farben & Login-Screen angleichen"
theme=$("$REPO/scripts/theme.sh" current 2>/dev/null || echo lofi)
if [[ -f $HOME/.cache/rice/theme ]]; then
    "$REPO/scripts/theme.sh" set "$theme" >/dev/null 2>&1 || warn "Theme $theme konnte nicht gesetzt werden"
else
    "$REPO/scripts/wallpaper.sh" colors >/dev/null 2>&1 || warn "Farben konnten nicht erzeugt werden"
fi
"$REPO/scripts/sddm-sync.sh" >/dev/null 2>&1 || true
ok "Theme: $theme"

# ── 4. Laufende Sitzung neu laden ─────────────────────────
step "Hyprland, Waybar, mako neu laden"
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    if hyprctl reload >/dev/null 2>&1; then ok "Hyprland-Config neu geladen"; else warn "hyprctl reload fehlgeschlagen"; fi
    pkill -x waybar 2>/dev/null || true
    (waybar >/dev/null 2>&1 &)
    ok "Waybar neu gestartet"
    if pgrep -x mako >/dev/null; then makoctl reload 2>/dev/null || true; fi
    errs=$(hyprctl configerrors 2>/dev/null | grep -v '^$' || true)
    if [[ -n $errs && $errs != *"no errors"* ]]; then warn "Hyprland meldet Config-Fehler:"; printf '%s\n' "$errs" | sed 's/^/    /'; fi
else
    info "Nicht in Hyprland – Änderungen greifen beim nächsten Login"
fi

# ── 5./6. System (optional) ───────────────────────────────
if ((SYSTEM)); then
    step "System aktualisieren (pacman -Syu + AUR)"
    if $SUDO pacman -Syu --noconfirm; then ok "System aktuell ($DISTRO)"
    else warn "pacman -Syu mit Fehlern"; FAILED+=("pacman -Syu (Details: $LOG)"); fi
    if [[ -n $AUR_HELPER ]]; then
        if "$AUR_HELPER" -Sua --noconfirm; then ok "AUR-Pakete aktuell (${AUR_HELPER##*/})"
        else warn "AUR-Update mit Fehlern"; FAILED+=("AUR-Update"); fi
    fi
    if command -v pacdiff >/dev/null && [[ -n $(pacdiff -o 2>/dev/null) ]]; then
        info "Neue Konfig-Dateien (.pacnew) prüfen: sudo pacdiff"
    fi
    Hyprland --version 2>/dev/null | head -n1 | sed 's/^/  · /' || true
    "$REPO/scripts/hypr-version.sh" || true

    step "Flatpaks (Steam, Spotify, Minecraft, OBS …)"
    if command -v flatpak >/dev/null; then
        if flatpak update --user -y --noninteractive >>"$LOG" 2>&1; then ok "Flatpaks aktuell"; else warn "flatpak update mit Fehlern"; fi
        # Spotify-Updates entfernen Spicetify → neu anwenden
        if command -v spicetify >/dev/null || [[ -x $HOME/.local/bin/spicetify ]]; then
            if "$REPO/scripts/apps.sh" spicetify >>"$LOG" 2>&1; then ok "Spicetify neu angewendet"; else warn "Spicetify: ./scripts/apps.sh spicetify"; fi
        fi
    else
        info "flatpak nicht installiert"
    fi
    info "Nach Kernel-/Hyprland-Updates neu starten: sudo reboot"
fi

print_problems
printf '\n%sUpdate fertig.%s Log: %s\n' "$G$B" "$N" "$LOG"

# ── Zurück zum Login-Screen (SDDM), damit alles frisch geladen wird ──
if ((RELOGIN)) && pgrep -x sddm >/dev/null; then
    # sudo vorher abfragen – danach läuft der Neustart losgelöst von dieser Sitzung
    # (sonst beendet das Stoppen von SDDM auch dieses Terminal, bevor SDDM wieder startet)
    if $SUDO -v; then
        printf '\n%sLogin-Screen startet in 5 s neu%s – offene Programme werden geschlossen. Abbrechen: Strg+C\n' "$Y$B" "$N"
        for i in 5 4 3 2 1; do printf '  %s …\r' "$i"; sleep 1; done
        printf '\n'
        dm=$(svc_name display-manager)
        case $INIT in
            runit)   cmd="sv restart $dm" ;;
            systemd) cmd="systemctl restart $dm" ;;
            openrc)  cmd="rc-service $dm restart" ;;
            dinit)   cmd="dinitctl restart $dm" ;;
            *)       cmd="pkill -x sddm" ;;
        esac
        $SUDO setsid -f sh -c "sleep 1; $cmd" </dev/null >/var/tmp/arch-rice-relogin.log 2>&1 || svc_restart display-manager
    else
        warn "sudo abgelehnt – Login-Screen nicht neu gestartet (später: Ab- und wieder anmelden)"
    fi
elif ((RELOGIN)); then
    info "Kein Login-Screen aktiv (SDDM) – einfach ab- und wieder anmelden"
fi
