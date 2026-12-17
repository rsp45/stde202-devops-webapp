#!/usr/bin/env bash
set -Eeuo pipefail

on_error() {
    local status=$?
    printf '%s ERROR verification failed at line %s (exit %s)\n' "$(date -Is)" "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

log() { printf '%s %s\n' "$(date -Is)" "$*"; }
die() { log "ERROR $*" >&2; exit 1; }
require_command() { command -v "$1" >/dev/null 2>&1 || die "required command missing: $1"; }

[[ ${EUID} -eq 0 ]] || die "run verification as root to read protected deployment configuration"
for command_name in awk curl date dig grep hostname ping runuser sort ss ssh sshd systemctl tr ufw; do
    require_command "$command_name"
done

ENV_FILE=${APP_ENV_FILE:-/etc/webapp/.env}
[[ -r "$ENV_FILE" ]] || die "environment file unreadable: $ENV_FILE"
set -a
source "$ENV_FILE"
set +a
: "${APP_BIND_HOST:?APP_BIND_HOST is required}"
: "${APP_PORT:?APP_PORT is required}"
: "${NGINX_PORT:?NGINX_PORT is required}"
: "${HTTPS_PORT:?HTTPS_PORT is required}"
: "${SSH_PORT:?SSH_PORT is required}"
: "${MONITOR_HEALTH_URL:?MONITOR_HEALTH_URL is required}"
: "${DNS_TEST_PUBLIC_NAME:?DNS_TEST_PUBLIC_NAME is required}"
: "${DNS_TEST_LOOPBACK_NAME:?DNS_TEST_LOOPBACK_NAME is required}"

for port_value in "$APP_PORT" "$NGINX_PORT" "$HTTPS_PORT" "$SSH_PORT"; do
    [[ $port_value =~ ^[0-9]{1,5}$ ]] && (( port_value >= 1 && port_value <= 65535 )) || die "invalid port in $ENV_FILE: $port_value"
done

check_service() {
    systemctl is-active --quiet "$1" || die "service is not active: $1"
    log "PASS systemd $1 active"
}
check_service webapp.service
check_service nginx.service
check_service ssh.service
check_service cron.service

WSL_IP=$(hostname -I | awk '{ if (NF > 0) print $1 }')
[[ $WSL_IP =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || die "unable to determine WSL IPv4 address"
public_dns=$(dig +short "$DNS_TEST_PUBLIC_NAME" | awk 'NR == 1 && !address { address = $0 } END { print address }')
loopback_dns=$(dig +short "$DNS_TEST_LOOPBACK_NAME" | awk 'NR == 1 && !address { address = $0 } END { print address }')
[[ $public_dns == "$WSL_IP" ]] || die "$DNS_TEST_PUBLIC_NAME resolved to $public_dns, expected $WSL_IP"
[[ $loopback_dns == 127.0.0.1 ]] || die "$DNS_TEST_LOOPBACK_NAME resolved to $loopback_dns, expected 127.0.0.1"
log "PASS DNS $DNS_TEST_PUBLIC_NAME -> $public_dns"
log "PASS DNS $DNS_TEST_LOOPBACK_NAME -> $loopback_dns"

check_http() {
    local url=$1
    local status body
    status=$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' --max-time 5 "$url")
    [[ $status == 200 ]] || die "HTTP check returned $status for $url"
    body=$(curl -fsS --max-time 5 "$url")
    log "PASS HTTP $status $url response=$body"
}
check_http "http://127.0.0.1:${NGINX_PORT}/health"
check_http "http://${WSL_IP}:${NGINX_PORT}/health"

log "INFO ping 127.0.0.1"
ping -c 4 127.0.0.1
log "INFO ping $WSL_IP"
ping -c 4 "$WSL_IP"
log "INFO ping $DNS_TEST_PUBLIC_NAME"
ping -c 4 "$DNS_TEST_PUBLIC_NAME"
log "INFO ping $DNS_TEST_LOOPBACK_NAME"
ping -c 4 "$DNS_TEST_LOOPBACK_NAME"

log "INFO dig $DNS_TEST_LOOPBACK_NAME"
dig "$DNS_TEST_LOOPBACK_NAME"
log "INFO dig +short $DNS_TEST_PUBLIC_NAME"
dig +short "$DNS_TEST_PUBLIC_NAME"

listeners=$(ss -tulpn)
printf '%s\n' "$listeners"
grep -E "LISTEN.*127\.0\.0\.1:${APP_PORT}[[:space:]]" <<< "$listeners" >/dev/null || die "Gunicorn is not listening on 127.0.0.1:${APP_PORT}"
grep -E "LISTEN.*:${NGINX_PORT}[[:space:]]" <<< "$listeners" >/dev/null || die "Nginx is not listening on TCP port ${NGINX_PORT}"
grep -E "LISTEN.*:${SSH_PORT}[[:space:]]" <<< "$listeners" >/dev/null || die "SSH is not listening on TCP port ${SSH_PORT}"
log "PASS Nginx, loopback Gunicorn, and SSH listeners"

ufw status verbose
actual_rules=$(ufw status | awk '$2 == "ALLOW" || $3 == "ALLOW" { print $1 }' | sort -u)
expected_rules=$(printf '%s/tcp\n' "$SSH_PORT" "$NGINX_PORT" "$HTTPS_PORT" | sort -u)
[[ $actual_rules == "$expected_rules" ]] || die "UFW allowed rules differ from configured SSH, HTTP, and HTTPS ports: $actual_rules"
log "PASS UFW allows only ${SSH_PORT}/tcp, ${NGINX_PORT}/tcp, and ${HTTPS_PORT}/tcp"

sshd -t
sshd_effective=$(sshd -T)
password_auth=$(awk '$1 == "passwordauthentication" { value = $2 } END { print value }' <<< "$sshd_effective")
pubkey_auth=$(awk '$1 == "pubkeyauthentication" { value = $2 } END { print value }' <<< "$sshd_effective")
root_login=$(awk '$1 == "permitrootlogin" { value = $2 } END { print value }' <<< "$sshd_effective")
[[ $password_auth == no ]] || die "SSH password authentication is enabled"
[[ $pubkey_auth == yes ]] || die "SSH public-key authentication is disabled"
[[ $root_login == no ]] || die "SSH root login is not disabled"
log "PASS sshd syntax valid; passwordauthentication=no pubkeyauthentication=yes permitrootlogin=no"

if [[ $SSH_PORT -eq 22 ]]; then
    ssh_login=$(runuser -u rudra -- ssh -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 whoami)
else
    ssh_login=$(runuser -u rudra -- ssh -p "$SSH_PORT" -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 whoami)
fi
[[ $ssh_login == rudra ]] || die "SSH key login returned unexpected identity: $ssh_login"
log "PASS SSH key login: $ssh_login"
if [[ $SSH_PORT -eq 22 ]]; then
    if password_result=$(runuser -u rudra -- ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 2>&1); then
        die "password-only SSH unexpectedly succeeded"
    else
        ssh_status=$?
        printf '%s\n' "$password_result"
        [[ $password_result == *"Permission denied"* ]] || die "password-only SSH failed unexpectedly (exit $ssh_status)"
    fi
else
    if password_result=$(runuser -u rudra -- ssh -p "$SSH_PORT" -o PubkeyAuthentication=no -o PreferredAuthentications=password -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 2>&1); then
        die "password-only SSH unexpectedly succeeded"
    else
        ssh_status=$?
        printf '%s\n' "$password_result"
        [[ $password_result == *"Permission denied"* ]] || die "password-only SSH failed unexpectedly (exit $ssh_status)"
    fi
fi
log "PASS password-only SSH rejected"
log "NOTE TCP/${HTTPS_PORT} is allowed by UFW; a TLS listener requires a certificate and separate Nginx TLS configuration"
log "Verification complete"
