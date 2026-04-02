#!/bin/bash
# ===========================================================================
# 02_identify_sd.sh - Identify the microSD card (macOS + Linux)
# ===========================================================================
#
# Lists all physical disks and highlights external/removable candidates.
# Use this to confirm which device is your microSD before flashing.
#
# Usage:
#   ./02_identify_sd.sh
# ===========================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib_disk_detect.sh"

echo "========================================="
echo "  Identify microSD Card"
echo "========================================="
echo ""
echo "All disks:"
echo ""

if [ "$OS_TYPE" = "macos" ]; then
    diskutil list physical
else
    lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL,TRAN,RM
fi

echo ""
echo "-----------------------------------------"
echo ""
echo "External/removable disks detected:"
echo ""

detect_external_disks

if [ "${#DETECTED_DISKS[@]}" -eq 0 ]; then
    echo "  No external disks detected."
    echo "  Make sure the microSD card is inserted."
    echo ""
    echo "  If using a USB reader, check that it is connected."
    exit 1
fi

echo ""
echo "-----------------------------------------"
echo ""
echo "IMPORTANT: Verify the disk size to make sure"
echo "you select the correct microSD card."
echo ""
echo "Selecting the wrong disk can cause DATA LOSS."
echo ""
echo "Next step: ./03_flash_sd.sh"
