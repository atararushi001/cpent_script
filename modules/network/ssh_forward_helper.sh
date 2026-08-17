#!/usr/bin/env bash

# CPENT Toolkit - SSH Port Forward Helper
# Authorized lab/assessment environments only.
# Generates explicit SSH forwarding commands; does not execute them.

set -u

usage() {
    cat <<'EOF'
Usage:
  ./ssh_forward_helper.sh local  <USER> <JUMP_HOST> <LOCAL_PORT> <DEST_HOST> <DEST_PORT>
  ./ssh_forward_helper.sh remote <USER> <JUMP_HOST> <REMOTE_PORT> <DEST_HOST> <DEST_PORT>
  ./ssh_forward_helper.sh socks  <USER> <JUMP_HOST> <SOCKS_PORT>

Examples:
  Local:
    ssh -N -L 8080:10.10.20.10:80 user@10.10.10.5

  Remote:
    ssh -N -R 8080:127.0.0.1:80 user@10.10.10.5

  SOCKS:
    ssh -N -D 1080 user@10.10.10.5
EOF
}

MODE="${1:-}"
shift || true

case "$MODE" in
    local)
        [[ $# -eq 5 ]] || { usage; exit 1; }
        USER="$1"; JUMP="$2"; LPORT="$3"; DEST="$4"; DPORT="$5"
        printf 'ssh -N -L %s:%s:%s %s@%s\n' "$LPORT" "$DEST" "$DPORT" "$USER" "$JUMP"
        ;;
    remote)
        [[ $# -eq 5 ]] || { usage; exit 1; }
        USER="$1"; JUMP="$2"; RPORT="$3"; DEST="$4"; DPORT="$5"
        printf 'ssh -N -R %s:%s:%s %s@%s\n' "$RPORT" "$DEST" "$DPORT" "$USER" "$JUMP"
        ;;
    socks)
        [[ $# -eq 3 ]] || { usage; exit 1; }
        USER="$1"; JUMP="$2"; SPORT="$3"
        printf 'ssh -N -D %s %s@%s\n' "$SPORT" "$USER" "$JUMP"
        ;;
    *)
        usage
        exit 1
        ;;
esac