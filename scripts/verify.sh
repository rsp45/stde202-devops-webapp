#!/usr/bin/env bash
set -Eeuo pipefail

on_error() {
    local status=$?
    printf '%s ERROR verification failed at line %s (exit %s)\n' "$(date -Is)" "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

log() { printf '%s %s\n' "$(date -Is)" "$*"; }
[[ ${EUID} -eq 0 ]] || { log "ERROR run verification as root to read protected deployment configuration"; exit 1; }
require_command() { command -v "$1" >/dev/null 2>&1 || { log "ERROR required command missing: $1"; exit 1; }; }
for command_name in awk curl date dig grep runuser ss ssh sshd systemctl tr ufw; do require_command "$command_name"; done
ENV_FILE=${APP_ENV_FILE:-/etc/webapp/.env}
[[ -r "$ENV_FILE" ]] || { log "ERROR environment file unreadable: $ENV_FILE"; exit 1; }
set -a
source "$ENV_FILE"
set +a
: "${APP_BIND_HOST:?APP_BIND_HOST is required}"
: "${APP_PORT:?APP_PORT is required}"
: "${NGINX_PORT:?NGINX_PORT is required}"
: "${SSH_PORT:?SSH_PORT is required}"
: "${MONITOR_HEALTH_URL:?MONITOR_HEALTH_URL is required}"
: "${DNS_TEST_PUBLIC_NAME:?DNS_TEST_PUBLIC_NAME is required}"
: "${DNS_TEST_LOOPBACK_NAME:?DNS_TEST_LOOPBACK_NAME is required}"

check_service() {
    systemctl is-active --quiet "$1" || { log "ERROR service is not active: $1"; exit 1; }
    log "PASS systemd $1 active"
}
check_service webapp.service
check_service nginx.service
check_service ssh.service
check_service cron.service

root_response=$(curl -fsS --max-time 5 "http://127.0.0.1:${NGINX_PORT}/")
health_response=$(curl -fsS --max-time 5 "$MONITOR_HEALTH_URL")
printf '%s\n' "$root_response"
printf '%s\n' "$health_response"
[[ $health_response == *'"status":"ok"'* ]] || { log "ERROR /health response is not healthy"; exit 1; }
log "PASS Nginx reverse proxy and application health endpoint"

ss -ltnp | grep -E ":(${APP_PORT}|${NGINX_PORT}|${SSH_PORT})[[:space:]]" || { log "ERROR expected TCP listeners were not found"; exit 1; }
log "PASS expected TCP listeners are present"
ufw status verbose
ufw status | grep -q "${NGINX_PORT}/tcp" || { log "ERROR UFW does not allow Nginx port ${NGINX_PORT}"; exit 1; }
ufw status | grep -q "${SSH_PORT}/tcp" || { log "ERROR UFW does not allow SSH port ${SSH_PORT}"; exit 1; }
log "PASS UFW allows configured web and SSH ports"
sshd -t
password_auth=$(sshd -T | awk '$1 == "passwordauthentication" { value = $2 } END { print value }')
[[ $password_auth == no ]] || { log "ERROR SSH password authentication is enabled"; exit 1; }
log "PASS sshd syntax valid; password authentication disabled"

if [[ $SSH_PORT -eq 22 ]]; then
    ssh_login=$(runuser -u rudra -- ssh -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 whoami)
else
    ssh_login=$(runuser -u rudra -- ssh -p "$SSH_PORT" -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 whoami)
fi
[[ $ssh_login == rudra ]] || { log "ERROR SSH key login returned unexpected identity: $ssh_login"; exit 1; }
log "PASS SSH key login: $ssh_login"
if [[ $SSH_PORT -eq 22 ]]; then
    if password_result=$(runuser -u rudra -- ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 2>&1); then
        log "ERROR password-only SSH unexpectedly succeeded"; exit 1
    else
        ssh_status=$?
        printf '%s\n' "$password_result"
        [[ $password_result == *"Permission denied"* ]] || { log "ERROR password-only SSH failed unexpectedly (exit $ssh_status)"; exit 1; }
    fi
else
    if password_result=$(runuser -u rudra -- ssh -p "$SSH_PORT" -o PubkeyAuthentication=no -o PreferredAuthentications=password -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 2>&1); then
        log "ERROR password-only SSH unexpectedly succeeded"; exit 1
    else
        ssh_status=$?
        printf '%s\n' "$password_result"
        [[ $password_result == *"Permission denied"* ]] || { log "ERROR password-only SSH failed unexpectedly (exit $ssh_status)"; exit 1; }
    fi
fi
log "PASS password-only SSH rejected"

for dns_name in "$DNS_TEST_PUBLIC_NAME" "$DNS_TEST_LOOPBACK_NAME"; do
    dns_result=$(dig +short "$dns_name")
    [[ -n $dns_result ]] || { log "ERROR DNS lookup returned no address: $dns_name"; exit 1; }
    log "PASS DNS $dns_name -> $(printf '%s' "$dns_result" | tr '\n' ' ')"
done
log "Verification complete"
