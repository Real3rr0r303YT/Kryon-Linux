<div align="center">

# Kryon Linux

**Arch-based · OpenRC · Hyprland · Calamares**

[![Website](https://img.shields.io/badge/website-kryon--linux-2563eb?style=for-the-badge)](https://real3rr0r303yt.github.io/Kryon-Linux/)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20me%20a%20coffee-support-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black)](https://buymeacoffee.com/3rr0r303YT)
[![License: GPL v3](https://img.shields.io/badge/license-GPLv3-1e40af?style=for-the-badge)](LICENSE)

</div>

Kryon Linux is an Arch-based distribution built on **Artix Linux**. It uses
the **OpenRC** init system instead of systemd and the **Hyprland** Wayland
compositor, and it installs with the **Calamares** graphical installer.

The desktop is **arch-rice** ([`arch-rice/`](arch-rice/)), a Hyprland rice for Arch-based
systems: anime/lofi look, colors generated from the wallpaper (pywal16), Waybar
islands, rofi, kitty, hyprlock and its own SDDM login themes.

The reference machine is an **AMD Ryzen 5 220 with Radeon 740M graphics**
(RDNA 3) and a **Realtek RTL8852BE Wi-Fi 6** card.

## Features

- **Arch packages, no systemd**: Artix repositories, `pacman`, rolling release
- **OpenRC** init: simple services (`rc-status`, `rc-service <name> restart`)
- **Hyprland** with arch-rice: dynamic colors, wallpaper picker (`Super + W`),
  theme switcher (`Super + Shift + T`), Waybar, rofi, mako, kitty, hyprlock and hypridle
- **Calamares installer**: partitioning, users, encryption and GRUB through a graphical wizard.
  It starts by itself in the live session.
- **AMD out of the box**: `amd-ucode`, Mesa, RADV Vulkan, VA-API, `power-profiles-daemon`
- **Wi-Fi & Bluetooth**: NetworkManager, Realtek `rtw89` firmware, BlueZ + Blueman
- **Audio**: PipeWire + WirePlumber, started per session by the rice (`scripts/pipewire.sh`)
- **Gaming**: `linux-zen` kernel (default boot entry), SteamOS-style sysctl tweaks,
  Flatpak, gamemode, MangoHud, Vulkan tools
- **Dual boot** with Windows, macOS (Hackintosh/OpenCore) or another Linux, with an
  automatic check that opens next to the installer
- **Minecraft-style GRUB menu** with a pixel **KRYON** title (block theme from arch-rice).
  The live stick has a single **Kryon Linux** entry, no language or keyboard menus.
- **Own branding**: Kryon crystal logo, `fastfetch` with the Kryon logo, `os-release`
  and hostname say Kryon Linux
- **Same apps as arch-rice**: ClamAV virus guard, KDE Connect, Mullvad VPN, `paru` for the AUR
  are on the ISO; Steam + Proton-GE, Bottles, Spotify + Spicetify, Minecraft, CurseForge,
  Sober, OBS, Proton apps, Tor Browser and Signal are offered on the first login (`kryon-apps`)

## Dual boot

When the live session starts, Calamares opens by itself. At the same time
**`kryon-dualboot-check`** scans all disks; if it finds another system, its report
opens next to the installer:

- **Windows**: NTFS partitions, the Windows Boot Manager, how far Windows can be
  shrunk, and blockers: **BitLocker** (must be turned off or suspended) and
  **Fast Startup / hibernation** (must be turned off, or Linux cannot safely resize NTFS)
- **macOS**: APFS/HFS+ partitions and **OpenCore** on the EFI partition. Linux
  cannot shrink APFS, so the check tells you to create free space in Disk Utility first.
- **Other Linux** systems (via `os-prober`) and the largest free space on each disk
- Whether the stick was booted in UEFI or BIOS mode

The result says which Calamares option to use:

| Situation | Calamares option |
|-----------|------------------|
| Windows with enough room to shrink | **Install alongside** (preselected), then drag the slider |
| Free (unallocated) space next to Windows or macOS | **Replace a partition** → click the free space |
| No other system | **Erase disk** |

Calamares reuses the existing EFI partition, including Windows' small 100 MiB one.
GRUB lists all systems at every start: Windows through `os-prober`, and macOS
through a **macOS (OpenCore)** entry that Kryon adds itself (`/etc/grub.d/35_kryon_opencore`).
Run the check again at any time with `sudo kryon-dualboot-check`.

Windows keeps the hardware clock in local time. To stop the clock from jumping
between the two systems, run this once in an admin terminal in Windows:

```
reg add HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation /v RealTimeIsUniversal /t REG_DWORD /d 1 /f
```

## Gaming and Fortnite

Kryon boots the **`linux-zen`** kernel by default. It is tuned for desktop
responsiveness and gaming. The regular `linux` kernel stays installed as a
fallback in the GRUB menu. `/etc/sysctl.d/80-kryon-gaming.conf` applies the same
tweaks as SteamOS and CachyOS (`vm.max_map_count`, no split-lock penalty).

**Fortnite does not run natively on Linux, on any distribution and with any
kernel.** Epic blocks its Easy Anti-Cheat on Linux and Proton. The CachyOS kernel
does not change that. Kryon therefore ships two cloud-gaming launchers in the app menu:

- **Fortnite (Xbox Cloud Gaming)**: free with a Microsoft account
- **Fortnite (GeForce NOW)**: NVIDIA's free tier works

Steam (Flatpak, Proton-GE), Heroic-style launchers and most other anti-cheat
games that allow Proton work normally.

## Security

| Layer | What Kryon does |
|-------|-----------------|
| Firewall | Own OpenRC service `kryon-firewall` loads an nftables ruleset: inbound traffic is dropped unless it answers your own connections. Outbound traffic is allowed. Rules: `/etc/kryon/firewall.nft` |
| MAC | AppArmor enabled at boot (`lsm=…apparmor…`); OpenRC loads the profiles at boot |
| Kernel | `slab_nomerge`, `init_on_alloc=1`, `page_alloc.shuffle=1`, `randomize_kstack_offset=on`, `vsyscall=none` |
| sysctl | `/etc/sysctl.d/90-kryon-hardening.conf`: restricted kernel pointers and dmesg, no unprivileged BPF, ptrace limited to child processes, protected links/FIFOs, no ICMP redirects or source routing, SYN cookies, IPv6 privacy addresses |
| Modules | Rare network protocols and filesystems blocked (`/etc/modprobe.d/kryon-blacklist.conf`) |
| Privacy | Random Wi-Fi scan MAC, stable per-network MAC, IPv6 privacy extensions |
| Logging | `syslog-ng` runs as an OpenRC service, core dumps are disabled |

User namespaces stay on so Flatpak and Steam keep working.

Manage the firewall:

```sh
sudo rc-service kryon-firewall status
sudo rc-service kryon-firewall restart         # reload after editing /etc/kryon/firewall.nft
sudo nft delete table inet kryon         # turn the firewall off until the next restart
```

## Live session

| User    | Password |
|---------|----------|
| `kryon` | `kryon`  |
| `root`  | `kryon`  |

The live user logs in to Hyprland automatically and Calamares opens a few
seconds later. You can also start it from a terminal with `sudo -E calamares`.

## Building the ISO

The build needs an x86_64 **Artix Linux** environment with root rights,
about **20 GB** of free disk space and an internet connection. The result is
`out/kryon-linux-openrc-YYYY.MM.DD-x86_64.iso` with a `.sha256` file next to it.

### On Windows (WSL 2)

1. Install WSL once. Open PowerShell **as Administrator**, run this, then restart Windows:

   ```powershell
   wsl --install --no-distribution
   ```

2. In a normal PowerShell inside this repository:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\build-windows.ps1
   ```

   The script downloads the official `artixlinux/artixlinux` container image
   (verified by SHA-256), imports it into WSL as `KryonBuild` and runs `build.sh`
   inside it. Docker is not needed.

To delete the build environment later: `wsl --unregister KryonBuild`.

### On Artix Linux

```sh
sudo ./build.sh
```

What `build.sh` does:

1. Installs `artools-iso`, `iso-profiles`, `base-devel` and their dependencies.
2. Builds the AUR packages from [`aur/packages.txt`](aur/packages.txt)
   (pywal16, mpvpaper, Bibata cursor, tty-clock, paru, Mullvad VPN) into a local `[kryon]` repository.
3. Merges the Artix `common` profile with the Kryon profile in [`profile/`](profile/).
4. Copies [`arch-rice/`](arch-rice/) into `/etc/skel/.local/share/arch-rice`.
   The SDDM themes go to `/usr/share/sddm/themes`.
5. Installs the Minecraft block GRUB theme with the KRYON title (also used for the live menu).
6. Runs `buildiso -p kryon -i openrc`.

| Variable  | Default | Meaning                 |
|-----------|---------|-------------------------|
| `OUT_DIR` | `./out` | Where the ISO is copied |

## Writing the ISO to a USB stick

- **Windows:** [Rufus](https://rufus.ie) (pick *DD image* mode when asked) or
  [balenaEtcher](https://etcher.balena.io)
- **Linux:** `sudo dd if=out/kryon-linux-openrc-*.iso of=/dev/sdX bs=4M status=progress oflag=sync`
  (replace `/dev/sdX` with the stick; it is erased completely)

Turn off **Secure Boot** in the firmware settings before you boot the stick.

## After installing

- Log in with the **Kryon (Hyprland)** session. The first login sets up the
  rice: config links, wallpapers in `~/Pictures/wallpapers` and pywal colors.
- Services: `rc-status` · enable one: `sudo rc-update add <name> default`
- Ventoy: pick **Kryon Linux (in den RAM laden, für Ventoy)** in the boot menu; it copies the system to RAM, so stick read errors can't break the session
- Shrink Windows for a second OS: `sudo kryon-shrink-windows 150` (dry run first, asks before changing anything)
- The first login asks whether to install the apps (Steam, Spotify, Minecraft …).
  Run it again at any time: `kryon-apps`.
- Updates: `paru` (system + AUR), or `Super + D` → *System aktualisieren*
  (`~/.local/share/arch-rice/scripts/update.sh --system`, also updates Flatpaks).
- The rice's scripts in `~/.local/share/arch-rice/scripts` work on Kryon: `apps.sh`,
  `antivirus.sh`, `grub-setup.sh`, `login-screen.sh`, `vm.sh`, `dev-setup.sh` …

## Repository layout

```
build.sh                       ISO build (Artix, as root)
build-windows.ps1              Runs build.sh in a WSL 2 Artix environment
aur/packages.txt               AUR packages built into the local [kryon] repo
profile/
  profile.yaml                 Packages and live services (artools format)
  root-overlay/                Files for the installed and the live system
    etc/init.d/kryon-firewall      own OpenRC firewall service
    etc/kryon/firewall.nft         firewall rules
    etc/sysctl.d/, etc/modprobe.d/ hardening
    usr/local/bin/kryon-session    Hyprland session + first-login rice setup
    usr/local/bin/kryon-apps       first-login app installer (Flatpaks, ClamAV, Mullvad)
    usr/local/bin/kryon-dualboot-check  dual boot detection (Windows/macOS/Linux)
    etc/grub.d/35_kryon_opencore   GRUB entry for macOS via OpenCore
  live-overlay/                Live-only files (autologin, sudo)
  calamares/                   Installer branding, partition (dual boot) settings
arch-rice/                     The Hyprland rice (pacman/AUR, any init system)
docs/                          Project website (GitHub Pages)
```

## Support the project

If you like Kryon Linux, you can support its development:

<a href="https://buymeacoffee.com/3rr0r303YT"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-buymeacoffee.com%2F3rr0r303YT-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black" alt="Buy Me a Coffee"></a>

## License

Kryon Linux is licensed under the [GNU General Public License v3.0](LICENSE).
Artix Linux, artools, Calamares, Hyprland and all packaged software keep their
own licenses.

## License

Copyright (C) 2026 Real3rr0r303YT

Licensed under the GNU General Public License v3.0 (GPLv3). See [LICENSE](LICENSE).
