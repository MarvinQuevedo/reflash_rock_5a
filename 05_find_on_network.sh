#!/bin/bash
# ===========================================================================
# 05_find_on_network.sh - Find the Rock 5A on the local network
# ===========================================================================
#
# After the first boot, this script scans the local network to find the
# Rock 5A's IP address. It does the following:
#
#   1. Parallel ping sweep to discover live hosts on the local subnet
#   2. Parallel SSH port scan on all discovered IPs
#   3. Parallel SSH credential probing with known default passwords
#
# All phases run concurrently where possible for speed.
#
# Usage:
#   ./05_find_on_network.sh
#
# Requirements: macOS with ssh, nc. Optional: sshpass, arp-scan, nmap
# ===========================================================================

set -uo pipefail

SSH_TIMEOUT=3
PING_TIMEOUT=1
TMPDIR_SCAN=$(mktemp -d)
trap 'rm -rf "$TMPDIR_SCAN"' EXIT

echo "========================================="
echo "  Find Rock 5A on Local Network"
echo "========================================="
echo ""

# --- Detect local subnet ---
LOCAL_IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || echo "")

if [ -z "$LOCAL_IP" ]; then
    echo "No network connection detected."
    echo "Check your WiFi or Ethernet connection."
    exit 1
fi

SUBNET_PREFIX=$(echo "$LOCAL_IP" | sed 's/\.[0-9]*$//')

echo "Your local IP:  $LOCAL_IP"
echo "Scanning range: ${SUBNET_PREFIX}.1-254"
echo ""

# =====================================================================
# Phase 1: Parallel ping sweep (only local subnet)
# =====================================================================
echo "[Phase 1/3] Ping sweep - discovering live hosts..."

for i in $(seq 1 254); do
    ( ping -c 1 -W "$PING_TIMEOUT" "${SUBNET_PREFIX}.$i" &>/dev/null && \
      echo "${SUBNET_PREFIX}.$i" > "$TMPDIR_SCAN/ping_$i" ) &
done
wait
echo "  Ping sweep complete."
echo ""

# Collect IPs: only from local subnet, exclude self/broadcast/multicast
LIVE_IPS=()
{
    # From ping results
    cat "$TMPDIR_SCAN"/ping_* 2>/dev/null
    # From ARP table - only entries matching our subnet
    arp -a | grep -v "incomplete" | grep -oE '\([0-9.]+\)' | tr -d '()' | grep "^${SUBNET_PREFIX}\."
} | sort -t. -k4 -n | uniq | grep -v "^${LOCAL_IP}$" | grep -v '\.255$' > "$TMPDIR_SCAN/live_ips.txt" || true

while read -r ip; do
    LIVE_IPS+=("$ip")
done < "$TMPDIR_SCAN/live_ips.txt"

echo "  Live hosts on ${SUBNET_PREFIX}.x: ${#LIVE_IPS[@]}"
echo ""
for ip in "${LIVE_IPS[@]}"; do
    mac=$(arp -a | grep "($ip)" | head -1 | grep -oE '([0-9a-f]{1,2}:){5}[0-9a-f]{1,2}' || echo "unknown")
    echo "    $ip  (MAC: $mac)"
done
echo ""

if [ "${#LIVE_IPS[@]}" -eq 0 ]; then
    echo "No devices found. Make sure the Rock 5A is:"
    echo "  - Powered on (USB-C 5V/3A)"
    echo "  - Connected via Ethernet"
    echo "  - Given enough time to boot (~1-2 minutes)"
    exit 1
fi

# =====================================================================
# Phase 2: Parallel SSH port scan
# =====================================================================
echo "[Phase 2/3] Checking SSH port (22) on ${#LIVE_IPS[@]} hosts in parallel..."
echo ""

for ip in "${LIVE_IPS[@]}"; do
    ( if nc -z -w "$SSH_TIMEOUT" "$ip" 22 2>/dev/null; then
          echo "$ip" > "$TMPDIR_SCAN/ssh_$(echo "$ip" | tr '.' '_')"
          echo "    $ip  -> port 22 OPEN"
      else
          echo "    $ip  -> port 22 closed"
      fi ) &
done
wait

SSH_HOSTS=()
for f in "$TMPDIR_SCAN"/ssh_*; do
    [ -f "$f" ] && SSH_HOSTS+=("$(cat "$f")")
done

echo ""

if [ "${#SSH_HOSTS[@]}" -eq 0 ]; then
    echo "  No hosts with SSH port open."
    echo ""
    echo "  The Rock 5A may still be booting (first boot can take 1-3 min)."
    echo "  Wait a moment and run this script again."
    exit 1
fi

echo "  ${#SSH_HOSTS[@]} host(s) with SSH open."
echo ""

# =====================================================================
# Phase 3: Parallel SSH credential probing
# =====================================================================
echo "[Phase 3/3] Probing SSH hosts with known credentials..."
echo ""

CREDENTIALS=(
    "radxa:radxa:Radxa Official"
    "root:1234:Armbian"
    "root:dietpi:DietPi"
    "rock:rock:Radxa (alt)"
)

HAS_SSHPASS=false
command -v sshpass &>/dev/null && HAS_SSHPASS=true

probe_host() {
    local ip="$1"
    local result_file="$TMPDIR_SCAN/result_$(echo "$ip" | tr '.' '_')"

    # Try key-based auth first
    echo "  [$ip] Trying key-based auth (root)..."
    if ssh -o StrictHostKeyChecking=no \
           -o UserKnownHostsFile=/dev/null \
           -o ConnectTimeout="$SSH_TIMEOUT" \
           -o LogLevel=ERROR \
           -o BatchMode=yes \
           "root@$ip" "hostname" &>/dev/null; then

        echo "  [$ip] -> Key-based auth SUCCESS"
        local info
        info=$(ssh -o StrictHostKeyChecking=no \
            -o UserKnownHostsFile=/dev/null \
            -o ConnectTimeout="$SSH_TIMEOUT" \
            -o LogLevel=ERROR \
            "root@$ip" "hostname; uname -a; cat /proc/device-tree/model 2>/dev/null || true" 2>/dev/null || echo "unknown")
        echo "FOUND|$ip|root|(ssh-key)|Key Auth|$info" > "$result_file"
        return 0
    fi
    echo "  [$ip] -> Key auth denied"

    if [ "$HAS_SSHPASS" = true ]; then
        for cred in "${CREDENTIALS[@]}"; do
            IFS=':' read -r user pass os_name <<< "$cred"
            echo "  [$ip] Trying $user / $pass ($os_name)..."

            local info
            if info=$(sshpass -p "$pass" ssh -o StrictHostKeyChecking=no \
                -o UserKnownHostsFile=/dev/null \
                -o ConnectTimeout="$SSH_TIMEOUT" \
                -o LogLevel=ERROR \
                "$user@$ip" \
                "hostname; uname -a; cat /proc/device-tree/model 2>/dev/null || true" 2>/dev/null); then

                echo "  [$ip] -> SUCCESS with $user / $pass"
                echo "FOUND|$ip|$user|$pass|$os_name|$info" > "$result_file"
                return 0
            fi
            echo "  [$ip] -> Failed $user / $pass"
        done
        echo "  [$ip] -> No known credentials worked"
    else
        echo "  [$ip] -> sshpass not installed, cannot test passwords"
        echo "  [$ip]    Try: ssh radxa@$ip  or  ssh root@$ip"
        echo "MANUAL|$ip" > "$result_file"
    fi
}

for ip in "${SSH_HOSTS[@]}"; do
    probe_host "$ip" &
done
wait

echo ""

# =====================================================================
# Results
# =====================================================================
FOUND_ANY=false

for f in "$TMPDIR_SCAN"/result_*; do
    [ -f "$f" ] || continue
    content=$(cat "$f")

    if [[ "$content" == FOUND\|* ]]; then
        FOUND_ANY=true
        IFS='|' read -r _ ip user pass os_name info <<< "$content"

        echo "==========================================="
        echo "  FOUND: $os_name device"
        echo "==========================================="
        echo ""
        echo "  IP:          $ip"
        echo "  Credentials: $user / $pass"
        echo "  OS:          $os_name"
        echo ""
        echo "  System info:"
        echo "$info" | sed 's/^/    /'
        echo ""
        echo "  Connect with:"
        echo "    ssh $user@$ip"
        echo ""

    elif [[ "$content" == MANUAL\|* ]]; then
        IFS='|' read -r _ ip <<< "$content"
        echo "  $ip - SSH open, try manually:"
        echo "    ssh radxa@$ip   (password: radxa)"
        echo "    ssh root@$ip    (password: 1234)"
        echo ""
    fi
done

if [ "$FOUND_ANY" = false ] && [ "${#SSH_HOSTS[@]}" -gt 0 ]; then
    echo "==========================================="
    echo "  Could not auto-identify the Rock 5A"
    echo "==========================================="
    echo ""
    echo "  Hosts with SSH open:"
    for ip in "${SSH_HOSTS[@]}"; do
        echo "    $ip"
    done
    echo ""
    echo "  Try connecting manually:"
    echo "    ssh radxa@<IP>   (password: radxa)"
    echo "    ssh root@<IP>    (password: 1234 for Armbian)"
    echo "    ssh root@<IP>    (password: dietpi for DietPi)"
    echo ""

    if [ "$HAS_SSHPASS" = false ]; then
        echo "  TIP: Install sshpass for automatic credential testing:"
        echo "    brew install esolitos/ipa/sshpass"
        echo ""
    fi
fi
