#!/usr/bin/env bash
set -Eeuo pipefail

on_error() {
    local status=$?
    printf '%s ERROR report export failed at line %s (exit %s)\n' "$(date -Is)" "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

log() { printf '%s %s\n' "$(date -Is)" "$*"; }
require_command() { command -v "$1" >/dev/null 2>&1 || { log "ERROR required command missing: $1" >&2; exit 1; }; }
for command_name in awk date mktemp pandoc pdfinfo weasyprint; do require_command "$command_name"; done

REPO_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
REPORT="$REPO_ROOT/docs/report.md"
CSS="$REPO_ROOT/docs/report.css"
PDF="$REPO_ROOT/docs/STDE202_DevOps_Report.pdf"
DOCX="$REPO_ROOT/docs/STDE202_DevOps_Report.docx"
[[ -r "$REPORT" ]] || { log "ERROR report source is missing: $REPORT" >&2; exit 1; }
[[ -r "$CSS" ]] || { log "ERROR print stylesheet is missing: $CSS" >&2; exit 1; }
HTML=$(mktemp --suffix=.html)
cleanup() { rm -f "$HTML"; }
trap cleanup EXIT

log "Generating report PDF and DOCX"
pandoc "$REPORT" --from=gfm --to=html5 --standalone --metadata title="DevOps 1 (STDE202) End-Term Project Report" --css "$CSS" --output "$HTML"
weasyprint "$HTML" "$PDF"
pandoc "$REPORT" --from=gfm --to=docx --output "$DOCX"

pdfinfo "$PDF"
page_count=$(pdfinfo "$PDF" | awk '$1 == "Pages:" { value = $2 } END { print value }')
[[ $page_count =~ ^[0-9]+$ ]] || { log "ERROR could not read PDF page count" >&2; exit 1; }
if (( page_count <= 4 || page_count >= 6 )); then
    log "ERROR PDF has $page_count pages; required page count is 5 (strictly between 4 and 6)" >&2
    exit 1
fi
log "PASS report export: PDF has $page_count pages; PDF and DOCX are ready"
