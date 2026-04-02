#!/bin/bash
# ===========================================================================
# 00_backup_sd.sh - Create a full backup (clone) of the microSD card
# ===========================================================================
#
# Creates a byte-for-byte image of the SD card before reflashing, so you
# can restore the original system later if needed.
#
# Usage:
#   ./00_backup_sd.sh                    # Interactive mode
#   ./00_backup_sd.sh /dev/disk4         # Specify disk
#   ./00_backup_sd.sh /dev/disk4 out.gz  # Specify disk and output file
#
# Output formats: .img.gz, .img.xz, .img.zst, .img (uncompressed)
# Backups are saved to ./backups/
#
# Requirements: macOS with diskutil, dd. Optional: xz, zstd (via brew).
# ===========================================================================

set -euo pipefail

BACKUP_DIR="./backups"
mkdir -p "$BACKUP_DIR"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib_disk_detect.sh"

echo "========================================="
echo "  microSD Backup - Rock 5A"
echo "========================================="
echo ""

# --- Select disk ---
TARGET_DISK="${1:-}"

if [ -z "$TARGET_DISK" ]; then
    echo "Detected disks:"
    echo ""

    if ! select_disk; then
        exit 1
    fi
    TARGET_DISK="$SELECTED_DISK"
fi

# Safety check: never write to the system disk
if [ "$TARGET_DISK" = "/dev/disk0" ] || [ "$TARGET_DISK" = "/dev/disk1" ]; then
    echo "ERROR: $TARGET_DISK appears to be the system disk."
    exit 1
fi

# Use raw disk device for faster I/O
RAW_DISK=$(echo "$TARGET_DISK" | sed 's|/dev/disk|/dev/rdisk|')

# Show disk info
echo ""
echo "--- Selected disk ---"
diskutil info "$TARGET_DISK" | grep -E "Device / Media Name:|Disk Size:|Protocol:|Content" | sed 's/^/  /'
echo ""

DISK_SIZE_BYTES=$(diskutil info "$TARGET_DISK" | grep "Disk Size:" | grep -oE '[0-9]+ Bytes' | awk '{print $1}')
DISK_SIZE_GB=$(echo "scale=1; $DISK_SIZE_BYTES / 1073741824" | bc)

echo "  Size to clone: ${DISK_SIZE_GB} GB"
echo ""

# --- Choose output format ---
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
DEFAULT_NAME="rock5a_backup_${TIMESTAMP}"
OUTPUT_FILE="${2:-}"

if [ -z "$OUTPUT_FILE" ]; then
    echo "Output format:"
    echo ""
    echo "  1) .img.gz  - gzip compressed (fast, good compression)"
    echo "  2) .img.xz  - xz compressed (slow, best compression)"
    echo "  3) .img.zst - zstd compressed (very fast, good compression)"
    echo "  4) .img     - uncompressed (fastest, uses full disk space)"
    echo ""
    read -rp "Format [1]: " format_choice
    format_choice=${format_choice:-1}

    case "$format_choice" in
        1) OUTPUT_FILE="$BACKUP_DIR/${DEFAULT_NAME}.img.gz" ;;
        2) OUTPUT_FILE="$BACKUP_DIR/${DEFAULT_NAME}.img.xz" ;;
        3) OUTPUT_FILE="$BACKUP_DIR/${DEFAULT_NAME}.img.zst" ;;
        4) OUTPUT_FILE="$BACKUP_DIR/${DEFAULT_NAME}.img" ;;
        *) echo "Invalid option"; exit 1 ;;
    esac
fi

echo ""
echo "==========================================="
echo "  BACKUP SUMMARY"
echo "==========================================="
echo ""
echo "  Source:  $TARGET_DISK ($RAW_DISK)"
echo "  Output:  $OUTPUT_FILE"
echo "  Size:    ${DISK_SIZE_GB} GB (uncompressed)"
echo ""

# Estimate time
echo "  Estimated time:"
echo "    - Uncompressed: ~$((DISK_SIZE_BYTES / 1024 / 1024 / 50)) min (at ~50 MB/s)"
echo "    - Compressed:   ~$((DISK_SIZE_BYTES / 1024 / 1024 / 30)) min (at ~30 MB/s)"
echo ""

read -rp "Start backup? [Y/n]: " confirm
confirm=${confirm:-Y}

if [[ ! "$confirm" =~ ^[yY]$ ]]; then
    echo "Cancelled."
    exit 0
fi

echo ""
echo "Unmounting $TARGET_DISK..."
diskutil unmountDisk "$TARGET_DISK"

echo ""
echo "Starting backup... Do NOT disconnect the microSD card."
echo ""

START_TIME=$(date +%s)

case "$OUTPUT_FILE" in
    *.img.gz)
        sudo dd if="$RAW_DISK" bs=4M status=progress | gzip -1 > "$OUTPUT_FILE"
        ;;
    *.img.xz)
        if ! command -v xz &>/dev/null; then
            echo "Installing xz via brew..."
            brew install xz
        fi
        sudo dd if="$RAW_DISK" bs=4M status=progress | xz -1 -T0 > "$OUTPUT_FILE"
        ;;
    *.img.zst)
        if ! command -v zstd &>/dev/null; then
            echo "Installing zstd via brew..."
            brew install zstd
        fi
        sudo dd if="$RAW_DISK" bs=4M status=progress | zstd -1 -T0 > "$OUTPUT_FILE"
        ;;
    *.img)
        sudo dd if="$RAW_DISK" of="$OUTPUT_FILE" bs=4M status=progress
        ;;
esac

sync

END_TIME=$(date +%s)
ELAPSED=$(( END_TIME - START_TIME ))
MINUTES=$(( ELAPSED / 60 ))
SECONDS=$(( ELAPSED % 60 ))

BACKUP_SIZE=$(ls -lh "$OUTPUT_FILE" | awk '{print $5}')

echo ""
echo "==========================================="
echo "  Backup complete!"
echo "==========================================="
echo ""
echo "  File:    $OUTPUT_FILE"
echo "  Size:    $BACKUP_SIZE"
echo "  Time:    ${MINUTES}m ${SECONDS}s"
echo ""
echo "  To restore this backup later:"
echo "  ./03_flash_sd.sh $OUTPUT_FILE"
echo ""
echo "  Next step: ./01_download_image.sh"
