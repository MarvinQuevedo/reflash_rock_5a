#!/bin/bash
# ===========================================================================
# 03_flash_sd.sh - Flash an OS image onto the microSD card
# ===========================================================================
#
# Writes a disk image to the microSD card. Supports compressed images
# (.img.xz, .img.gz, .img.zst, .zip) and uncompressed .img files.
# Uses the raw disk device (/dev/rdiskN) for faster writes.
#
# Usage:
#   ./03_flash_sd.sh                                      # Interactive
#   ./03_flash_sd.sh ./images/rock5a_debian.img.xz        # Specify image
#   ./03_flash_sd.sh ./images/rock5a_debian.img.xz /dev/disk4  # Both
#
# Requirements: macOS with diskutil, dd. Optional: xz, zstd (via brew).
# ===========================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib_disk_detect.sh"

echo "========================================="
echo "  Flash Image to microSD - Rock 5A"
echo "========================================="
echo ""

# --- Select image ---
IMG_FILE="${1:-}"

if [ -z "$IMG_FILE" ]; then
    echo "Available images in ./images/:"
    echo ""

    if [ -d "./images" ] && [ "$(ls -A ./images/ 2>/dev/null)" ]; then
        i=1
        img_list=()
        for f in ./images/*; do
            size=$(ls -lh "$f" | awk '{print $5}')
            echo "  $i) $(basename "$f") ($size)"
            img_list+=("$f")
            i=$((i + 1))
        done
        echo ""
        read -rp "Select image [1]: " img_choice
        img_choice=${img_choice:-1}
        IMG_FILE="${img_list[$((img_choice - 1))]}"
    else
        echo "  No images found in ./images/"
        echo "  Run first: ./01_download_image.sh"
        echo ""
        read -rp "Path to image: " IMG_FILE
    fi
fi

if [ ! -f "$IMG_FILE" ]; then
    echo "ERROR: Image not found: $IMG_FILE"
    exit 1
fi

echo ""
echo "Selected image: $IMG_FILE"
echo ""

# --- Select disk ---
TARGET_DISK="${2:-}"

if [ -z "$TARGET_DISK" ]; then
    echo "Detected disks:"
    echo ""

    if ! select_disk; then
        exit 1
    fi
    TARGET_DISK="$SELECTED_DISK"
fi

# Safety check: never flash the system disk
if [ "$TARGET_DISK" = "/dev/disk0" ] || [ "$TARGET_DISK" = "/dev/disk1" ]; then
    echo ""
    echo "ERROR: $TARGET_DISK appears to be the system disk."
    echo "Cannot flash the system disk."
    exit 1
fi

# Use raw disk device for faster writes
RAW_DISK=$(echo "$TARGET_DISK" | sed 's|/dev/disk|/dev/rdisk|')

echo ""
echo "==========================================="
echo "  OPERATION SUMMARY"
echo "==========================================="
echo ""
echo "  Image: $IMG_FILE"
echo "  Disk:  $TARGET_DISK ($RAW_DISK)"
echo ""

diskutil info "$TARGET_DISK" | grep -E "Device / Media Name:|Disk Size:|Protocol:" | sed 's/^/  /'

echo ""
echo "==========================================="
echo "  WARNING: ALL DATA ON $TARGET_DISK"
echo "  WILL BE PERMANENTLY ERASED"
echo "==========================================="
echo ""
read -rp "Type 'YES' to confirm: " confirm

if [ "$confirm" != "YES" ]; then
    echo "Operation cancelled."
    exit 0
fi

echo ""
echo "Unmounting $TARGET_DISK..."
diskutil unmountDisk "$TARGET_DISK"

echo ""
echo "Flashing image..."
echo "This may take several minutes. Do NOT disconnect the microSD card."
echo ""

# Detect compression format and decompress on-the-fly while writing
case "$IMG_FILE" in
    *.img.xz)
        echo "Decompressing (xz) and writing..."
        if ! command -v xz &>/dev/null; then
            echo "Installing xz via brew..."
            brew install xz
        fi
        xz -dc "$IMG_FILE" | sudo dd of="$RAW_DISK" bs=4M status=progress
        ;;
    *.img.gz)
        echo "Decompressing (gzip) and writing..."
        gunzip -c "$IMG_FILE" | sudo dd of="$RAW_DISK" bs=4M status=progress
        ;;
    *.img.zst)
        echo "Decompressing (zstd) and writing..."
        if ! command -v zstd &>/dev/null; then
            echo "Installing zstd via brew..."
            brew install zstd
        fi
        zstd -dc "$IMG_FILE" | sudo dd of="$RAW_DISK" bs=4M status=progress
        ;;
    *.img)
        echo "Writing uncompressed image..."
        sudo dd if="$IMG_FILE" of="$RAW_DISK" bs=4M status=progress
        ;;
    *.zip)
        echo "Extracting (zip)..."
        TEMP_DIR=$(mktemp -d)
        unzip -o "$IMG_FILE" -d "$TEMP_DIR"
        EXTRACTED_IMG=$(find "$TEMP_DIR" -name "*.img" | head -1)
        if [ -z "$EXTRACTED_IMG" ]; then
            echo "ERROR: No .img file found inside the zip"
            rm -rf "$TEMP_DIR"
            exit 1
        fi
        echo "Writing: $(basename "$EXTRACTED_IMG")"
        sudo dd if="$EXTRACTED_IMG" of="$RAW_DISK" bs=4M status=progress
        rm -rf "$TEMP_DIR"
        ;;
    *)
        echo "ERROR: Unrecognized format: $IMG_FILE"
        echo "Supported formats: .img, .img.xz, .img.gz, .img.zst, .zip"
        exit 1
        ;;
esac

echo ""
echo "Syncing..."
sync

echo ""
echo "Ejecting disk..."
diskutil eject "$TARGET_DISK" 2>/dev/null || true

echo ""
echo "==========================================="
echo "  Flash complete!"
echo "==========================================="
echo ""
echo "Now you can:"
echo "  1. Insert the microSD into the Rock 5A"
echo "  2. Connect USB-C power supply (5V/3A minimum)"
echo "  3. First boot may take a few minutes"
echo ""
echo "Default credentials:"
echo "  Radxa:   radxa / radxa"
echo "  Armbian: root / 1234"
echo "  DietPi:  root / dietpi"
