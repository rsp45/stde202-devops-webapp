#!/usr/bin/env bash
set -Eeuo pipefail

on_error() {
    local status=$?
    printf '%s ERROR monitor failed at line %s (exit %s)\n' "$(date -Is)" "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

require_command() {
    command -v "$1" >/dev/null 2>&1 || { printf '%s ERROR required command missing: %s\n' "$(date -Is)" "$1" >&2; exit 1; }
}

for command_name in awk curl date df free sleep tee tr; do
    require_command "$command_name"
done

ENV_FILE=${APP_ENV_FILE:-/etc/webapp/.env}
[[ -r "$ENV_FILE" ]] || { printf '%s ERROR environment file unreadable: %s\n' "$(date -Is)" "$ENV_FILE" >&2; exit 1; }
set -a
# The deployment-owned environment file contains trusted KEY=value entries.
source "$ENV_FILE"
set +a
: "${MONITOR_CONFIG_FILE:?MONITOR_CONFIG_FILE is required}"
: "${MONITOR_LOG_PATH:?MONITOR_LOG_PATH is required}"
: "${MONITOR_HEALTH_URL:?MONITOR_HEALTH_URL is required}"
[[ -r "$MONITOR_CONFIG_FILE" ]] || { printf '%s ERROR monitor config unreadable: %s\n' "$(date -Is)" "$MONITOR_CONFIG_FILE" >&2; exit 1; }
source "$MONITOR_CONFIG_FILE"
: "${CPU_THRESHOLD_PERCENT:?CPU_THRESHOLD_PERCENT is required}"
: "${RAM_THRESHOLD_PERCENT:?RAM_THRESHOLD_PERCENT is required}"
: "${DISK_THRESHOLD_PERCENT:?DISK_THRESHOLD_PERCENT is required}"
: "${HEALTH_TIMEOUT_SECONDS:?HEALTH_TIMEOUT_SECONDS is required}"
: "${CPU_SAMPLE_SECONDS:?CPU_SAMPLE_SECONDS is required}"

mkdir -p "$(dirname "$MONITOR_LOG_PATH")"
touch "$MONITOR_LOG_PATH"
log() {
    printf '%s %s\n' "$(date -Is)" "$*" | tee -a "$MONITOR_LOG_PATH"
}

read_cpu() {
    local cpu user nice system idle iowait irq softirq steal rest
    read -r cpu user nice system idle iowait irq softirq steal rest < /proc/stat
    CPU_TOTAL=$((user + nice + system + idle + iowait + irq + softirq + steal))
    CPU_IDLE=$((idle + iowait))
}

read_cpu
previous_total=$CPU_TOTAL
previous_idle=$CPU_IDLE
sleep "$CPU_SAMPLE_SECONDS"
read_cpu
delta_total=$((CPU_TOTAL - previous_total))
delta_idle=$((CPU_IDLE - previous_idle))
if (( delta_total > 0 )); then
    cpu_percent=$(((delta_total - delta_idle) * 100 / delta_total))
else
    cpu_percent=0
fi
ram_percent=$(awk '/MemTotal:/ { total=$2 } /MemAvailable:/ { available=$2 } END { if (total > 0) printf "%d", (total-available)*100/total; else print 0 }' /proc/meminfo)
disk_percent=$(df -P / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')

log "INFO cpu=${cpu_percent}% threshold=${CPU_THRESHOLD_PERCENT}% ram=${ram_percent}% threshold=${RAM_THRESHOLD_PERCENT}% disk=${disk_percent}% threshold=${DISK_THRESHOLD_PERCENT}%"
(( cpu_percent < CPU_THRESHOLD_PERCENT )) || log "WARN CPU usage reached threshold"
(( ram_percent < RAM_THRESHOLD_PERCENT )) || log "WARN RAM usage reached threshold"
(( disk_percent < DISK_THRESHOLD_PERCENT )) || log "WARN disk usage reached threshold"
if health_response=$(curl -fsS --max-time "$HEALTH_TIMEOUT_SECONDS" "$MONITOR_HEALTH_URL" 2>&1); then
    log "INFO health=ok response=${health_response}"
else
    log "WARN health check failed: ${health_response}"
    exit 1
fi
