#!/usr/bin/env bash
# Searches a log export for any seeded PII value. Usage: ./scripts/pii-check.sh exported-logs.txt
LOGS="${1:?log file}"; DIR="$(cd "$(dirname "$0")" && pwd)"; hits=0
while read -r v; do [[ -z "$v" ]] && continue; n=$(grep -cF -- "$v" "$LOGS"); echo "$v -> $n"; hits=$((hits+n)); done < "$DIR/../evidence-pack/pii-values.txt"
[[ $hits -eq 0 ]] && echo "RESULT: PASS (0 PII matches)" || { echo "RESULT: FAIL ($hits matches)"; exit 1; }
