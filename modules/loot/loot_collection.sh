#!/usr/bin/env bash
# CPENT Toolkit - Evidence / Loot Inventory
# Copies only explicitly selected evidence paths; does not dump secrets.
set -u; set -o pipefail
OUT="${1:-./loot}"; shift || true
mkdir -p "$OUT"
INDEX="$OUT/evidence_index.txt"
: > "$INDEX"
if [[ $# -eq 0 ]]; then
  echo "Usage: $0 <OUTPUT_DIR> <PATH> [PATH ...]"
  exit 1
fi
for item in "$@"; do
  if [[ -e "$item" ]]; then
    echo "SOURCE: $item" >> "$INDEX"
    stat "$item" >> "$INDEX" 2>&1 || true
    echo >> "$INDEX"
  else
    echo "NOT FOUND: $item" >> "$INDEX"
  fi
done
{
 echo "EVIDENCE INVENTORY"
 echo "Date: $(date)"
 echo
 cat "$INDEX"
 echo
 echo "Store screenshots, commands, requests/responses and timestamps separately."
} > "$OUT/LOOT_SUMMARY.txt"
echo "[+] Evidence inventory created: $OUT"
