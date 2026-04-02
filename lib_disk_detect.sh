#!/bin/bash
# ===========================================================================
# lib_disk_detect.sh - Shared library for detecting removable disks
# ===========================================================================
#
# Cross-platform (macOS + Linux) detection of removable/external disks.
#
# macOS: Uses diskutil to detect USB, SD card readers, and external drives.
# Linux: Uses lsblk to detect removable and USB-connected block devices.
#
# Compatible with bash 3.x (macOS stock bash) and bash 4+ (Linux).
#
# Exports:
#   DETECTED_DISKS[]    - Array of detected disk device paths
#   SELECTED_DISK       - The disk chosen by the user
#   detect_external_disks()  - Scan and list removable disks
#   select_disk()            - Interactive disk selection with safety checks
#
# Usage:
#   source ./lib_disk_detect.sh
#   select_disk
#   echo "$SELECTED_DISK"
# ===========================================================================

SCRIPT_DIR_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR_LIB/lib_platform.sh"

DETECTED_DISKS=()
SELECTED_DISK=""

# macOS implementation: uses diskutil
_detect_disks_macos() {
    for disk in /dev/disk*; do
        if [[ "$disk" =~ ^/dev/disk[0-9]+$ ]]; then
            info=$(diskutil info "$disk" 2>/dev/null || true)
            [ -z "$info" ] && continue

            is_virtual=$(echo "$info" | grep "Virtual:" | awk '{print $2}')
            [ "$is_virtual" = "Yes" ] && continue

            protocol=$(echo "$info" | grep "Protocol:" | awk '{print $2,$3}')
            removable=$(echo "$info" | grep "Removable Media:" | awk '{print $2}')
            location=$(echo "$info" | grep "Device Location:" | awk '{print $2}')
            name=$(echo "$info" | grep "Device / Media Name:" | sed 's/.*: *//')
            size=$(echo "$info" | grep "Disk Size:" | sed 's/.*: *//' | sed 's/ (.*//')

            is_candidate=false
            if [[ "$protocol" == *"USB"* ]]; then
                is_candidate=true
            elif [[ "$protocol" == *"Secure Digital"* ]]; then
                is_candidate=true
            elif [[ "$location" == "External" ]]; then
                is_candidate=true
            elif [[ "$removable" == "Removable" ]] && [[ "$disk" != "/dev/disk0" ]]; then
                is_candidate=true
            fi

            if [ "$is_candidate" = true ]; then
                idx=$((${#DETECTED_DISKS[@]} + 1))
                echo "  $idx) $disk - $name - $size [$protocol]"
                DETECTED_DISKS+=("$disk")
            fi
        fi
    done
}

# Linux implementation: uses lsblk
_detect_disks_linux() {
    while read -r line; do
        # Format: NAME SIZE RM TRAN TYPE MODEL
        dev=$(echo "$line" | awk '{print $1}')
        size=$(echo "$line" | awk '{print $2}')
        removable=$(echo "$line" | awk '{print $3}')
        transport=$(echo "$line" | awk '{print $4}')
        model=$(echo "$line" | awk '{for(i=6;i<=NF;i++) printf $i" "; print ""}' | sed 's/ *$//')

        # A disk is a candidate if:
        #   - Transport is USB or MMC (SD card)
        #   - Or the disk is marked as removable (RM=1)
        is_candidate=false
        label=""

        if [ "$transport" = "usb" ]; then
            is_candidate=true
            label="USB"
        elif [ "$transport" = "mmc" ] || [[ "$dev" == *"mmcblk"* ]]; then
            is_candidate=true
            label="SD/MMC"
        elif [ "$removable" = "1" ]; then
            is_candidate=true
            label="Removable"
        fi

        if [ "$is_candidate" = true ]; then
            devpath="/dev/$dev"
            [ -n "$model" ] && model_str="$model" || model_str="$label device"
            idx=$((${#DETECTED_DISKS[@]} + 1))
            echo "  $idx) $devpath - $model_str - $size [$label]"
            DETECTED_DISKS+=("$devpath")
        fi
    done < <(lsblk -d -n -o NAME,SIZE,RM,TRAN,TYPE,MODEL 2>/dev/null | grep " disk" || true)
}

# Scan all disks and filter for removable/external candidates.
detect_external_disks() {
    DETECTED_DISKS=()

    if [ "$OS_TYPE" = "macos" ]; then
        _detect_disks_macos
    else
        _detect_disks_linux
    fi
}

# Interactive disk selection with safety checks.
select_disk() {
    local prompt_msg="${1:-Select disk [1]: }"

    detect_external_disks

    if [ "${#DETECTED_DISKS[@]}" -eq 0 ]; then
        echo "  No external/removable disks detected."
        echo "  Make sure the microSD card is inserted."
        return 1
    fi

    echo ""
    read -rp "$prompt_msg" disk_choice
    disk_choice=${disk_choice:-1}

    if [ "$disk_choice" -lt 1 ] || [ "$disk_choice" -gt "${#DETECTED_DISKS[@]}" ]; then
        echo "Invalid selection."
        return 1
    fi

    SELECTED_DISK="${DETECTED_DISKS[$((disk_choice - 1))]}"

    # Safety: refuse to operate on known system disks
    if [ "$OS_TYPE" = "macos" ]; then
        if [ "$SELECTED_DISK" = "/dev/disk0" ] || [ "$SELECTED_DISK" = "/dev/disk1" ]; then
            echo "ERROR: $SELECTED_DISK appears to be the system disk. Aborting."
            return 1
        fi
    else
        # Linux: refuse /dev/sda or /dev/nvme0n1 if they are the root device
        local root_dev
        root_dev=$(lsblk -n -o PKNAME "$(findmnt -n -o SOURCE /)" 2>/dev/null || echo "sda")
        if [ "$SELECTED_DISK" = "/dev/$root_dev" ]; then
            echo "ERROR: $SELECTED_DISK is the root disk. Aborting."
            return 1
        fi
    fi

    return 0
}
