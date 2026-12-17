#!/usr/bin/env bash
set -Eeuo pipefail

on_error() {
    local status=$?
    printf '%s ERROR monitor failed at line %s (exit %s)\n' "$(date -Is)" "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

log() {
    printf '%s %s\n' "$(date -Is)" "$*" | tee -a "$MONITOR_LOG_PATH"
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || { printf '%s ERROR required command missing: %s\n' "$(date -Is)" "$1" >&2; exit 1; }
}

if (( $# > 1 )); then
    printf '%s ERROR usage: %s [--check|--dry-run]\n' "$(date -Is)" "$0" >&2
    exit 2
fi
case "${1:-}" in
    ""|--check|--dry-run) ;;
    *) printf '%s ERROR usage: %s [--check|--dry-run]\n' "$(date -Is)" "$0" >&2; exit 2 ;;
esac
CHECK_ONLY=false
[[ ${1:-} == --check || ${1:-} == --dry-run ]] && CHECK_ONLY=true

for command_name in awk curl date df dirname free sleep tee tr; do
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

for threshold_name in CPU_THRESHOLD_PERCENT RAM_THRESHOLD_PERCENT DISK_THRESHOLD_PERCENT; do
    threshold_value=${!threshold_name}
    [[ $threshold_value =~ ^[0-9]{1,3}$ ]] && (( threshold_value <= 100 )) || {
        printf '%s ERROR %s must be an integer from 0 to 100\n' "$(date -Is)" "$threshold_name" >&2
        exit 1
    }
done
[[ $HEALTH_TIMEOUT_SECONDS =~ ^[1-9][0-9]*$ ]] || {
    printf '%s ERROR HEALTH_TIMEOUT_SECONDS must be a positive integer\n' "$(date -Is)" >&2
    exit 1
}
[[ $CPU_SAMPLE_SECONDS =~ ^[0-9]+([.][0-9]+)?$ ]] && awk -v value="$CPU_SAMPLE_SECONDS" 'BEGIN { exit !(value > 0) }' || {
    printf '%s ERROR CPU_SAMPLE_SECONDS must be a positive number\n' "$(date -Is)" >&2
    exit 1
}
[[ $MONITOR_HEALTH_URL =~ ^https?:// ]] || {
    printf '%s ERROR MONITOR_HEALTH_URL must use http or https\n' "$(date -Is)" >&2
    exit 1
}

LOG_DIRECTORY=$(dirname "$MONITOR_LOG_PATH")
if [[ $CHECK_ONLY == true ]]; then
    [[ -d "$LOG_DIRECTORY" && -w "$LOG_DIRECTORY" ]] || {
        printf '%s ERROR monitor log directory is missing or not writable: %s\n' "$(date -Is)" "$LOG_DIRECTORY" >&2
        exit 1
    }
    printf '%s PASS monitor dependencies and configuration; dry-run only\n' "$(date -Is)"
    exit 0
fi

mkdir -p "$LOG_DIRECTORY"
touch "$MONITOR_LOG_PATH"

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
