#!/usr/bin/env bash
# CPENT Toolkit - Database Service Enumeration
# Authorized environments only. Metadata/version discovery only.
set -u; set -o pipefail
TARGET="${1:-}"; OUT="${2:-}"
[[ -z "$TARGET" || -z "$OUT" ]] && { echo "Usage: $0 <TARGET> <OUTPUT_DIR>"; exit 1; }
mkdir -p "$OUT"
PORTS="3306,5432,6379,27017,1433,1521,5984"
if command -v nmap >/dev/null 2>&1; then
  nmap -Pn -n -sV -p "$PORTS" "$TARGET" -oN "$OUT/database_services.txt" 2>&1 || true
fi
{
 echo "DATABASE SERVICE INVENTORY"
 echo "Target: $TARGET"
 grep -E '^[0-9]+/tcp[[:space:]]+open|mysql|mariadb|postgres|redis|mongodb|mssql|oracle|couchdb' \
   "$OUT/database_services.txt" 2>/dev/null || true
 echo
 echo "Do not treat an open database port as proof of exploitable access."
} > "$OUT/DATABASE_ENUM_SUMMARY.txt"
echo "[+] Database enumeration complete: $OUT"
