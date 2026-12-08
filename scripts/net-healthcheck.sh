#!/bin/bash
# Network health check for macOS.
# Diagnoses "Wi-Fi is connected but nothing works" (typically after waking from sleep)
# by checking each layer: Wi-Fi link -> IP/DHCP -> route -> gateway -> internet -> DNS -> HTTP.
#
# Usage:
#   net-healthcheck.sh          Run diagnostics only (no changes)
#   net-healthcheck.sh --fix    Run diagnostics, then try recovery steps in order and re-check
#                               (flush DNS cache -> renew DHCP -> toggle Wi-Fi). Requires sudo for some steps.
set -uo pipefail

TIMEOUT=5
FIX=false

for arg in "$@"; do
    case "$arg" in
        --fix) FIX=true ;;
        -h | --help)
            sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 2
            ;;
    esac
done

if [[ -t 1 ]]; then
    C_OK=$'\033[32m' C_NG=$'\033[31m' C_WARN=$'\033[33m' C_DIM=$'\033[2m' C_BOLD=$'\033[1m' C_RESET=$'\033[0m'
else
    C_OK='' C_NG='' C_WARN='' C_DIM='' C_BOLD='' C_RESET=''
fi

FAILED=()
WARNED=()

ok() { echo "  ${C_OK}[OK]${C_RESET}   $*"; }
ng() {
    echo "  ${C_NG}[NG]${C_RESET}   $1"
    FAILED+=("$2")
}
warn() {
    echo "  ${C_WARN}[WARN]${C_RESET} $1"
    WARNED+=("$2")
}
info() { echo "  ${C_DIM}$*${C_RESET}"; }
section() { echo; echo "${C_BOLD}== $* ==${C_RESET}"; }

# Run a command with a timeout (macOS has no coreutils `timeout` by default).
with_timeout() {
    local secs="$1"
    shift
    "$@" &
    local pid=$!
    (sleep "$secs" && kill -9 "$pid" 2>/dev/null) &
    local watcher=$!
    wait "$pid" 2>/dev/null
    local rc=$?
    kill "$watcher" 2>/dev/null
    wait "$watcher" 2>/dev/null
    return "$rc"
}

wifi_device() {
    networksetup -listallhardwareports |
        awk '/Hardware Port: (Wi-Fi|AirPort)/ { getline; print $2; exit }'
}

run_checks() {
    FAILED=()
    WARNED=()

    WIFI_IF="$(wifi_device)"
    if [[ -z "$WIFI_IF" ]]; then
        echo "Wi-Fi interface not found" >&2
        exit 1
    fi

    # ---------------------------------------------------------------- Wi-Fi link
    section "Wi-Fi link ($WIFI_IF)"
    if networksetup -getairportpower "$WIFI_IF" | grep -q ': On'; then
        ok "Wi-Fi power is on"
    else
        ng "Wi-Fi power is off" wifi_off
    fi

    if ifconfig "$WIFI_IF" 2>/dev/null | grep -q 'status: active'; then
        ok "Interface status is active"
    else
        ng "Interface is not active (not associated with an access point)" wifi_inactive
    fi

    local ssid
    ssid="$(ipconfig getsummary "$WIFI_IF" 2>/dev/null | awk -F ' SSID : ' '/ SSID : /{print $2; exit}')"
    [[ -n "$ssid" ]] && info "SSID: $ssid"

    # ---------------------------------------------------------------- IP / DHCP
    section "IP address / DHCP"
    local ip
    ip="$(ipconfig getifaddr "$WIFI_IF" 2>/dev/null || true)"
    if [[ -z "$ip" ]]; then
        ng "No IPv4 address on $WIFI_IF" no_ip
    elif [[ "$ip" == 169.254.* ]]; then
        ng "Self-assigned address $ip (DHCP failed)" no_ip
    else
        ok "IPv4 address: $ip"
        local lease
        lease="$(ipconfig getpacket "$WIFI_IF" 2>/dev/null | awk -F ' = ' '/lease_time/{print $2}')"
        [[ -n "$lease" ]] && info "DHCP lease_time: $lease"
    fi

    # ---------------------------------------------------------------- Routing
    section "Routing"
    local route gw route_if
    route="$(route -n get default 2>/dev/null || true)"
    gw="$(awk '/gateway:/{print $2}' <<<"$route")"
    route_if="$(awk '/interface:/{print $2}' <<<"$route")"
    if [[ -z "$route_if" ]]; then
        ng "No default route" no_route
    else
        ok "Default route: ${gw:-(none)} via $route_if"
        if [[ "$route_if" != "$WIFI_IF" ]]; then
            warn "Default route goes through $route_if, not $WIFI_IF (VPN / security agent?)" route_other_if
        fi
    fi

    local wifi_gw
    wifi_gw="$(ipconfig getoption "$WIFI_IF" router 2>/dev/null || true)"
    [[ -n "$wifi_gw" && "$wifi_gw" != "$gw" ]] && info "DHCP router on $WIFI_IF: $wifi_gw"

    local tunnels
    tunnels="$(ifconfig | awk '/^utun[0-9]+:/{name=$1} /inet /{if(name!=""){print name" "$2}} /^[a-z]/{if($1 !~ /^utun/) name=""}' | tr -d ':' || true)"
    if [[ -n "$tunnels" ]]; then
        info "Tunnel interfaces with IPv4 (VPN etc.):"
        while read -r line; do info "  $line"; done <<<"$tunnels"
    fi

    # ---------------------------------------------------------------- Gateway
    section "Gateway"
    local target_gw="${wifi_gw:-$gw}"
    if [[ -z "$target_gw" ]]; then
        ng "Gateway unknown" no_gateway
    else
        if ping -c 2 -t 3 -q "$target_gw" >/dev/null 2>&1; then
            ok "Ping to gateway $target_gw"
        else
            local arp_entry
            arp_entry="$(arp -n "$target_gw" 2>/dev/null || true)"
            if grep -q 'incomplete\|no entry' <<<"$arp_entry"; then
                ng "Gateway $target_gw unreachable (no ARP entry)" gateway_unreachable
            else
                warn "Gateway $target_gw does not answer ping but ARP resolved (ICMP may be blocked)" gateway_noping
            fi
            info "$arp_entry"
        fi
    fi

    # ---------------------------------------------------------------- Internet (no DNS)
    section "Internet (IP direct, no DNS)"
    local inet_ok=false
    for host in 1.1.1.1 8.8.8.8; do
        if ping -c 2 -t 3 -q "$host" >/dev/null 2>&1; then
            ok "Ping to $host"
            inet_ok=true
        else
            warn "Ping to $host failed" ping_fail
        fi
    done
    if nc -z -G 3 1.1.1.1 443 >/dev/null 2>&1; then
        ok "TCP connect to 1.1.1.1:443"
        inet_ok=true
    else
        warn "TCP connect to 1.1.1.1:443 failed" tcp_fail
    fi
    $inet_ok || ng "Cannot reach the internet by IP" no_internet

    # ---------------------------------------------------------------- DNS
    section "DNS"
    local resolvers
    resolvers="$(scutil --dns 2>/dev/null | awk '/^resolver #1/{f=1} f && /nameserver\[/{print $3} /^resolver #2/{exit}' | tr '\n' ' ')"
    info "Primary resolvers: ${resolvers:-(none)}"

    local sys_answer
    sys_answer="$(with_timeout "$TIMEOUT" dscacheutil -q host -a name www.apple.com 2>/dev/null | awk '/ip_address:/{print $2; exit}')"
    if [[ -n "$sys_answer" ]]; then
        ok "System resolver (mDNSResponder): www.apple.com -> $sys_answer"
    else
        ng "System resolver failed to resolve www.apple.com" dns_system
    fi

    local ns
    for ns in $resolvers; do
        if dig +time=2 +tries=1 +short "@$ns" www.apple.com A 2>/dev/null | grep -qE '^[0-9.]+$'; then
            ok "Configured DNS server $ns answers"
        else
            warn "Configured DNS server $ns does not answer" dns_configured
        fi
    done

    if dig +time=2 +tries=1 +short @1.1.1.1 www.apple.com A 2>/dev/null | grep -qE '^[0-9.]+$'; then
        ok "Public DNS 1.1.1.1 answers"
    else
        warn "Public DNS 1.1.1.1 does not answer (UDP 53 may be blocked)" dns_public
    fi

    if pgrep -x mDNSResponder >/dev/null; then
        ok "mDNSResponder is running"
    else
        ng "mDNSResponder is not running" mdns_down
    fi

    # ---------------------------------------------------------------- HTTP
    section "HTTP(S)"
    local body
    body="$(curl -sS --max-time "$TIMEOUT" http://captive.apple.com/hotspot-detect.html 2>/dev/null || true)"
    if grep -q 'Success' <<<"$body"; then
        ok "Captive portal check (captive.apple.com)"
    elif [[ -n "$body" ]]; then
        warn "captive.apple.com returned unexpected content (captive portal login required?)" captive
    else
        ng "HTTP to captive.apple.com failed" http_fail
    fi

    local code
    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" https://www.google.com/generate_204 2>/dev/null || true)"
    if [[ "$code" == "204" ]]; then
        ok "HTTPS to www.google.com (via DNS)"
    else
        ng "HTTPS to www.google.com failed (code: ${code:-none})" https_fail
    fi

    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" https://1.1.1.1/ 2>/dev/null || true)"
    if [[ "$code" =~ ^[23] ]]; then
        ok "HTTPS to 1.1.1.1 (no DNS)"
    else
        ng "HTTPS to 1.1.1.1 failed (code: ${code:-none})" https_ip_fail
    fi

    # ---------------------------------------------------------------- Proxy / filters
    section "Proxy / network extensions"
    local proxies
    proxies="$(scutil --proxy 2>/dev/null | awk '/(HTTP|HTTPS|SOCKS|ProxyAutoConfig)Enable : 1/{print $1}' | tr '\n' ' ')"
    if [[ -n "$proxies" ]]; then
        warn "Proxy enabled: $proxies" proxy
        scutil --proxy | grep -E 'Proxy :|Port :|URLString' | sed 's/^/    /'
    else
        ok "No system proxy"
    fi

    local exts
    exts="$(systemextensionsctl list 2>/dev/null | grep -i 'activated enabled' | grep -iE 'network|filter|vpn|proxy|tunnel' || true)"
    if [[ -n "$exts" ]]; then
        info "Active network-related system extensions (common culprits after sleep):"
        while read -r line; do info "  $line"; done <<<"$exts"
    fi
}

has() {
    local key="$1" f
    for f in "${FAILED[@]:-}" "${WARNED[@]:-}"; do
        [[ "$f" == "$key" ]] && return 0
    done
    return 1
}

diagnose() {
    section "Diagnosis"
    if [[ ${#FAILED[@]} -eq 0 ]]; then
        echo "  ${C_OK}All critical checks passed.${C_RESET}"
        [[ ${#WARNED[@]} -gt 0 ]] && echo "  (Some warnings above; usually harmless.)"
        return 0
    fi

    if has wifi_off || has wifi_inactive; then
        echo "  - Wi-Fi link is down. Toggle Wi-Fi or reconnect to the network."
    elif has no_ip; then
        echo "  - DHCP failed. Try: sudo ipconfig set $WIFI_IF DHCP  (or --fix)"
    elif has no_route || has gateway_unreachable; then
        echo "  - Associated but cannot reach the router. Toggle Wi-Fi; if it persists, the AP/driver state is stuck."
    elif has no_internet; then
        if has route_other_if; then
            echo "  - Traffic is routed to a VPN/tunnel that is not working. Reconnect or quit the VPN/security agent."
        else
            echo "  - Router is reachable but the internet is not. Problem is upstream, or a content filter is blocking traffic."
        fi
    elif has dns_system || has https_fail; then
        if has https_ip_fail; then
            echo "  - HTTPS fails even without DNS. A proxy/content filter (network extension) is likely stuck."
            echo "    Try restarting the VPN/security agent listed above."
        else
            echo "  - IP connectivity is fine but DNS is broken. Flush DNS / restart mDNSResponder (or --fix)."
        fi
    elif has https_ip_fail || has http_fail; then
        echo "  - TCP/HTTP is blocked while ping works. Suspect a proxy or content filter extension."
    fi

    if has proxy; then
        echo "  - A system proxy is configured; verify it is reachable."
    fi
    return 1
}

attempt_fix() {
    section "Recovery"
    echo "  [1/3] Flushing DNS cache and restarting mDNSResponder (sudo)"
    sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder
    sleep 2
    run_checks >/dev/null
    if [[ ${#FAILED[@]} -eq 0 ]]; then echo "  ${C_OK}Recovered.${C_RESET}"; return 0; fi

    echo "  [2/3] Renewing DHCP lease on $WIFI_IF (sudo)"
    sudo ipconfig set "$WIFI_IF" DHCP
    sleep 5
    run_checks >/dev/null
    if [[ ${#FAILED[@]} -eq 0 ]]; then echo "  ${C_OK}Recovered.${C_RESET}"; return 0; fi

    echo "  [3/3] Toggling Wi-Fi power on $WIFI_IF"
    networksetup -setairportpower "$WIFI_IF" off
    sleep 3
    networksetup -setairportpower "$WIFI_IF" on
    echo "  Waiting for reconnection..."
    local i
    for i in $(seq 1 15); do
        sleep 2
        ipconfig getifaddr "$WIFI_IF" >/dev/null 2>&1 && break
    done
    sleep 3
    return 1
}

echo "${C_BOLD}Network health check${C_RESET}  $(date '+%Y-%m-%d %H:%M:%S')"
info "Last wake: $(pmset -g log 2>/dev/null | grep -E '^[0-9-]+ [0-9:]+ [+-][0-9]+ Wake ' | tail -1 | cut -c1-25)"

run_checks
if diagnose; then
    exit 0
fi

if $FIX; then
    if attempt_fix; then
        exit 0
    fi
    echo
    echo "${C_BOLD}Re-checking after recovery steps...${C_RESET}"
    run_checks
    diagnose && exit 0
    echo
    echo "  Still broken. Before rebooting, capture logs for root-cause analysis:"
    echo "    log show --last 10m --predicate 'subsystem == \"com.apple.network\" OR process == \"mDNSResponder\" OR process == \"configd\"' > ~/net-\$(date +%s).log"
fi
exit 1
