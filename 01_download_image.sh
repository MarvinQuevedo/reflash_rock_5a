#!/bin/bash
# ===========================================================================
# 01_download_image.sh - Download an OS image for the Rock 5A
# ===========================================================================
#
# Interactive menu to download official OS images from various sources:
#   - Radxa official (Debian, Ubuntu)
#   - Armbian (Debian, Ubuntu)
#   - DietPi
#   - Custom URL
#
# Images are saved to ./images/ with resume support via curl.
#
# Usage:
#   ./01_download_image.sh
#
# Requirements: curl, python3 (for GitHub API parsing)
# ===========================================================================

set -euo pipefail

DOWNLOAD_DIR="./images"
mkdir -p "$DOWNLOAD_DIR"

echo "========================================="
echo "  Download OS Image - Rock 5A 4GB"
echo "========================================="
echo ""
echo "Select operating system:"
echo ""
echo "  1) Debian (Radxa official) - Recommended"
echo "  2) Ubuntu (Radxa official)"
echo "  3) Armbian Debian"
echo "  4) Armbian Ubuntu"
echo "  5) DietPi"
echo "  6) Enter URL manually"
echo ""
read -rp "Option [1-6]: " option

# fetch_github_releases FILTER_KEYWORD
# Queries the radxa-build/rock-5a GitHub releases and prints matching assets.
# Output format: name|download_url|size_bytes (one per line)
fetch_github_releases() {
    local keyword="$1"
    curl -s "https://api.github.com/repos/radxa-build/rock-5a/releases" | \
        python3 -c "
import sys, json
releases = json.load(sys.stdin)
for r in releases:
    for a in r.get('assets', []):
        name = a['name'].lower()
        if '${keyword}' in name and name.endswith(('.img.xz', '.img.gz', '.img.zst')):
            print(f\"{a['name']}|{a['browser_download_url']}|{a['size']}\")
" 2>/dev/null || true
}

# select_from_releases RELEASE_INFO
# Presents a numbered menu of images and sets IMG_NAME and IMG_URL.
select_from_releases() {
    local release_info="$1"

    if [ -z "$release_info" ]; then
        echo ""
        echo "No releases found automatically."
        echo ""
        echo "Manual download from:"
        echo "  https://github.com/radxa-build/rock-5a/releases"
        echo "  https://docs.radxa.com/rock5/rock5a/download"
        echo ""
        echo "Place the downloaded file in: $DOWNLOAD_DIR/"
        exit 0
    fi

    echo ""
    echo "Available images:"
    echo ""
    i=1
    while IFS='|' read -r name url size; do
        size_mb=$((size / 1024 / 1024))
        echo "  $i) $name (${size_mb} MB)"
        i=$((i + 1))
    done <<< "$release_info"

    echo ""
    read -rp "Select image [1]: " img_choice
    img_choice=${img_choice:-1}

    SELECTED=$(echo "$release_info" | sed -n "${img_choice}p")
    IMG_NAME=$(echo "$SELECTED" | cut -d'|' -f1)
    IMG_URL=$(echo "$SELECTED" | cut -d'|' -f2)
}

case "$option" in
    1)
        echo ""
        echo "Fetching latest Debian release for Rock 5A..."
        RELEASE_INFO=$(fetch_github_releases "debian")
        select_from_releases "$RELEASE_INFO"
        ;;
    2)
        echo ""
        echo "Fetching latest Ubuntu release for Rock 5A..."
        RELEASE_INFO=$(fetch_github_releases "ubuntu")
        select_from_releases "$RELEASE_INFO"
        ;;
    3)
        echo ""
        echo "Armbian Debian for Rock 5A:"
        echo "  https://www.armbian.com/rock-5a/"
        echo ""
        IMG_URL="https://redirect.armbian.com/rock-5a/Bookworm_current"
        IMG_NAME="armbian_rock5a_debian_bookworm.img.xz"
        echo "URL: $IMG_URL"
        ;;
    4)
        echo ""
        echo "Armbian Ubuntu for Rock 5A:"
        echo "  https://www.armbian.com/rock-5a/"
        echo ""
        IMG_URL="https://redirect.armbian.com/rock-5a/Noble_current"
        IMG_NAME="armbian_rock5a_ubuntu_noble.img.xz"
        echo "URL: $IMG_URL"
        ;;
    5)
        echo ""
        echo "DietPi for Rock 5A:"
        echo "  https://dietpi.com/#downloadinfo"
        echo ""
        IMG_URL="https://dietpi.com/downloads/images/DietPi_Rock5A-ARMv8-Bookworm.img.xz"
        IMG_NAME="DietPi_Rock5A-ARMv8-Bookworm.img.xz"
        echo "URL: $IMG_URL"
        ;;
    6)
        echo ""
        read -rp "Enter download URL: " IMG_URL
        IMG_NAME=$(basename "$IMG_URL")
        ;;
    *)
        echo "Invalid option"
        exit 1
        ;;
esac

DEST="$DOWNLOAD_DIR/$IMG_NAME"

if [ -f "$DEST" ]; then
    echo ""
    echo "File already exists: $DEST"
    read -rp "Re-download? [y/N]: " redownload
    if [[ ! "$redownload" =~ ^[yY]$ ]]; then
        echo "Using existing file."
        exit 0
    fi
fi

echo ""
echo "Downloading: $IMG_NAME"
echo "Destination: $DEST"
echo ""

# Download with progress bar and resume support
curl -L -C - --progress-bar -o "$DEST" "$IMG_URL"

echo ""
echo "Download complete: $DEST"
echo ""

FILE_SIZE=$(ls -lh "$DEST" | awk '{print $5}')
echo "Size: $FILE_SIZE"
echo ""
echo "Next step: ./02_identify_sd.sh"
