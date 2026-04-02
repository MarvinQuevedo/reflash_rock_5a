#!/bin/bash
# ===========================================================================
# lib_platform.sh - Cross-platform helpers for macOS and Linux
# ===========================================================================
#
# Detects the current OS and provides unified functions for:
#   - Getting local IP address
#   - Unmounting disks
#   - Ejecting disks
#   - Getting disk size in bytes
#   - Getting the optimal write device (raw on macOS, direct on Linux)
#   - Installing packages
#
# Compatible with bash 3.x (macOS) and bash 4+ (Linux).
#
# Exports:
#   OS_TYPE          - "macos" or "linux"
#   get_local_ip()   - Print the primary local IPv4 address
#   unmount_disk()   - Unmount all partitions of a disk
#   eject_disk()     - Safely eject a disk
#   get_raw_disk()   - Get the fast-write device path
#   get_disk_size()  - Get disk size in bytes
#   show_disk_info() - Print disk details
#   install_pkg()    - Install a package using the system package manager
# ===========================================================================

# Detect OS
case "$(uname -s)" in
    Darwin) OS_TYPE="macos" ;;
    Linux)  OS_TYPE="linux" ;;
    *)      echo "Unsupported OS: $(uname -s)"; exit 1 ;;
esac

# Get the primary local IPv4 address on the LAN.
get_local_ip() {
    if [ "$OS_TYPE" = "macos" ]; then
        ipconfig getifaddr en0 2>/dev/null || \
        ipconfig getifaddr en1 2>/dev/null || \
        echo ""
    else
        # Linux: prefer ip route, fallback to hostname
        ip route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+' || \
        hostname -I 2>/dev/null | awk '{print $1}' || \
        echo ""
    fi
}

# Unmount all partitions of a disk.
# Usage: unmount_disk /dev/disk4  (or /dev/sdb)
unmount_disk() {
    local disk="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        diskutil unmountDisk "$disk"
    else
        # Unmount all mounted partitions of this disk
        for part in "${disk}"*; do
            if mountpoint -q "$(findmnt -n -o TARGET "$part" 2>/dev/null)" 2>/dev/null; then
                echo "  Unmounting $part..."
                sudo umount "$part" 2>/dev/null || true
            fi
        done
        # Also try udisksctl if available
        if command -v udisksctl &>/dev/null; then
            for part in "${disk}"[0-9]*; do
                udisksctl unmount -b "$part" 2>/dev/null || true
            done
        fi
    fi
}

# Eject a disk safely.
eject_disk() {
    local disk="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        diskutil eject "$disk" 2>/dev/null || true
    else
        sudo eject "$disk" 2>/dev/null || \
        udisksctl power-off -b "$disk" 2>/dev/null || true
    fi
}

# Get the optimal write device. macOS has /dev/rdiskN (raw, faster).
# Linux uses /dev/sdX directly.
get_raw_disk() {
    local disk="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        echo "$disk" | sed 's|/dev/disk|/dev/rdisk|'
    else
        echo "$disk"
    fi
}

# Get disk size in bytes.
get_disk_size() {
    local disk="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        diskutil info "$disk" | grep "Disk Size:" | grep -oE '[0-9]+ Bytes' | awk '{print $1}'
    else
        lsblk -b -n -d -o SIZE "$disk" 2>/dev/null || \
        blockdev --getsize64 "$disk" 2>/dev/null || echo "0"
    fi
}

# Print human-readable disk information.
show_disk_info() {
    local disk="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        diskutil info "$disk" | grep -E "Device / Media Name:|Disk Size:|Protocol:|Content" | sed 's/^/  /'
    else
        echo "  Device: $disk"
        lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL -n -d "$disk" 2>/dev/null | sed 's/^/  /'
        echo ""
        lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL -n "$disk" 2>/dev/null | sed 's/^/  /'
    fi
}

# Install a package using the appropriate package manager.
# Usage: install_pkg xz
install_pkg() {
    local pkg="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        brew install "$pkg"
    else
        if command -v apt-get &>/dev/null; then
            sudo apt-get install -y "$pkg"
        elif command -v dnf &>/dev/null; then
            sudo dnf install -y "$pkg"
        elif command -v pacman &>/dev/null; then
            sudo pacman -S --noconfirm "$pkg"
        else
            echo "ERROR: Could not find a package manager. Install '$pkg' manually."
            return 1
        fi
    fi
}

# Get the ARP/neighbor MAC address for an IP.
get_mac_for_ip() {
    local ip="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        arp -a | grep "($ip)" | head -1 | grep -oE '([0-9a-f]{1,2}:){5}[0-9a-f]{1,2}' || echo "unknown"
    else
        ip neigh show "$ip" 2>/dev/null | grep -oE '([0-9a-f]{2}:){5}[0-9a-f]{2}' | head -1 || \
        arp -a 2>/dev/null | grep "($ip)" | head -1 | grep -oE '([0-9a-f]{1,2}:){5}[0-9a-f]{1,2}' || echo "unknown"
    fi
}

# Get all ARP entries on the local subnet, one IP per line.
get_arp_ips() {
    local subnet_prefix="$1"
    if [ "$OS_TYPE" = "macos" ]; then
        arp -a | grep -v "incomplete" | grep -oE '\([0-9.]+\)' | tr -d '()' | grep "^${subnet_prefix}\."
    else
        ip neigh show 2>/dev/null | grep -oE '^[0-9.]+' | grep "^${subnet_prefix}\." || \
        arp -a 2>/dev/null | grep -v "incomplete" | grep -oE '\([0-9.]+\)' | tr -d '()' | grep "^${subnet_prefix}\."
    fi
}
