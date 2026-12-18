#!/usr/bin/env bash
set -Eeuo pipefail
umask 027

on_error() {
    local status=$?
    printf '%s ERROR setup failed at line %s (exit %s)\n' "$(date -Is)" "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

log() { printf '%s %s\n' "$(date -Is)" "$*"; }
die() { log "ERROR $*" >&2; exit 1; }
require_command() { command -v "$1" >/dev/null 2>&1 || die "required command missing: $1"; }

[[ ${EUID} -eq 0 ]] || die "run this script as root, for example: sudo bash scripts/setup.sh"
for command_name in apt-get systemctl install id; do require_command "$command_name"; done
REPO_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
[[ -d "$REPO_ROOT/app" && -d "$REPO_ROOT/configs" ]] || die "run from a complete repository checkout"

log "Installing Ubuntu runtime and administration packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y python3-venv python3-pip nginx openssh-server ufw dnsutils cron curl

for command_name in python3 ssh sshd ssh-keygen nginx ufw curl dig runuser iptables grep awk sed mktemp tee dirname chmod chown useradd; do require_command "$command_name"; done
[[ -s /home/rudra/.ssh/authorized_keys ]] || die "authorized_keys is missing or empty; refusing SSH hardening"
ssh-keygen -lf /home/rudra/.ssh/authorized_keys >/dev/null || die "authorized_keys did not parse as a valid public key file"

iptables_version=$(iptables --version)
[[ $iptables_version == *legacy* ]] || die "iptables-legacy is required for this WSL2 UFW deployment"
id webapp >/dev/null 2>&1 || useradd --system --home-dir /opt/webapp --shell /usr/sbin/nologin webapp
install -d -o webapp -g webapp -m 0750 /opt/webapp/app /var/log/webapp
install -d -o root -g webapp -m 0750 /etc/webapp

if [[ ! -e /etc/webapp/.env ]]; then
    install -o root -g webapp -m 0640 "$REPO_ROOT/configs/.env.example" /etc/webapp/.env
fi
install -o root -g webapp -m 0640 "$REPO_ROOT/configs/app.conf" /etc/webapp/app.conf
install -o root -g webapp -m 0640 "$REPO_ROOT/configs/monitor.conf" /etc/webapp/monitor.conf
set -a
source /etc/webapp/.env
set +a
: "${APP_ENV_FILE:?APP_ENV_FILE is required}"
: "${APP_CONFIG_FILE:?APP_CONFIG_FILE is required}"
: "${APP_ENV:?APP_ENV is required}"
: "${APP_BIND_HOST:?APP_BIND_HOST is required}"
: "${APP_PORT:?APP_PORT is required}"
: "${GUNICORN_WORKERS:?GUNICORN_WORKERS is required}"
: "${APP_LOG_PATH:?APP_LOG_PATH is required}"
: "${SETUP_LOG_PATH:?SETUP_LOG_PATH is required}"
: "${MONITOR_CONFIG_FILE:?MONITOR_CONFIG_FILE is required}"
: "${MONITOR_LOG_PATH:?MONITOR_LOG_PATH is required}"
: "${MONITOR_HEALTH_URL:?MONITOR_HEALTH_URL is required}"
: "${MONITOR_INTERVAL_MINUTES:?MONITOR_INTERVAL_MINUTES is required}"
: "${NGINX_PORT:?NGINX_PORT is required}"
: "${SSH_PORT:?SSH_PORT is required}"
: "${HTTPS_PORT:?HTTPS_PORT is required}"

for port_value in "$APP_PORT" "$NGINX_PORT" "$SSH_PORT" "$HTTPS_PORT"; do
    [[ $port_value =~ ^[0-9]{1,5}$ ]] && (( port_value >= 1 && port_value <= 65535 )) || die "invalid port value in /etc/webapp/.env: $port_value"
done
[[ $APP_BIND_HOST =~ ^127\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || die "APP_BIND_HOST must be an IPv4 loopback address"
[[ $GUNICORN_WORKERS =~ ^[1-9][0-9]*$ ]] || die "GUNICORN_WORKERS must be a positive integer"
[[ $MONITOR_INTERVAL_MINUTES =~ ^[1-9][0-9]?$ ]] && (( MONITOR_INTERVAL_MINUTES <= 59 )) || die "MONITOR_INTERVAL_MINUTES must be between 1 and 59"

# Older installations kept the provisioning log in a service-writable directory.
if [[ $SETUP_LOG_PATH == /var/log/webapp/provision.log ]]; then
    SETUP_LOG_PATH=/var/log/webapp-setup/provision.log
fi
[[ $(dirname "$SETUP_LOG_PATH") == /var/log/webapp-setup ]] || die "use /var/log/webapp-setup for the provisioning log"
install -d -o root -g root -m 0750 /var/log/webapp-setup
touch "$SETUP_LOG_PATH"
chmod 0640 "$SETUP_LOG_PATH"
exec > >(tee -a "$SETUP_LOG_PATH") 2>&1
for log_path in "$APP_LOG_PATH" "$MONITOR_LOG_PATH"; do
    runuser -u webapp -- touch "$log_path"
    runuser -u webapp -- chmod 0640 "$log_path"
done
log "Provisioning from $REPO_ROOT"

install -o webapp -g webapp -m 0644 "$REPO_ROOT/app/app.py" /opt/webapp/app/app.py
install -o webapp -g webapp -m 0644 "$REPO_ROOT/app/wsgi.py" /opt/webapp/app/wsgi.py
install -o webapp -g webapp -m 0644 "$REPO_ROOT/app/requirements.txt" /opt/webapp/app/requirements.txt
install -d -o webapp -g webapp -m 0750 /opt/webapp/venv
runuser -u webapp -- python3 -m venv /opt/webapp/venv
runuser -u webapp -- /opt/webapp/venv/bin/pip install --upgrade pip
runuser -u webapp -- /opt/webapp/venv/bin/pip install -r /opt/webapp/app/requirements.txt
install -o root -g root -m 0644 "$REPO_ROOT/configs/webapp.service" /etc/systemd/system/webapp.service

nginx_config=$(mktemp)
sed -e "s/__NGINX_PORT__/${NGINX_PORT}/g" -e "s/__APP_BIND_HOST__/${APP_BIND_HOST}/g" -e "s/__APP_PORT__/${APP_PORT}/g" "$REPO_ROOT/configs/nginx-webapp.conf" > "$nginx_config"
install -o root -g root -m 0644 "$nginx_config" /etc/nginx/sites-available/webapp
rm -f "$nginx_config"
ln -sfn /etc/nginx/sites-available/webapp /etc/nginx/sites-enabled/webapp
rm -f /etc/nginx/sites-enabled/default
nginx -t

ssh_config=$(mktemp)
sed -e "s/__SSH_PORT__/${SSH_PORT}/g" "$REPO_ROOT/configs/sshd-hardening.conf" > "$ssh_config"
install -o root -g root -m 0600 "$ssh_config" /etc/ssh/sshd_config.d/99-hardening.conf
rm -f "$ssh_config"
sshd -t
password_auth=$(sshd -T | awk '$1 == "passwordauthentication" { value = $2 } END { print value }')
[[ $password_auth == no ]] || die "effective sshd PasswordAuthentication is not no; refusing to reload"

ufw allow "${SSH_PORT}/tcp"
ufw allow "${NGINX_PORT}/tcp"
ufw allow "${HTTPS_PORT}/tcp"
ufw default deny incoming
ufw default allow outgoing
ufw --force enable
ufw reload

systemctl daemon-reload
systemctl enable --now webapp.service
systemctl restart webapp.service
systemctl enable --now nginx.service
systemctl reload nginx.service
systemctl enable --now cron.service
systemctl is-active --quiet webapp.service || die "webapp.service is not active after start"
systemctl is-active --quiet nginx.service || die "nginx.service is not active after start"
systemctl is-active --quiet cron.service || die "cron.service is not active after start"

log "Reloading SSH only after authorized key and sshd syntax checks passed"
systemctl reload ssh.service
if [[ $SSH_PORT -eq 22 ]]; then
    key_login=$(runuser -u rudra -- ssh -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 whoami 2>&1) || die "key-based SSH verification failed: $key_login"
else
    key_login=$(runuser -u rudra -- ssh -p "$SSH_PORT" -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 whoami 2>&1) || die "key-based SSH verification failed: $key_login"
fi
[[ $key_login == rudra ]] || die "SSH key login returned unexpected identity: $key_login"
log "SSH key login verified: $key_login"
if [[ $SSH_PORT -eq 22 ]]; then
    if password_result=$(runuser -u rudra -- ssh -o PubkeyAuthentication=no -o PreferredAuthentications=password -o BatchMode=yes -o ConnectTimeout=5 rudra@127.0.0.1 2>&1); then
        die "password-only SSH unexpectedly succeeded"
    else
        ssh_status=$?
        printf '%s\n' "$password_result"
        [[ $password_result == *"Permission denied"* ]] || die "password-only SSH failed for an unexpected reason (exit $ssh_status)"
        log "Password-only SSH correctly rejected"
    fi
else
    log "SSH port differs from 22; password rejection will be verified by scripts/verify.sh with configured port"
fi

install -o root -g root -m 0755 "$REPO_ROOT/scripts/monitor.sh" /usr/local/bin/webapp-monitor
install -o root -g root -m 0755 "$REPO_ROOT/scripts/verify.sh" /usr/local/bin/webapp-verify
cat > /etc/cron.d/webapp-monitor <<CRON
*/${MONITOR_INTERVAL_MINUTES} * * * * webapp /usr/local/bin/webapp-monitor
CRON
chmod 0644 /etc/cron.d/webapp-monitor
systemctl restart cron.service

systemctl is-active --quiet ssh.service || die "ssh.service is not active after reload"
log "Provisioning complete"
systemctl --no-pager --full status webapp.service nginx.service ssh.service cron.service
ufw status verbose
