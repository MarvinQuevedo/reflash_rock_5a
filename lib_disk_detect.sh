#!/bin/bash
# ===========================================================================
# lib_disk_detect.sh - Shared library for detecting removable disks on macOS
# ===========================================================================
#
# Detects external/removable disks including:
#   - USB card readers and drives
#   - Built-in SD card readers (Secure Digital protocol)
#   - Any disk marked as external or removable
#
# Compatible with bash 3.x (macOS stock bash).
#
# Exports:
#   DETECTED_DISKS[]    - Array of detected disk device paths
#   SELECTED_DISK       - The disk chosen by the user
#   detect_external_disks()  - Scan and list removable disks
#   select_disk()            - Interactive disk selection with safety checks
#
# Usage:
#   source ./lib_disk_detect.sh
#   detect_external_disks
#   # or
#   select_disk
#   echo "$SELECTED_DISK"
# ===========================================================================

DETECTED_DISKS=()
SELECTED_DISK=""

# Scan all physical disks and filter for removable/external candidates.
# Results are stored in DETECTED_DISKS[] and printed to stdout.
detect_external_disks() {
    DETECTED_DISKS=()

    for disk in /dev/disk*; do
        # Only match whole-disk devices (e.g. /dev/disk4), not partitions
        if [[ "$disk" =~ ^/dev/disk[0-9]+$ ]]; then
            info=$(diskutil info "$disk" 2>/dev/null || true)
            [ -z "$info" ] && continue

            # Skip virtual/synthesized disks (APFS containers, disk images)
            is_virtual=$(echo "$info" | grep "Virtual:" | awk '{print $2}')
            [ "$is_virtual" = "Yes" ] && continue

            protocol=$(echo "$info" | grep "Protocol:" | awk '{print $2,$3}')
            removable=$(echo "$info" | grep "Removable Media:" | awk '{print $2}')
            location=$(echo "$info" | grep "Device Location:" | awk '{print $2}')
            name=$(echo "$info" | grep "Device / Media Name:" | sed 's/.*: *//')
            size=$(echo "$info" | grep "Disk Size:" | sed 's/.*: *//' | sed 's/ (.*//')

            # A disk is a candidate if ANY of these are true:
            #   - Protocol contains "USB"
            #   - Protocol is "Secure Digital" (built-in SD reader)
            #   - Device Location is "External"
            #   - Removable Media is "Removable" (excluding system disk)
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

# Interactive disk selection. Calls detect_external_disks(), prompts user,
# validates choice, and stores result in SELECTED_DISK.
# Returns 0 on success, 1 on failure.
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

    # Safety: refuse to operate on the system disk
    if [ "$SELECTED_DISK" = "/dev/disk0" ] || [ "$SELECTED_DISK" = "/dev/disk1" ]; then
        echo "ERROR: $SELECTED_DISK appears to be the system disk. Aborting."
        return 1
    fi

    return 0
}
