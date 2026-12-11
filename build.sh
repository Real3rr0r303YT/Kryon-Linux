#!/usr/bin/env bash
# Kryon Linux ISO build: Artix (OpenRC) + Hyprland (arch-rice) + Calamares.
# Run as root inside an x86_64 Artix Linux system (bare metal, VM or WSL 2).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="${OUT_DIR:-$REPO_DIR/out}"
WORKSPACE="/root/artools-workspace"
RICE_SRC="$WORKSPACE/arch-rice"
PROFILES="$WORKSPACE/iso-profiles"
PROFILE="$PROFILES/kryon"
AUR_REPO="/var/lib/kryon/repo"
AUR_BUILD="/var/lib/kryon/aur"
BUILD_USER="kryonbuild"

msg() { printf '\n\033[1;36m==> %s\033[0m\n' "$*"; }
die() { printf '\033[1;31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "Run as root: sudo $0"
[[ -f /etc/artix-release ]] || grep -qi artix /etc/os-release || die "This must run on Artix Linux."

# ---------------------------------------------------------------------------
msg "Installing build tools"
if [[ ! -d /etc/pacman.d/gnupg ]]; then
    pacman-key --init
    pacman-key --populate artix
fi
pacman -Syu --needed --noconfirm base-devel git artools-iso iso-profiles go-yq imagemagick sudo grub python-pillow ttf-unifont

# ---------------------------------------------------------------------------
msg "Building AUR packages into a local repository"
id "$BUILD_USER" &>/dev/null || useradd -m "$BUILD_USER"
echo "$BUILD_USER ALL=(ALL) NOPASSWD: /usr/bin/pacman" > /etc/sudoers.d/90-kryonbuild
chmod 440 /etc/sudoers.d/90-kryonbuild
mkdir -p "$AUR_REPO" "$AUR_BUILD"
chown "$BUILD_USER:" "$AUR_BUILD"
while read -r pkg; do
    [[ -z $pkg || $pkg == \#* ]] && continue
    if compgen -G "$AUR_REPO/$pkg-[0-9]*.pkg.tar.*" >/dev/null; then
        echo "  $pkg: already built"; continue
    fi
    echo "  $pkg"
    rm -rf "${AUR_BUILD:?}/$pkg"
    sudo -u "$BUILD_USER" git clone -q "https://aur.archlinux.org/$pkg.git" "$AUR_BUILD/$pkg"
    # Signed sources (e.g. Mullvad): fetch the keys the PKGBUILD trusts, keep the signature check on
    for key in $(awk -F' = ' '$1 ~ /validpgpkeys/ { print $2 }' "$AUR_BUILD/$pkg/.SRCINFO"); do
        sudo -u "$BUILD_USER" gpg --batch --keyserver hkps://keyserver.ubuntu.com --recv-keys "$key" ||
            sudo -u "$BUILD_USER" gpg --batch --keyserver hkps://keys.openpgp.org --recv-keys "$key"
    done
    (cd "$AUR_BUILD/$pkg" && sudo -u "$BUILD_USER" makepkg -s --noconfirm --needed -f)
    cp "$AUR_BUILD/$pkg"/*.pkg.tar.zst "$AUR_REPO/"
done < "$REPO_DIR/aur/packages.txt"
rm -f "$AUR_REPO"/kryon.db* "$AUR_REPO"/kryon.files*
repo-add -q "$AUR_REPO/kryon.db.tar.gz" "$AUR_REPO"/*.pkg.tar.zst

# pacman config for buildiso: Artix repos + local [kryon] repo
mkdir -p /root/.config/artools/pacman.conf.d
sed "/^\[system\]/i [kryon]\nSigLevel = Optional TrustAll\nServer = file://$AUR_REPO\n" \
    /usr/share/artools/pacman.conf.d/iso-x86_64.conf > /root/.config/artools/pacman.conf.d/iso-x86_64.conf

# ---------------------------------------------------------------------------
msg "Assembling the kryon profile"
mkdir -p "$WORKSPACE"
rm -rf "$PROFILES"
# Keep symlinks as they are: the packaged profiles contain some dangling ones
if [[ -d /usr/share/artools/iso-profiles/common ]]; then
    cp -a /usr/share/artools/iso-profiles "$PROFILES"
else
    git clone -q --depth 1 https://gitea.artixlinux.org/artix/iso-profiles.git "$PROFILES"
fi
COMMON="$PROFILES/common"
mkdir -p "$PROFILE/root-overlay" "$PROFILE/live-overlay"
cp "$REPO_DIR/profile/profile.yaml" "$PROFILE/profile.yaml"

# Copy our overlays with clean Linux permissions (the repo may live on a Windows drive)
rm -rf "$RICE_SRC"; cp -r "$REPO_DIR/arch-rice" "$RICE_SRC"
KRYON_SRC="$WORKSPACE/kryon-src"
rm -rf "$KRYON_SRC"; mkdir -p "$KRYON_SRC"
cp -r "$REPO_DIR/profile/root-overlay" "$REPO_DIR/profile/live-overlay" "$KRYON_SRC/"
find "$KRYON_SRC" -type d -exec chmod 755 {} +
find "$KRYON_SRC" -type f -exec chmod 644 {} +
chmod 755 "$KRYON_SRC"/root-overlay/usr/local/bin/* "$KRYON_SRC"/root-overlay/etc/init.d/* "$KRYON_SRC"/root-overlay/etc/grub.d/*
chmod 750 "$KRYON_SRC"/live-overlay/etc/sudoers.d
chmod 440 "$KRYON_SRC"/live-overlay/etc/sudoers.d/*

# root overlay = Artix common + Kryon (installed system and live system)
cp -rL "$COMMON/root-overlay/." "$PROFILE/root-overlay/"
cp -r "$KRYON_SRC/root-overlay/." "$PROFILE/root-overlay/"

# live overlay = Artix common live files + Kryon live files + Calamares
cp -rL "$COMMON/live-overlay/." "$PROFILE/live-overlay/"
cp -r "$KRYON_SRC/live-overlay/." "$PROFILE/live-overlay/"
CAL="$PROFILE/live-overlay/etc/calamares-offline"
[[ -d $CAL ]] || { rm -f "$CAL"; cp -rL "$COMMON/conf/calamares-offline" "$CAL"; }
cp "$REPO_DIR/profile/calamares/modules/"*.conf "$CAL/modules/"
sed -i 's/^branding:.*/branding: kryon/' "$CAL/settings.conf"
sed -i 's/^efiBootloaderId:.*/efiBootloaderId: "Kryon"/' "$CAL/modules/bootloader.conf"
# Dual boot: reuse small Windows EFI partitions, GPT, "Install alongside" preselected
yq -i ". * load(\"$REPO_DIR/profile/calamares/partition-overrides.yaml\")" "$CAL/modules/partition.conf"
# Keep the hardening kernel options from /etc/default/grub (grubcfg rewrites the cmdline)
cmdline=$(grep "^GRUB_CMDLINE_LINUX_DEFAULT=" "$REPO_DIR/profile/root-overlay/etc/default/grub" | cut -d\" -f2)
KP="$cmdline" yq -i ".kernel_params = (strenv(KP) | split(\" \")) | .defaults.GRUB_DEFAULT = \"0\"" "$CAL/modules/grubcfg.conf"
BRAND="$PROFILE/live-overlay/usr/share/calamares/branding/kryon"
mkdir -p "$BRAND"
cp "$REPO_DIR/profile/calamares/branding/kryon/"{branding.desc,show.qml} "$BRAND/"
magick -background none "$REPO_DIR/profile/calamares/branding/kryon/logo.svg" -resize 256x256 "$BRAND/logo.png" ||
    magick -size 256x256 xc:none -fill '#3b82f6' -draw 'circle 128,128 128,16' "$BRAND/logo.png"

# Plymouth: Kryon logo (same artwork as the installer) as the boot splash
magick -background none "$REPO_DIR/profile/calamares/branding/kryon/logo.svg" -resize 256x256 \
    "$PROFILE/root-overlay/usr/share/plymouth/themes/kryon/logo.png"

# ---------------------------------------------------------------------------
msg "Adding arch-rice (from $RICE_SRC)"
SKEL="$PROFILE/root-overlay/etc/skel"
RICE_DST="$SKEL/.local/share/arch-rice"
mkdir -p "$RICE_DST"
(cd "$RICE_SRC" && tar --exclude=.git --exclude=.github --exclude=screenshots -cf - .) | tar -xf - -C "$RICE_DST"
find "$RICE_DST" -type d -exec chmod 755 {} +
find "$RICE_DST" -type f -exec chmod 644 {} +
find "$RICE_DST" -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod 755 {} +

# fastfetch: Kryon logo (rice config for users, /etc/xdg for everyone else) + run it in new kitty windows
sed -i -e 's|"source": "arch_small"|"type": "file", "source": "/usr/share/kryon/fastfetch-logo.txt"|' \
    -e '/"logo"/,/}/{s|"2": "magenta"|"2": "cyan"|}' "$RICE_DST/fastfetch/config.jsonc"
mkdir -p "$PROFILE/root-overlay/etc/xdg/fastfetch"
cp "$RICE_DST/fastfetch/config.jsonc" "$PROFILE/root-overlay/etc/xdg/fastfetch/config.jsonc"
cp -n /etc/skel/.bashrc "$SKEL/.bashrc" 2>/dev/null || touch "$SKEL/.bashrc"
grep -q 'kryon fastfetch' "$SKEL/.bashrc" || cat >> "$SKEL/.bashrc" <<'EOF'

# >>> kryon fastfetch >>>
if [[ $- == *i* && -n ${KITTY_WINDOW_ID:-} && -z ${ARCH_RICE_FASTFETCH:-} ]] && command -v fastfetch >/dev/null; then
    export ARCH_RICE_FASTFETCH=1
    fastfetch
fi
# <<< kryon fastfetch <<<
EOF

# SDDM themes from the rice (+ the background the theme expects)
mkdir -p "$PROFILE/root-overlay/usr/share/sddm/themes" "$PROFILE/root-overlay/var/lib/arch-rice/sddm"
cp -r "$RICE_SRC"/sddm/* "$PROFILE/root-overlay/usr/share/sddm/themes/"
cp "$RICE_SRC/wallpapers/lofi-night.jpg" "$PROFILE/root-overlay/var/lib/arch-rice/sddm/background.jpg"
magick "$RICE_SRC/wallpapers/lofi-dusk.jpg" -resize 900x450^ -gravity center -extent 900x450 "$BRAND/welcome.png"

# GRUB: Minecraft block theme from the rice (installed system + live ISO menu), title "KRYON"
THEMES="$PROFILE/root-overlay/usr/share/grub/themes"
mkdir -p "$THEMES/kryon-blocks" "$THEMES/artix"
cp -r "$RICE_SRC/grub/arch-rice-blocks/." "$THEMES/kryon-blocks/"
unifont=$(pacman -Qlq ttf-unifont 2>/dev/null | grep -E '/Unifont\.ttf$' | head -n1)
if [[ -n $unifont ]]; then
    python3 "$RICE_SRC/tools/grub-blocks-assets.py" "$unifont" >/dev/null &&
        cp "$RICE_SRC"/grub/arch-rice-blocks/*.png "$THEMES/kryon-blocks/"
fi
cp /usr/share/grub/unicode.pf2 "$THEMES/kryon-blocks/unifont.pf2"
# Taller menu so the live boot entries and dual boot entries are visible
sed -i -e "/+ boot_menu/,/}/{s/top = 32%/top = 30%/;s/height = 42%/height = 52%/}" -e "/__timeout__/,/}/s/top = 78%/top = 86%/" "$THEMES/kryon-blocks/theme.txt"
cp -r "$THEMES/kryon-blocks/." "$THEMES/artix/"
# artix-grub-live in the live system ships its own artix theme: overwrite it there too
mkdir -p "$PROFILE/live-overlay/usr/share/grub/themes"
cp -r "$THEMES/." "$PROFILE/live-overlay/usr/share/grub/themes/"

# Firefox policies from the rice, system-wide
mkdir -p "$PROFILE/root-overlay/usr/lib/firefox/distribution"
cp "$RICE_SRC/firefox/policies.json" "$PROFILE/root-overlay/usr/lib/firefox/distribution/" 2>/dev/null || true

# ---------------------------------------------------------------------------
msg "Building the ISO with buildiso (OpenRC)"
# rootfs has two kernels (linux + linux-zen); buildiso copies vmlinuz* and expects one.
# The live medium boots the standard kernel, which matches the live initramfs.
sed -i 's|cp "${work_dir}"/rootfs/boot/vmlinuz\* |cp "${work_dir}"/rootfs/boot/vmlinuz-linux |' /usr/bin/buildiso
# Live GRUB menu: a single "Kryon Linux" entry instead of the Artix language/keyboard menus
rm -rf "$WORKSPACE/kryon-grub"; cp -r "$REPO_DIR/profile/grub" "$WORKSPACE/kryon-grub"
grep -q 'kryon-grub' /usr/share/artools/lib/iso/grub.sh ||
    sed -i "/cp \"\${livecfg}\"\/cfg\/\*.cfg \"\${grub}\"/a\    cp $WORKSPACE/kryon-grub/*.cfg \"\${grub}\"/" /usr/share/artools/lib/iso/grub.sh
# Live initramfs: add the plymouth hook to the live mkinitcpio config inside the chroot
grep -q 'kryon-plymouth' /usr/share/artools/lib/iso/initcpio.sh ||
    sed -i '/artix-chroot "$mnt" mkinitcpio -k/i\    sed -i "/^HOOKS=/{/plymouth/!s/ udev / udev plymouth /}" "$mnt"/etc/"$mkinitcpio_conf" # kryon-plymouth' /usr/share/artools/lib/iso/initcpio.sh
buildiso -p kryon -i openrc

mkdir -p "$OUT_DIR"
iso=$(ls -t "$WORKSPACE"/iso/kryon/*.iso | head -n1)
name="kryon-linux-openrc-$(date +%Y.%m.%d)-x86_64.iso"
# dd in 1 MiB blocks: a plain cp of the 3 GB ISO to /mnt/c fails under WSL ("Cannot allocate memory")
dd if="$iso" of="$OUT_DIR/$name" bs=1M status=none
(cd "$OUT_DIR" && sha256sum "$name" > "$name.sha256")
msg "Done: $OUT_DIR/$name"
