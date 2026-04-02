# Rock 5A microSD Reflash Toolkit

Scripts to backup, flash, and verify microSD cards for the **Radxa Rock 5A** (RK3588S) single-board computer from macOS.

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

## OS Image Sources

| Source | URL |
|--------|-----|
| Radxa official (Debian/Ubuntu) | https://github.com/radxa-build/rock-5a/releases |
| Radxa documentation | https://docs.radxa.com/rock5/rock5a |
| Armbian | https://www.armbian.com/rock-5a/ |
| DietPi | https://dietpi.com/#downloadinfo |

## Default Credentials

| OS | User | Password |
|----|------|----------|
| Radxa Debian/Ubuntu | `radxa` | `radxa` |
| Armbian | `root` | `1234` (prompts to change on first login) |
| DietPi | `root` | `dietpi` |

## Requirements

- **macOS** with `diskutil` and `dd` (included by default)
- **python3** (for GitHub API queries in the download script)
- **Optional**: `xz`, `zstd` via Homebrew (auto-installed if needed)
- **Optional**: `arp-scan`, `nmap` for better network discovery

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
└── README.md
```
