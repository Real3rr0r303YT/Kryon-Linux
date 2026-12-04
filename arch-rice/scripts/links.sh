# shellcheck shell=bash disable=SC2034  # Variablen werden von install.sh/uninstall.sh genutzt
# Gemeinsame Definitionen für install.sh / uninstall.sh
# Format: "Quelle im Repo|Ziel relativ zu \$HOME"
LINKS=(
    "hypr|.config/hypr"
    "waybar|.config/waybar"
    "kitty|.config/kitty"
    "rofi|.config/rofi"
    "wal/templates|.config/wal/templates"
    "fastfetch|.config/fastfetch"
    "gtk/gtk-3.0/settings.ini|.config/gtk-3.0/settings.ini"
    "gtk/gtk-4.0/settings.ini|.config/gtk-4.0/settings.ini"
    ".|.local/share/arch-rice"
)
# Frühere Versionen des Rice (werden bei install/uninstall aufgeräumt)
LEGACY_LINKS=( ".config/wofi" ".config/mako" ".config/nwg-dock-hyprland" )
# Im Repo angelegte Links auf generierte Farben (gitignored)
GENERATED_LINKS=(
    "waybar/colors.css|.cache/wal/colors-waybar.css"
    "kitty/colors-wal.conf|.cache/wal/colors-kitty.conf"
)
# Links auf generierte Dateien im Cache: "Ziel unter \$HOME|Link relativ zu \$HOME"
CACHE_LINKS=(
    ".cache/wal/gtk-colors.css|.config/gtk-3.0/gtk.css"
    ".cache/wal/gtk-colors.css|.config/gtk-4.0/gtk.css"
)
# Flatpaks für .exe-Spiele / Proton
PROTON_FLATPAKS=(
    com.valvesoftware.Steam.CompatibilityTool.Proton-GE
    net.davidotek.pupgui2
    com.usebottles.bottles
)
WALLPAPER_DIR="$HOME/Pictures/wallpapers"
BACKUP_ROOT="$HOME/.config-backup/arch-rice"
PROFILE_BEGIN="# >>> arch-rice >>>"
PROFILE_END="# <<< arch-rice <<<"
# Hyprland-Autostart auf TTY1 (entfällt, wenn der Login-Screen eingerichtet ist)
PROFILE_SNIPPET="$PROFILE_BEGIN
if [ -z \"\${WAYLAND_DISPLAY:-}\" ] && [ \"\$(tty)\" = \"/dev/tty1\" ]; then
    if command -v start-hyprland >/dev/null 2>&1; then exec dbus-run-session start-hyprland
    else exec dbus-run-session Hyprland; fi
fi
$PROFILE_END"
# Login-Screen (SDDM): Zustand + Backups (root-Dateien)
LOGIN_STATE=/var/lib/arch-rice
LOGIN_MARKER=$LOGIN_STATE/login-screen
# Zusätzliche (dynamische) Links, z. B. Firefox-Profil – relativ zu $HOME
EXTRA_LINKS_FILE="$HOME/.local/state/arch-rice/extra-links"
FASTFETCH_BEGIN="# >>> arch-rice fastfetch >>>"
FASTFETCH_END="# <<< arch-rice fastfetch <<<"
