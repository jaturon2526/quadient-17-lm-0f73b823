#!/bin/bash
# Allow only listed client IPs/subnets to reach the License Manager ports published by Docker.
# Docker-published ports bypass ufw, so rules go into a chain jumped to from DOCKER-USER.
# Matching uses the original (host) destination port, so 8090 means host port 8090.
#   sudo ./firewall-lm.sh apply     (re)create rules from LM_ALLOW_CIDRS / LM_FILTER_PORTS in .env
#   sudo ./firewall-lm.sh remove    delete all rules (everything allowed again)
#   sudo ./firewall-lm.sh status    show current rules and packet counters
#   sudo ./firewall-lm.sh install   apply now and re-apply after every boot / docker restart (systemd)
#   sudo ./firewall-lm.sh uninstall remove the systemd unit and the rules
# Traffic from the docker host itself (127.0.0.1, check-license.sh) is never filtered.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

CHAIN=LM-0F73B823
UNIT=lm-0f73b823-firewall.service

env_value() {   # read KEY from .env (environment wins), strip quotes
    local key=$1 v
    v="${!key:-}"
    if [ -z "$v" ] && [ -f .env ]; then
        v=$(sed -n "s/^${key}=//p" .env | tail -1 | tr -d '\r')
        v="${v#\"}"; v="${v%\"}"; v="${v#\'}"; v="${v%\'}"
    fi
    printf '%s' "$v"
}

need_root() { [ "$(id -u)" -eq 0 ] || { echo "Run with sudo" >&2; exit 1; }; }

remove_rules() {
    while iptables -D DOCKER-USER -j "$CHAIN" 2>/dev/null; do :; done
    iptables -F "$CHAIN" 2>/dev/null || true
    iptables -X "$CHAIN" 2>/dev/null || true
}

apply_rules() {
    local cidrs ports cidr port
    cidrs=$(env_value LM_ALLOW_CIDRS | tr ',' ' ')
    ports=$(env_value LM_FILTER_PORTS)
    ports=${ports:-"9961 9962 9963 8090"}
    if [ -z "${cidrs// /}" ]; then
        echo "LM_ALLOW_CIDRS is empty in .env -> no filtering (removing any existing rules)"
        remove_rules
        return
    fi
    iptables -N DOCKER-USER 2>/dev/null || true
    iptables -N "$CHAIN" 2>/dev/null || iptables -F "$CHAIN"
    for port in $ports; do
        for cidr in $cidrs; do
            iptables -A "$CHAIN" -p tcp -s "$cidr" -m conntrack --ctorigdstport "$port" -j RETURN
        done
        iptables -A "$CHAIN" -p tcp -m conntrack --ctstate NEW --ctorigdstport "$port" \
            -j REJECT --reject-with tcp-reset
    done
    iptables -C DOCKER-USER -j "$CHAIN" 2>/dev/null || iptables -I DOCKER-USER 1 -j "$CHAIN"
    echo "Applied: ports [$ports] allowed from [$cidrs]"
}

case "${1:-}" in
    apply)   need_root; apply_rules ;;
    remove)  need_root; remove_rules; echo "Removed $CHAIN" ;;
    status)  need_root; iptables -L DOCKER-USER -n --line-numbers | head -5
             iptables -L "$CHAIN" -n -v 2>/dev/null || echo "$CHAIN not present (no filtering)" ;;
    install)
        need_root
        cat > "/etc/systemd/system/$UNIT" <<EOF
[Unit]
Description=Allowlist for Inspire License Manager 0f73b823 ports (DOCKER-USER)
After=docker.service
PartOf=docker.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$PWD/firewall-lm.sh apply
ExecStop=$PWD/firewall-lm.sh remove

[Install]
WantedBy=docker.service
EOF
        systemctl daemon-reload
        systemctl enable --now "$UNIT"
        systemctl restart "$UNIT"
        echo "Installed $UNIT" ;;
    uninstall)
        need_root
        systemctl disable --now "$UNIT" 2>/dev/null || true
        rm -f "/etc/systemd/system/$UNIT"; systemctl daemon-reload
        remove_rules; echo "Uninstalled $UNIT" ;;
    *)  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
