# shellcheck shell=bash
# Arch-rice – gemeinsame Helfer für install.sh und die Skripte in scripts/
# Läuft auf Arch Linux und Arch-Ablegern (Kryon Linux, Artix, EndeavourOS, CachyOS …).
# Init-System: runit, systemd, OpenRC, dinit oder s6 (wird erkannt).
# Vor dem Einbinden optional setzen: TOTAL, STEP_LABEL, DRY_RUN (0/1)
# Copyright (C) 2026 3rr0r303YT – GPL-3.0-or-later

DRY_RUN=${DRY_RUN:-0}
TOTAL=${TOTAL:-1}; STEP=0; CURRENT="Start"; STEP_LABEL=${STEP_LABEL:-}

# ── Ausgabe & Log ──────────────────────────────────────────
if [[ -t 1 || ${ARCH_RICE_COLOR:-0} == 1 ]]; then
    B=$'\e[1m'; D=$'\e[2m'; R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; C=$'\e[36m'; N=$'\e[0m'
    export ARCH_RICE_COLOR=1
else
    B=; D=; R=; G=; Y=; C=; N=
fi
LOG_DIR="$HOME/.cache/arch-rice"
LOG="$LOG_DIR/install.log"
if [[ -z ${ARCH_RICE_LOGGING:-} ]]; then
    mkdir -p "$LOG_DIR"
    printf '\n===== %s  %s =====\n' "$(date '+%F %T')" "$(basename "$0")" >> "$LOG"
    exec > >(tee -a "$LOG") 2>&1
    export ARCH_RICE_LOGGING=1
fi

step() { STEP=$((STEP + 1)); CURRENT="$*"; printf '\n%s[%s%d/%d]%s %s%s%s\n' "$C$B" "${STEP_LABEL:+$STEP_LABEL }" "$STEP" "$TOTAL" "$N" "$B" "$*" "$N"; }
info() { printf '  %s•%s %s\n' "$D" "$N" "$*"; }
ok()   { printf '  %s✔%s %s\n' "$G" "$N" "$*"; }
warn() { printf '  %s!%s %s\n' "$Y" "$N" "$*"; }
die()  { printf '\n%s✘ Fehler:%s %s\n  Log: %s\n' "$R$B" "$N" "$*" "$LOG" >&2; exit 1; }
# shellcheck disable=SC2154  # rc wird im Trap selbst gesetzt
trap 'rc=$?; printf "\n%s✘ Abbruch in Schritt %d (%s), Befehl: %s (Exit %d)%s\n  Log: %s\n" "$R$B" "$STEP" "$CURRENT" "$BASH_COMMAND" "$rc" "$N" "$LOG" >&2; exit $rc' ERR

# ── Vorprüfung ─────────────────────────────────────────────
command -v pacman >/dev/null || die "Dieses Skript läuft nur auf Arch Linux und Arch-basierten Systemen (pacman fehlt)."
[[ $EUID -ne 0 ]] || die "Bitte als normaler Benutzer starten (nicht als root) – sudo wird bei Bedarf genutzt."
if command -v sudo >/dev/null; then SUDO=sudo
elif command -v doas >/dev/null; then SUDO=doas
else die "Weder sudo noch doas gefunden. Als root: pacman -S sudo und den Benutzer zur Gruppe wheel hinzufügen."
fi
if [[ $DRY_RUN -eq 0 && $SUDO == sudo && -z ${ARCH_RICE_SUDO_LOOP:-} ]]; then
    sudo -v || die "sudo-Authentifizierung fehlgeschlagen."
    ( while kill -0 $$ 2>/dev/null; do sudo -n true; sleep 50; done ) 2>/dev/null &
    export ARCH_RICE_SUDO_LOOP=1
fi
export PATH="$HOME/.local/bin:$PATH"

# Distribution (nur für Texte)
DISTRO=$(. /etc/os-release 2>/dev/null; echo "${NAME:-Arch Linux}")

# ── Init-System ────────────────────────────────────────────
detect_init() {
    if [[ -d /run/systemd/system ]]; then echo systemd
    elif [[ -d /run/runit ]] || [[ -d /etc/runit/sv && $(readlink -f /sbin/init 2>/dev/null) == *runit* ]]; then echo runit
    elif command -v openrc >/dev/null || command -v rc-service >/dev/null; then echo openrc
    elif command -v dinitctl >/dev/null; then echo dinit
    elif command -v s6-rc >/dev/null; then echo s6
    elif [[ -d /etc/runit/sv ]]; then echo runit
    else echo systemd
    fi
}
INIT=${INIT:-$(detect_init)}
RUNIT_DIR=/run/runit/service; [[ -d $RUNIT_DIR ]] || RUNIT_DIR=/var/service

# Gleiche Dienste heißen je nach Init-System anders
svc_name() {
    case "$INIT:$1" in
        runit:bluetooth|dinit:bluetooth|s6:bluetooth) echo bluetoothd ;;
        systemd:clamd)       echo clamav-daemon ;;
        systemd:freshclam)   echo clamav-freshclam ;;
        systemd:clamonacc)   echo clamav-clamonacc ;;
        systemd:display-manager|*:display-manager) echo sddm ;;
        systemd:libvirtd)    echo libvirtd ;;
        *) echo "$1" ;;
    esac
}
svc_exists() {
    local n; n=$(svc_name "$1")
    case $INIT in
        runit)   [[ -d /etc/runit/sv/$n ]] ;;
        systemd) systemctl list-unit-files "$n.service" >/dev/null 2>&1 && systemctl cat "$n.service" >/dev/null 2>&1 ;;
        openrc)  [[ -x /etc/init.d/$n ]] ;;
        dinit)   [[ -f /etc/dinit.d/$n ]] ;;
        s6)      [[ -d /etc/s6/sv/$n ]] ;;
    esac
}
svc_enabled() {
    local n; n=$(svc_name "$1")
    case $INIT in
        runit)   [[ -e $RUNIT_DIR/$n ]] ;;
        systemd) systemctl is-enabled --quiet "$n" 2>/dev/null ;;
        openrc)  rc-update show default 2>/dev/null | grep -qw "$n" ;;
        dinit)   [[ -e /etc/dinit.d/boot.d/$n ]] ;;
        s6)      s6-rc-db list all 2>/dev/null | grep -qx "$n" ;;
    esac
}
svc_enable() { # svc_enable <dienst> [--no-start] – aktivieren und (sofern möglich) starten
    local n now=1; n=$(svc_name "$1"); [[ ${2:-} == --no-start ]] && now=0
    [[ $DRY_RUN -eq 1 ]] && { info "würde Dienst aktivieren: $n ($INIT)"; return 0; }
    svc_exists "$1" || { warn "Dienst $n ($INIT) nicht vorhanden"; return 1; }
    svc_enabled "$1" && { $SUDO true; return 0; }
    case $INIT in
        runit)   $SUDO ln -sf "/etc/runit/sv/$n" "$RUNIT_DIR/" ;;
        systemd) if ((now)); then $SUDO systemctl enable --now "$n"; else $SUDO systemctl enable "$n"; fi ;;
        openrc)  $SUDO rc-update add "$n" default && { ((!now)) || $SUDO rc-service "$n" start; } ;;
        dinit)   $SUDO dinitctl enable "$n" ;;
        s6)      $SUDO s6-service add default "$n" && $SUDO s6-db-reload ;;
    esac >>"$LOG" 2>&1 && info "Dienst aktiviert: $n ($INIT)"
}
svc_disable() {
    local n; n=$(svc_name "$1")
    [[ $DRY_RUN -eq 1 ]] && { info "würde Dienst deaktivieren: $n"; return 0; }
    case $INIT in
        runit)   $SUDO rm -f "$RUNIT_DIR/$n" ;;
        systemd) $SUDO systemctl disable --now "$n" ;;
        openrc)  $SUDO rc-service "$n" stop; $SUDO rc-update del "$n" default ;;
        dinit)   $SUDO dinitctl disable "$n" ;;
        s6)      $SUDO s6-service delete default "$n" && $SUDO s6-db-reload ;;
    esac >>"$LOG" 2>&1 || true
}
svc_restart() {
    local n; n=$(svc_name "$1")
    case $INIT in
        runit)   $SUDO sv restart "$n" ;;
        systemd) $SUDO systemctl restart "$n" ;;
        openrc)  $SUDO rc-service "$n" restart ;;
        dinit)   $SUDO dinitctl restart "$n" ;;
        s6)      $SUDO s6-svc -r "/run/service/$n" ;;
    esac >>"$LOG" 2>&1
}
svc_stop() {
    local n; n=$(svc_name "$1")
    case $INIT in
        runit)   $SUDO sv down "$n" ;;
        systemd) $SUDO systemctl stop "$n" ;;
        openrc)  $SUDO rc-service "$n" stop ;;
        dinit)   $SUDO dinitctl stop "$n" ;;
        s6)      $SUDO s6-svc -d "/run/service/$n" ;;
    esac >>"$LOG" 2>&1 || true
}

# ── Pakete (pacman + AUR) ──────────────────────────────────
SKIPPED=()   # nicht verfügbar
FAILED=()    # Installation fehlgeschlagen
PLAN_NEW=()  # Dry-Run: würde installiert
PLAN_HAVE=() # Dry-Run: bereits installiert
PACMAN_SYNCED=0
AUR_HELPER=$(command -v paru || command -v yay || true)

installed() { pacman -Qq "$1" >/dev/null 2>&1 || pacman -Qqs "^$1\$" >/dev/null 2>&1; }
in_repos()  { pacman -Si "$1" >/dev/null 2>&1 || pacman -Sqg "$1" >/dev/null 2>&1; }
in_aur()    { curl -fsS --max-time 15 "https://aur.archlinux.org/rpc/v5/info?arg%5B%5D=$1" 2>/dev/null | grep -q '"resultcount":1'; }
pkg_exists() { in_repos "$1" || in_aur "$1"; }

resolve_spec() { # "<paket>[|alternative…]" → erstes installierte oder verfügbare Paket
    local a
    for a in ${1//|/ }; do installed "$a" && { echo "$a"; return 0; }; done
    for a in ${1//|/ }; do in_repos "$a" && { echo "$a"; return 0; }; done
    for a in ${1//|/ }; do in_aur "$a" && { echo "$a"; return 0; }; done
    return 1
}

# Artix & Co.: zu einem Dienst gehört ein Paket <name>-<init> (z. B. bluez-runit)
init_pkg() { [[ $INIT != systemd ]] && in_repos "$1-$INIT" && echo "$1-$INIT"; }

ensure_aur_helper() { # paru aus dem AUR bauen, falls weder paru noch yay da ist
    [[ -n $AUR_HELPER ]] && return 0
    [[ $DRY_RUN -eq 1 ]] && { info "würde paru (AUR-Helfer) installieren"; return 0; }
    info "installiere AUR-Helfer paru …"
    $SUDO pacman -S --needed --noconfirm base-devel git >>"$LOG" 2>&1 || return 1
    local tmp; tmp=$(mktemp -d)
    if git clone -q https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin" >>"$LOG" 2>&1 &&
        (cd "$tmp/paru-bin" && makepkg -si --noconfirm --needed) >>"$LOG" 2>&1; then
        AUR_HELPER=$(command -v paru); ok "paru installiert"
    else
        warn "paru konnte nicht gebaut werden – AUR-Pakete werden übersprungen"
    fi
    rm -rf "$tmp"
    [[ -n $AUR_HELPER ]]
}

# install_pkgs [--optional] "<paket>[|alternative…]" …
#   Repo-Pakete mit pacman, AUR-Pakete mit paru/yay. Nicht verfügbare werden gemeldet und übersprungen.
#   Auf Artix (runit/OpenRC/dinit/s6) kommen die passenden Dienst-Pakete (z. B. bluez-runit) automatisch dazu.
install_pkgs() {
    local sfx="" spec a repo=() aur=() p
    if [[ ${1:-} == --optional ]]; then sfx=" (optional)"; shift; fi
    for spec in "$@"; do
        if a=$(resolve_spec "$spec"); then
            if installed "$a"; then PLAN_HAVE+=("$a"); continue; fi
            PLAN_NEW+=("$a")
            if in_repos "$a"; then repo+=("$a"); else aur+=("$a"); fi
            if p=$(init_pkg "$a") && ! installed "$p"; then repo+=("$p"); fi
        else
            warn "nicht verfügbar, übersprungen: ${spec//|/ oder }"
            SKIPPED+=("${spec//|/ oder }$sfx")
        fi
    done
    ((${#repo[@]} + ${#aur[@]})) || return 0
    if [[ $DRY_RUN -eq 1 ]]; then
        ((${#repo[@]})) && info "würde installieren (pacman): ${repo[*]}"
        ((${#aur[@]}))  && info "würde installieren (AUR): ${aur[*]}"
        return 0
    fi

    if ((${#repo[@]})); then
        local sync=-S; ((PACMAN_SYNCED)) || sync=-Syu
        if $SUDO pacman "$sync" --needed --noconfirm "${repo[@]}"; then PACMAN_SYNCED=1
        else
            PACMAN_SYNCED=1
            warn "Sammel-Installation mit Fehlern – installiere einzeln"
            for a in "${repo[@]}"; do
                installed "$a" && continue
                $SUDO pacman -S --needed --noconfirm "$a" >>"$LOG" 2>&1 || true
            done
        fi
    fi
    if ((${#aur[@]})); then
        if ensure_aur_helper; then
            "$AUR_HELPER" -S --needed --noconfirm --skipreview "${aur[@]}" 2>/dev/null ||
                "$AUR_HELPER" -S --needed --noconfirm "${aur[@]}" || warn "AUR-Installation mit Fehlern"
        fi
    fi
    for a in "${repo[@]}" "${aur[@]}"; do
        if installed "$a"; then ok "$a"; else warn "fehlgeschlagen: $a"; FAILED+=("$a$sfx"); fi
    done
    return 0
}

write_root() { # write_root <datei>  (Inhalt von stdin, nur bei Änderung)
    local f=$1 tmp; tmp=$(mktemp)
    cat > "$tmp"
    if ! cmp -s "$tmp" "$f" 2>/dev/null; then
        if [[ $DRY_RUN -eq 1 ]]; then info "würde schreiben: $f"
        else
            $SUDO install -D -m 0644 "$tmp" "$f"
            info "geschrieben: $f"
        fi
    fi
    rm -f "$tmp"
}
add_line_root() { # add_line_root <datei> <zeile>  (idempotent)
    [[ -f $1 ]] && grep -qxF "$2" "$1" && return 0
    if [[ $DRY_RUN -eq 1 ]]; then info "würde eintragen: $2 → $1"; return 0; fi
    $SUDO mkdir -p "$(dirname "$1")"
    echo "$2" | $SUDO tee -a "$1" >/dev/null
    info "+ $2 → $(basename "$1")"
}

bashrc_block() { # bashrc_block <name> <inhalt>  – Block mit Markern in ~/.bashrc (ersetzt alten)
    local begin="# >>> arch-rice $1 >>>" end="# <<< arch-rice $1 <<<" f="$HOME/.bashrc"
    touch "$f"
    if grep -qF "$begin" "$f"; then sed -i "/$begin/,/$end/d" "$f"; fi
    printf '%s\n%s\n%s\n' "$begin" "$2" "$end" >> "$f"
}

# Kurzer Prompt: nur Benutzername + Ordner (ohne den langen Rechnernamen)
rice_prompt() {
    bashrc_block prompt "PS1='\[\e[1;32m\]\u\[\e[0m\] \[\e[1;34m\]\w\[\e[0m\] \\\$ '"
}

print_problems() { # Übersprungene und fehlgeschlagene Pakete auflisten
    local s
    if ((${#SKIPPED[@]})); then
        printf '\n%sÜbersprungen (nicht verfügbar):%s\n' "$Y$B" "$N"
        for s in "${SKIPPED[@]}"; do printf '  %s!%s %s\n' "$Y" "$N" "$s"; done
    fi
    if ((${#FAILED[@]})); then
        printf '\n%sFehlgeschlagen:%s\n' "$R$B" "$N"
        for s in "${FAILED[@]}"; do printf '  %s✘%s %s\n' "$R" "$N" "$s"; done
        printf '  %sDetails im Log: %s%s\n' "$D" "$LOG" "$N"
    fi
    return 0
}
