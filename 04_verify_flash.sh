#!/bin/bash
# ===========================================================================
# 04_verify_flash.sh - Verify the microSD was flashed correctly (macOS + Linux)
# ===========================================================================
#
# Checks partition table, filesystem types, and boot signature.
#
# Usage:
#   ./04_verify_flash.sh             # Interactive
#   ./04_verify_flash.sh /dev/disk4  # macOS
#   ./04_verify_flash.sh /dev/sdb    # Linux
# ===========================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib_disk_detect.sh"

echo "========================================="
echo "  Verify microSD Flash"
echo "========================================="
echo ""

TARGET_DISK="${1:-}"

if [ -z "$TARGET_DISK" ]; then
    echo "Detected disks:"
    echo ""
    if ! select_disk; then
        exit 1
    fi
    TARGET_DISK="$SELECTED_DISK"
fi

echo ""
echo "Verifying $TARGET_DISK..."
echo ""

# --- Show partition table ---
echo "--- Partition table ---"
if [ "$OS_TYPE" = "macos" ]; then
    diskutil list "$TARGET_DISK"
else
    sudo fdisk -l "$TARGET_DISK" 2>/dev/null || lsblk -f "$TARGET_DISK"
fi

echo ""
echo "--- Disk information ---"
show_disk_info "$TARGET_DISK"
echo ""

# --- Check for Linux partitions ---
if [ "$OS_TYPE" = "macos" ]; then
    PARTITION_COUNT=$(diskutil list "$TARGET_DISK" | grep -c "Linux" || true)
else
    PARTITION_COUNT=$(lsblk -n -o FSTYPE "$TARGET_DISK" 2>/dev/null | grep -c -E "ext4|ext3|ext2|btrfs|xfs|f2fs" || true)
fi

if [ "$PARTITION_COUNT" -gt 0 ]; then
    echo "Found $PARTITION_COUNT Linux partition(s)."
    echo ""

    echo "--- Partition details ---"
    echo ""

    if [ "$OS_TYPE" = "macos" ]; then
        for part in "${TARGET_DISK}"s*; do
            if [ -e "$part" ]; then
                part_info=$(diskutil info "$part" 2>/dev/null || true)
                fs_type=$(echo "$part_info" | grep "Type (Bundle):" | sed 's/.*: *//')
                part_size=$(echo "$part_info" | grep "Disk Size:" | sed 's/.*: *//')
                echo "  Partition: $part"
                echo "  Filesystem: $fs_type"
                echo "  Size: $part_size"
                echo ""
            fi
        done
    else
        lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINT "$TARGET_DISK" 2>/dev/null | sed 's/^/  /'
        echo ""
    fi

    # Check boot signature
    echo "--- Boot sector check ---"
    MAGIC=$(sudo dd if="$TARGET_DISK" bs=1 skip=510 count=2 2>/dev/null | xxd -p)
    if [ "$MAGIC" = "55aa" ]; then
        echo "  MBR boot signature found (valid MBR)"
    else
        GPT_MAGIC=$(sudo dd if="$TARGET_DISK" bs=1 skip=512 count=8 2>/dev/null | strings)
        if echo "$GPT_MAGIC" | grep -q "EFI PART"; then
            echo "  GPT header found (valid GPT partition table)"
        else
            echo "  No standard MBR or GPT detected."
            echo "  This may be normal for some Rock 5A images."
        fi
    fi

    echo ""
    echo "==========================================="
    echo "  microSD appears to be flashed correctly"
    echo "==========================================="
else
    echo "WARNING: No Linux partitions detected."
    echo "The flash may not have been successful."
    echo ""
    echo "Check:"
    echo "  1. The downloaded image is not corrupted"
    echo "  2. The correct disk was used"
    echo "  3. Try flashing again"
fi

echo ""
echo "Next step: insert the microSD into the Rock 5A"
