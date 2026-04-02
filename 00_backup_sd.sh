#!/bin/bash
# ===========================================================================
# 00_backup_sd.sh - Create a full backup (clone) of the microSD card
# ===========================================================================
#
# Creates a byte-for-byte image of the SD card before reflashing, so you
# can restore the original system later if needed.
#
# Works on both macOS and Linux.
#
# Usage:
#   ./00_backup_sd.sh                    # Interactive mode
#   ./00_backup_sd.sh /dev/disk4         # Specify disk (macOS)
#   ./00_backup_sd.sh /dev/sdb           # Specify disk (Linux)
#   ./00_backup_sd.sh /dev/sdb out.gz    # Specify disk and output file
#
# Output formats: .img.gz, .img.xz, .img.zst, .img (uncompressed)
# Backups are saved to ./backups/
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

RAW_DISK=$(get_raw_disk "$TARGET_DISK")

# Show disk info
echo ""
echo "--- Selected disk ---"
show_disk_info "$TARGET_DISK"
echo ""

DISK_SIZE_BYTES=$(get_disk_size "$TARGET_DISK")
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
unmount_disk "$TARGET_DISK"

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
            echo "Installing xz..."
            install_pkg xz
        fi
        sudo dd if="$RAW_DISK" bs=4M status=progress | xz -1 -T0 > "$OUTPUT_FILE"
        ;;
    *.img.zst)
        if ! command -v zstd &>/dev/null; then
            echo "Installing zstd..."
            install_pkg zstd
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
SECONDS_LEFT=$(( ELAPSED % 60 ))

BACKUP_SIZE=$(ls -lh "$OUTPUT_FILE" | awk '{print $5}')

echo ""
echo "==========================================="
echo "  Backup complete!"
echo "==========================================="
echo ""
echo "  File:    $OUTPUT_FILE"
echo "  Size:    $BACKUP_SIZE"
echo "  Time:    ${MINUTES}m ${SECONDS_LEFT}s"
echo ""
echo "  To restore this backup later:"
echo "  ./03_flash_sd.sh $OUTPUT_FILE"
echo ""
echo "  Next step: ./01_download_image.sh"
