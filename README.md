# Rock 5A microSD Reflash Toolkit

Cross-platform (macOS + Linux) scripts to backup, flash, and verify microSD cards for the **Radxa Rock 5A** (RK3588S) single-board computer.

## Quick Start

```bash
# 0. (Optional) Backup current SD card before reflashing
./00_backup_sd.sh

# 1. Download an OS image
./01_download_image.sh

# 2. Identify which /dev/diskN is your microSD
./02_identify_sd.sh

# 3. Flash the image
./03_flash_sd.sh

# 4. Verify the flash was successful
./04_verify_flash.sh

# 5. After first boot, find the board on your network
./05_find_on_network.sh
```

## Scripts

| Script | Description |
|--------|-------------|
| `00_backup_sd.sh` | Clone the current SD card to a compressed image file |
| `01_download_image.sh` | Download OS images (Debian, Ubuntu, Armbian, DietPi) |
| `02_identify_sd.sh` | List disks and identify the microSD card |
| `03_flash_sd.sh` | Flash an image to the microSD (supports .img, .xz, .gz, .zst, .zip) |
| `04_verify_flash.sh` | Verify partition table and boot signature after flashing |
| `05_find_on_network.sh` | Scan local network to find the Rock 5A via SSH |
| `lib_disk_detect.sh` | Shared library for disk detection (used by other scripts) |
| `lib_platform.sh` | Cross-platform helpers: IP detection, mount/unmount, package install |

## Official resources

| Resource | URL |
|----------|-----|
| Radxa Rock 5A wiki | [https://wiki.radxa.com/Rock5/5a](https://wiki.radxa.com/Rock5/5a) |
| Radxa official images (wiki) | [https://wiki.radxa.com/Rock5/downloads](https://wiki.radxa.com/Rock5/downloads) |
| Radxa GitHub releases | [https://github.com/radxa-build/rock-5a/releases](https://github.com/radxa-build/rock-5a/releases) |
| Official Debian (Rock 5A) | Same releases page — look for `rock-5a_debian_*` |
| Official Ubuntu (Rock 5A) | Same releases page — look for `rock-5a_ubuntu_*` |
| Armbian Rock 5A | [https://www.armbian.com/rock-5a/](https://www.armbian.com/rock-5a/) |
| DietPi | [https://dietpi.com/#downloadinfo](https://dietpi.com/#downloadinfo) (select Rock 5A) |
| Radxa docs | [https://docs.radxa.com/rock5/rock5a](https://docs.radxa.com/rock5/rock5a) |

## Available operating systems

1. **Debian (recommended)** — Official Radxa image, generally the most stable option
2. **Ubuntu** — Official Radxa image
3. **Armbian** — Active community, good support
4. **DietPi** — Minimal, well suited for servers
5. **Android** — Available from Radxa’s official downloads

## Reflash guide (step by step)

### 1. Download the image

- Open [https://github.com/radxa-build/rock-5a/releases](https://github.com/radxa-build/rock-5a/releases), or  
- Run `./01_download_image.sh`

### 2. Verify the image (optional but recommended)

- Check the published SHA256/MD5 checksum against your downloaded file

### 3. Identify the microSD

- On macOS: `diskutil list` / on Linux: `lsblk`
- Or run `./02_identify_sd.sh` (works on both)

### 4. Flash the image

- Run `./03_flash_sd.sh`, or  
- Use [balenaEtcher](https://etcher.balena.io/) (GUI)

### 5. Verify the flash

- Run `./04_verify_flash.sh`

### 6. First boot

- Insert the microSD into the Rock 5A
- Power via USB-C (**5V / 3A minimum**)
- Use HDMI and/or SSH if the image supports it
- Default logins are listed under [Default credentials](#default-credentials) below

A Spanish version of this guide is in [`GUIA_REFLASH.md`](GUIA_REFLASH.md).

## Default Credentials

| OS | User | Password |
|----|------|----------|
| Radxa Debian/Ubuntu | `radxa` | `radxa` |
| Armbian | `root` | `1234` (prompts to change on first login) |
| DietPi | `root` | `dietpi` |

## Dependencies

### macOS

Most tools are pre-installed. Install optional dependencies with [Homebrew](https://brew.sh/):

```bash
# Required (already included in macOS)
# - bash, dd, diskutil, ssh, nc, curl, python3

# Recommended: auto-login during network scan
brew install esolitos/ipa/sshpass

# Optional: better compression and network scanning
brew install xz zstd arp-scan nmap
```

### Linux (Debian/Ubuntu)

```bash
# Required
sudo apt update
sudo apt install -y bash coreutils curl python3 openssh-client netcat-openbsd xxd util-linux

# Recommended: auto-login during network scan
sudo apt install -y sshpass

# Optional: better compression and network scanning
sudo apt install -y xz-utils zstd arp-scan nmap
```

### Linux (Fedora/RHEL)

```bash
sudo dnf install -y bash coreutils curl python3 openssh-clients nmap-ncat vim-common util-linux
sudo dnf install -y sshpass         # recommended
sudo dnf install -y xz zstd nmap    # optional
```

### Linux (Arch)

```bash
sudo pacman -S bash coreutils curl python openssh gnu-netcat xxd util-linux
sudo pacman -S sshpass    # recommended
sudo pacman -S xz zstd arp-scan nmap  # optional
```

### Dependency summary

| Tool | Purpose | macOS | Linux | Required? |
|------|---------|-------|-------|-----------|
| `bash` | Shell | Built-in | Built-in | Yes |
| `dd` | Read/write disk images | Built-in | Built-in | Yes |
| `curl` | Download images | Built-in | `curl` | Yes |
| `python3` | Parse GitHub API responses | Built-in | `python3` | Yes (for download script) |
| `ssh` / `nc` | Network scanning | Built-in | `openssh-client`, `netcat-openbsd` | Yes (for network scan) |
| `diskutil` | Disk management (macOS) | Built-in | N/A | Yes (macOS only) |
| `lsblk` / `fdisk` | Disk management (Linux) | N/A | `util-linux` | Yes (Linux only) |
| `xxd` | Verify boot sector | Built-in | `xxd` or `vim-common` | Yes (for verify script) |
| `sshpass` | Auto-test SSH credentials | `brew install esolitos/ipa/sshpass` | `sshpass` | Recommended |
| `xz` | Decompress .img.xz images | `brew install xz` | `xz-utils` | Auto-installed if needed |
| `zstd` | Decompress .img.zst images | `brew install zstd` | `zstd` | Auto-installed if needed |
| `arp-scan` | Better network discovery | `brew install arp-scan` | `arp-scan` | Optional |
| `nmap` | Port scanning | `brew install nmap` | `nmap` | Optional |

## Hardware Notes

- **SoC**: Rockchip RK3588S
- **Power**: USB-C, minimum 5V/3A
- **microSD**: Class 10 or better (A1/A2 recommended)
- **Boot priority**: If the board doesn't boot from microSD, check if there is an image on eMMC or SPI flash that takes priority

## Directory Structure

```
reflash_rock_5a/
├── images/          # Downloaded OS images (gitignored)
├── backups/         # SD card backups (gitignored)
├── 00_backup_sd.sh
├── 01_download_image.sh
├── 02_identify_sd.sh
├── 03_flash_sd.sh
├── 04_verify_flash.sh
├── 05_find_on_network.sh
├── lib_disk_detect.sh
├── lib_platform.sh
├── GUIA_REFLASH.md   # Spanish reflash guide
└── README.md
```
