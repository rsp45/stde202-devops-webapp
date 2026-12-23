#!/usr/bin/env bash
set -Eeuo pipefail
# The previous Pandoc/WeasyPrint exporter has been superseded by the ReportLab source.
REPO_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
python3 "$REPO_ROOT/scripts/build-report.py"
page_count=$(pdfinfo "$REPO_ROOT/docs/STDE202_DevOps_Report.pdf" | awk '$1 == "Pages:" {print $2}')
if [[ "$page_count" != 6 ]]; then
    echo "ERROR: expected six PDF pages; got $page_count" >&2
    exit 1
fi
echo "PASS: PDF, DOCX and Markdown generated"
