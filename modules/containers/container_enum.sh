#!/usr/bin/env bash
# CPENT Toolkit - Local Container Enumeration
# Run after authorized shell access. Enumeration only.
set -u; set -o pipefail
OUT="${1:-./container_enum}"; mkdir -p "$OUT"
{
 echo "=== CONTAINER INDICATORS ==="
 cat /proc/1/cgroup 2>/dev/null || true
 echo
 echo "=== DOCKER SOCKET ==="
 ls -l /var/run/docker.sock 2>/dev/null || true
 echo
 echo "=== DOCKER INFO ==="
 if command -v docker >/dev/null 2>&1; then docker info 2>/dev/null || true; fi
 echo
 echo "=== DOCKER CONTAINERS ==="
 if command -v docker >/dev/null 2>&1; then docker ps -a 2>/dev/null || true; fi
 echo
 echo "=== IMAGES ==="
 if command -v docker >/dev/null 2>&1; then docker images 2>/dev/null || true; fi
 echo
 echo "=== PODMAN ==="
 if command -v podman >/dev/null 2>&1; then podman ps -a 2>/dev/null || true; fi
} > "$OUT/container_inventory.txt"
echo "[+] Container enumeration complete: $OUT"
