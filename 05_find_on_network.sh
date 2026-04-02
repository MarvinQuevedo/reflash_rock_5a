#!/bin/bash
# ===========================================================================
# 05_find_on_network.sh - Find the Rock 5A on the local network
# ===========================================================================
#
# Cross-platform (macOS + Linux) network scanner that:
#   1. Parallel ping sweep to discover live hosts on the local subnet
#   2. Per-host async: check SSH :22 and immediately start credential probe in the same worker
#   3. First successful login (FOUND) writes probe_winner.txt; other workers stop probing
#
# Usage:
#   ./05_find_on_network.sh
#
# On first successful SSH login, the line is copied to .05_find_last_success next to
# this script (mode 600) for your reference; tmp probe_winner.txt is removed on exit.
#
# Requirements: bash, ssh, nc (netcat)
# Optional:     sshpass (for auto credential testing), fping or nmap (faster discovery)
# ===========================================================================

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib_platform.sh"

SSH_TIMEOUT=3
PING_TIMEOUT=1
# Parallel ping jobs (254 at once can thrash macOS; 128 keeps ~1s wall time, less fork load)
PING_PARALLEL=128
TMPDIR_SCAN=$(mktemp -d)
trap 'rm -rf "$TMPDIR_SCAN"' EXIT

# Build $TMPDIR_SCAN/mac_table.txt as "IP<TAB>MAC" (one full ARP/neigh read).
build_mac_table() {
    : > "$TMPDIR_SCAN/mac_table.txt"
    if [ "$OS_TYPE" = "macos" ]; then
        arp -a 2>/dev/null | sed -n 's/.*(\([0-9.]*\)) at \([0-9a-fA-F:]*\) .*/\1\t\2/p' >> "$TMPDIR_SCAN/mac_table.txt"
    else
        ip neigh show 2>/dev/null | awk '/^[0-9.]+ / && /lladdr/ { print $1 "\t" $5 }' >> "$TMPDIR_SCAN/mac_table.txt"
        arp -a 2>/dev/null | sed -n 's/.*(\([0-9.]*\)) at \([0-9a-fA-F:]*\) .*/\1\t\2/p' >> "$TMPDIR_SCAN/mac_table.txt"
    fi
    sort -u -o "$TMPDIR_SCAN/mac_table.txt" "$TMPDIR_SCAN/mac_table.txt" 2>/dev/null || true
}

mac_for_ip_cached() {
    local ip="$1"
    local m
    m=$(awk -v ip="$ip" -F'\t' '$1 == ip { print $2; exit }' "$TMPDIR_SCAN/mac_table.txt" 2>/dev/null) || true
    [ -n "$m" ] && echo "$m" || echo "unknown"
}

echo "========================================="
echo "  Find Rock 5A on Local Network"
echo "  (OS: $OS_TYPE)"
echo "========================================="
echo ""

# --- Detect local subnet ---
LOCAL_IP=$(get_local_ip)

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
# Phase 1: Parallel ping sweep
# =====================================================================
echo "[Phase 1/2] Ping sweep - discovering live hosts..."

if command -v fping &>/dev/null; then
    echo "  Using fping (install: brew install fping / apt install fping)."
    while read -r ip; do
        [ -z "$ip" ] && continue
        echo "$ip" > "$TMPDIR_SCAN/ping_${ip##*.}"
    done < <(fping -a -q -g "${SUBNET_PREFIX}.1" "${SUBNET_PREFIX}.254" 2>/dev/null)
elif command -v nmap &>/dev/null; then
    echo "  Using nmap -sn (parallel ping scan)."
    while IFS= read -r line; do
        ip=""
        if [[ "$line" =~ \(([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})\) ]]; then
            ip="${BASH_REMATCH[1]}"
        elif [[ "$line" =~ Host:[[:space:]]+([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})[[:space:]] ]]; then
            ip="${BASH_REMATCH[1]}"
        fi
        [ -n "$ip" ] && echo "$ip" > "$TMPDIR_SCAN/ping_${ip##*.}"
    done < <(nmap -sn -T4 --max-retries 1 --host-timeout 2s -oG - "${SUBNET_PREFIX}.0/24" 2>/dev/null | grep "Status: Up")
else
    echo "  Using parallel ping (max $PING_PARALLEL workers; install fping for a quicker sweep)."
    export SUBNET_PREFIX PING_TIMEOUT TMPDIR_SCAN
    seq 1 254 | xargs -P "$PING_PARALLEL" -n 1 bash -c '
        i="$1"
        ping -c 1 -W "$PING_TIMEOUT" "${SUBNET_PREFIX}.$i" &>/dev/null && echo "${SUBNET_PREFIX}.$i" > "$TMPDIR_SCAN/ping_$i"
    ' _
fi
echo "  Ping sweep complete."
echo ""

# Collect IPs from ping results + ARP/neighbor table (local subnet only)
{
    cat "$TMPDIR_SCAN"/ping_* 2>/dev/null
    get_arp_ips "$SUBNET_PREFIX"
} | sort -t. -k4 -n | uniq | grep -v "^${LOCAL_IP}$" | grep -v '\.255$' > "$TMPDIR_SCAN/live_ips.txt" || true

LIVE_IPS=()
while read -r ip; do
    LIVE_IPS+=("$ip")
done < "$TMPDIR_SCAN/live_ips.txt"

echo "  Live hosts on ${SUBNET_PREFIX}.x: ${#LIVE_IPS[@]}"
echo ""
build_mac_table
for ip in "${LIVE_IPS[@]}"; do
    mac=$(mac_for_ip_cached "$ip")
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
# Phase 2+3: SSH port check + probe (async per IP; first FOUND stops other probes)
# =====================================================================
echo "[Phase 2+3] SSH: check port 22 and probe credentials in parallel (first success stops the rest)..."
echo ""

CREDENTIALS=(
    "radxa:radxa:Radxa Official"
    "root:1234:Armbian"
    "root:dietpi:DietPi"
    "rock:rock:Radxa (alt)"
)

HAS_SSHPASS=false
command -v sshpass &>/dev/null && HAS_SSHPASS=true

PROBE_WINNER="$TMPDIR_SCAN/probe_winner.txt"
WINNER_LOCK="$TMPDIR_SCAN/.probe_winner_lock"

probe_already_found() {
    [ -f "$PROBE_WINNER" ]
}

# First successful FOUND wins; others stop further attempts when they see PROBE_WINNER.
record_found_and_maybe_set_winner() {
    local line="$1"
    local result_file="$2"
    echo "$line" > "$result_file"
    if mkdir "$WINNER_LOCK" 2>/dev/null; then
        printf '%s\n' "$line" > "$PROBE_WINNER"
    fi
}

probe_host() {
    local ip="$1"
    local result_file="$TMPDIR_SCAN/result_$(echo "$ip" | tr '.' '_')"

    if probe_already_found; then
        return 0
    fi

    # Try key-based auth first (one SSH round-trip for probe + info)
    echo "  [$ip] Trying key-based auth (root)..."
    local info
    if info=$(ssh -o StrictHostKeyChecking=no \
           -o UserKnownHostsFile=/dev/null \
           -o ConnectTimeout="$SSH_TIMEOUT" \
           -o LogLevel=ERROR \
           -o BatchMode=yes \
           "root@$ip" "hostname; uname -a; cat /proc/device-tree/model 2>/dev/null || true" 2>/dev/null); then

        echo "  [$ip] -> Key-based auth SUCCESS"
        record_found_and_maybe_set_winner "FOUND|$ip|root|(ssh-key)|Key Auth|$info" "$result_file"
        return 0
    fi
    echo "  [$ip] -> Key auth denied"

    if probe_already_found; then
        return 0
    fi

    if [ "$HAS_SSHPASS" = true ]; then
        for cred in "${CREDENTIALS[@]}"; do
            if probe_already_found; then
                return 0
            fi
            IFS=':' read -r user pass os_name <<< "$cred"
            echo "  [$ip] Trying $user / $pass ($os_name)..."

            if info=$(sshpass -p "$pass" ssh -o StrictHostKeyChecking=no \
                -o UserKnownHostsFile=/dev/null \
                -o ConnectTimeout="$SSH_TIMEOUT" \
                -o LogLevel=ERROR \
                "$user@$ip" \
                "hostname; uname -a; cat /proc/device-tree/model 2>/dev/null || true" 2>/dev/null); then

                echo "  [$ip] -> SUCCESS with $user / $pass"
                record_found_and_maybe_set_winner "FOUND|$ip|$user|$pass|$os_name|$info" "$result_file"
                return 0
            fi
            echo "  [$ip] -> Failed $user / $pass"
        done
        if probe_already_found; then
            return 0
        fi
        echo "  [$ip] -> No known credentials worked"
    else
        if probe_already_found; then
            return 0
        fi
        echo "  [$ip] -> sshpass not installed, cannot test passwords"
        echo "  [$ip]    Try: ssh radxa@$ip  or  ssh root@$ip"
        echo "MANUAL|$ip" > "$result_file"
    fi
}

# Each worker: nc :22 then immediately probe_host (no wait for all nc to finish).
ssh_port_then_probe() {
    local ip="$1"
    if nc -z -w "$SSH_TIMEOUT" "$ip" 22 2>/dev/null; then
        echo "$ip" > "$TMPDIR_SCAN/ssh_$(echo "$ip" | tr '.' '_')"
        echo "    $ip  -> port 22 OPEN"
        probe_host "$ip"
    else
        echo "    $ip  -> port 22 closed"
    fi
}

# Kill a PID and its descendants so nc/ssh children do not keep running after we abort.
kill_process_tree() {
    local pid="$1"
    [ -z "$pid" ] && return 0
    local c
    if command -v pgrep &>/dev/null; then
        for c in $(pgrep -P "$pid" 2>/dev/null); do
            kill_process_tree "$c"
        done
    fi
    kill "$pid" 2>/dev/null || true
}

SCAN_WORKER_PIDS=()
for ip in "${LIVE_IPS[@]}"; do
    ssh_port_then_probe "$ip" &
    SCAN_WORKER_PIDS+=($!)
done

# Do not block on a full `wait` once we have a winner: stop other workers (slow nc, extra ssh).
while true; do
    all_done=true
    for pid in "${SCAN_WORKER_PIDS[@]}"; do
        if kill -0 "$pid" 2>/dev/null; then
            all_done=false
            break
        fi
    done
    if [ "$all_done" = true ]; then
        break
    fi
    if probe_already_found; then
        echo "  Stopping remaining host checks (device already found)..."
        for pid in "${SCAN_WORKER_PIDS[@]}"; do
            kill_process_tree "$pid"
        done
        break
    fi
    sleep 0.1
done

for pid in "${SCAN_WORKER_PIDS[@]}"; do
    wait "$pid" 2>/dev/null || true
done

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
if [ -f "$PROBE_WINNER" ]; then
    echo "  (First successful login recorded; other hosts skipped remaining credential attempts.)"
    cp "$PROBE_WINNER" "$SCRIPT_DIR/.05_find_last_success" 2>/dev/null || true
    chmod 600 "$SCRIPT_DIR/.05_find_last_success" 2>/dev/null || true
fi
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
        if [ "$OS_TYPE" = "macos" ]; then
            echo "    brew install esolitos/ipa/sshpass"
        else
            echo "    sudo apt install sshpass    # Debian/Ubuntu"
            echo "    sudo dnf install sshpass    # Fedora"
            echo "    sudo pacman -S sshpass      # Arch"
        fi
        echo ""
    fi
fi
