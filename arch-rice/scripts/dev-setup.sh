#!/usr/bin/env bash
# Arch-rice – Entwickler-Setup (VS Code, Claude Code, Python, Dev-Tools)
# Copyright (C) 2026 3rr0r303YT – GPL-3.0-or-later
# Aufruf: ./scripts/dev-setup.sh   oder   ./install.sh --dev
set -Eeuo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TOTAL=7 STEP_LABEL=dev
# shellcheck source=scripts/lib.sh
source "$REPO/scripts/lib.sh"

printf '%s\n' "${B}Arch-rice${N} ${D}– Entwickler-Setup für $(id -un)${N}"

# ── 1. Dev-Tools ───────────────────────────────────────────
step "Dev-Tools"
install_pkgs git github-cli curl wget nodejs npm gcc clang cmake make ripgrep fd jq htop btop neovim
ok "Dev-Tools installiert"

# ── 2. Python ──────────────────────────────────────────────
step "Python, pip, pipx, venv"
install_pkgs python python-pip python-pipx
"$REPO/scripts/ensure-pipx.sh" || warn "pipx konnte nicht eingerichtet werden"
command -v python3 >/dev/null || die "python3 nicht gefunden."
if python3 -m venv --help >/dev/null 2>&1; then ok "venv verfügbar ($(python3 --version))"
else warn "python3 -m venv nicht nutzbar"; fi
if command -v pipx >/dev/null; then
    pipx ensurepath >/dev/null 2>&1 || true
    ok "pipx ensurepath"
fi

# ── 3. Claude Code ─────────────────────────────────────────
step "Claude Code (nativer Installer)"
"$REPO/scripts/install-claude-code.sh" || die "Claude Code konnte nicht installiert werden (Details oben)."
hash -r
ok "claude $(claude --version 2>/dev/null)"

# ── 4. VS Code ─────────────────────────────────────────────
step "VS Code"
ensure_aur_helper || true
install_pkgs "visual-studio-code-bin|code"
command -v code >/dev/null || die "VS Code (code) nicht verfügbar – visual-studio-code-bin konnte nicht installiert werden."
ok "VS Code $(code --version 2>/dev/null | sed -n 1p)"

# ── 5. Extensions ──────────────────────────────────────────
step "VS-Code-Extensions"
EXTS=(
    anthropic.claude-code
    ms-python.python
    ms-python.vscode-pylance
    eamodio.gitlens
    usernamehw.errorlens
    github.github-vscode-theme
)
have=$(code --list-extensions 2>/dev/null | tr '[:upper:]' '[:lower:]')
for e in "${EXTS[@]}"; do
    if grep -qxF "${e,,}" <<<"$have"; then ok "$e"
    elif code --install-extension "$e" --force >/dev/null 2>&1; then ok "$e installiert"
    else warn "Extension fehlgeschlagen: $e"; FAILED+=("VS-Code-Extension $e"); fi
done

# ── 7. VS-Code-Config ──────────────────────────────────────
step "VS Code: settings.json & Wayland-Flags"
VS_USER="$HOME/.config/Code/User"; mkdir -p "$VS_USER"
SET="$VS_USER/settings.json"
if [[ -f $SET ]] && grep -qF '"// arch-rice"' "$SET"; then
    ok "settings.json vorhanden (Rice-Version, wird nicht überschrieben)"
else
    if [[ -e $SET ]]; then
        cp "$SET" "$SET.bak-$(date +%Y-%m-%d_%H-%M-%S)"; info "Backup: $SET.bak-…"
    fi
    cp "$REPO/vscode/settings.json" "$SET"
    ok "settings.json im Rice-Look angelegt"
fi
for f in code-flags.conf electron-flags.conf; do
    if ! cmp -s "$REPO/vscode/code-flags.conf" "$HOME/.config/$f"; then
        [[ -e $HOME/.config/$f ]] && cp "$HOME/.config/$f" "$HOME/.config/$f.bak-$(date +%Y-%m-%d_%H-%M-%S)"
        cp "$REPO/vscode/code-flags.conf" "$HOME/.config/$f"
    fi
done
ok "$HOME/.config/code-flags.conf (--ozone-platform=wayland)"

# ── 8. Git ─────────────────────────────────────────────────
step "Git-Basis-Konfiguration"
gname=$(git config --global user.name || true)
gmail=$(git config --global user.email || true)
if [[ -z $gname || -z $gmail ]]; then
    if [[ -t 0 ]]; then
        if [[ -z $gname ]]; then read -r -p "  Git-Name: " gname || true; fi
        if [[ -n $gname ]]; then git config --global user.name "$gname"; fi
        if [[ -z $gmail ]]; then read -r -p "  Git-E-Mail: " gmail || true; fi
        if [[ -n $gmail ]]; then git config --global user.email "$gmail"; fi
    else
        warn "Kein Terminal – später setzen: git config --global user.name/user.email"
    fi
fi
git config --global init.defaultBranch >/dev/null || git config --global init.defaultBranch main
git config --global pull.rebase >/dev/null || git config --global pull.rebase false
git config --global core.editor >/dev/null || git config --global core.editor nvim
ok "git: ${gname:-<kein Name>} <${gmail:-keine Mail}>"

# ── Übersicht ──────────────────────────────────────────────
ver() { # ver <label> <befehl…>
    local v
    if v=$("${@:2}" 2>/dev/null) && v=${v%%$'\n'*} && [[ -n $v ]]; then
        printf '  %s✔%s %-10s %s\n' "$G" "$N" "$1" "$v"
    else
        printf '  %s–%s %-10s %snicht installiert%s\n' "$Y" "$N" "$1" "$D" "$N"
    fi
}
printf '\n%s╭─ Installierte Versionen ──────────────────────╮%s\n' "$B" "$N"
ver "VS Code"  code --version
ver "Claude"   claude --version
ver "Python"   python3 --version
ver "pip"      python3 -m pip --version
ver "pipx"     pipx --version
ver "git"      git --version
ver "gh"       gh --version
ver "node"     node --version
ver "npm"      npm --version
ver "gcc"      gcc --version
ver "clang"    clang --version
ver "cmake"    cmake --version
ver "make"     make --version
ver "ripgrep"  rg --version
ver "fd"       fd --version
ver "jq"       jq --version
ver "htop"     htop --version
ver "btop"     btop --version
ver "neovim"   nvim --version
ver "curl"     curl --version
ver "wget"     wget --version
printf '%s╰───────────────────────────────────────────────╯%s\n' "$B" "$N"
print_problems
printf '\n%sNeues Terminal öffnen (oder: source ~/.bashrc), damit PATH greift.%s\n\n' "$D" "$N"
exit 0
