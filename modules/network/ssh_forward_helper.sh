#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - SSH Port Forward Helper
#
# Usage:
#   ./ssh_forward_helper.sh local  <USER> <JUMP_HOST> <LOCAL_PORT> <DEST_HOST> <DEST_PORT>
#   ./ssh_forward_helper.sh remote <USER> <JUMP_HOST> <REMOTE_PORT> <DEST_HOST> <DEST_PORT>
#   ./ssh_forward_helper.sh socks  <USER> <JUMP_HOST> <SOCKS_PORT>
#   ./ssh_forward_helper.sh jump   <USER1> <JUMP1> <USER2> <JUMP2> [SOCKS_PORT]
#   ./ssh_forward_helper.sh all
#
# Authorized lab/assessment environments only.
# Generates explicit SSH forwarding commands; does not execute them.
# ============================================================

set -u

usage() {
    cat <<'EOF'
Usage:
  ./ssh_forward_helper.sh local  <USER> <JUMP_HOST> <LOCAL_PORT> <DEST_HOST> <DEST_PORT>
  ./ssh_forward_helper.sh remote <USER> <JUMP_HOST> <REMOTE_PORT> <DEST_HOST> <DEST_PORT>
  ./ssh_forward_helper.sh socks  <USER> <JUMP_HOST> <SOCKS_PORT>
  ./ssh_forward_helper.sh jump   <USER1> <JUMP1> <USER2> <JUMP2> [SOCKS_PORT]
  ./ssh_forward_helper.sh all

Examples:
  Local:
    ssh -N -f -L 8080:10.10.20.10:80 user@10.10.10.5
    ssh -N -f -L 4445:172.16.20.20:445 -L 33389:172.16.20.20:3389 user@10.10.10.10

  Remote (reverse shell relay):
    ssh -N -f -R 4444:127.0.0.1:4444 user@10.10.10.5

  Dynamic SOCKS5:
    ssh -N -f -D 1080 user@10.10.10.5
    proxychains -q nmap -sT -Pn -p 445,3389 172.16.20.0/24

  ProxyJump (Double Pivot):
    ssh -J user1@10.10.10.5 -D 1081 user2@172.16.20.20
EOF
}

MODE="${1:-all}"
shift || true

case "$MODE" in
    local)
        [[ $# -ge 5 ]] || { usage; exit 1; }
        USER="$1"; JUMP="$2"; LPORT="$3"; DEST="$4"; DPORT="$5"
        printf 'ssh -N -f -L %s:%s:%s %s@%s\n' "$LPORT" "$DEST" "$DPORT" "$USER" "$JUMP"
        ;;
    remote)
        [[ $# -ge 5 ]] || { usage; exit 1; }
        USER="$1"; JUMP="$2"; RPORT="$3"; DEST="$4"; DPORT="$5"
        printf 'ssh -N -f -R %s:%s:%s %s@%s\n' "$RPORT" "$DEST" "$DPORT" "$USER" "$JUMP"
        ;;
    socks)
        [[ $# -ge 3 ]] || { usage; exit 1; }
        USER="$1"; JUMP="$2"; SPORT="$3"
        printf 'ssh -N -f -D %s %s@%s\n' "$SPORT" "$USER" "$JUMP"
        ;;
    jump)
        [[ $# -ge 4 ]] || { usage; exit 1; }
        U1="$1"; J1="$2"; U2="$3"; J2="$4"; SPORT="${5:-1080}"
        printf 'ssh -J %s@%s -N -f -D %s %s@%s\n' "$U1" "$J1" "$SPORT" "$U2" "$J2"
        ;;
    all)
        usage
        ;;
    *)
        usage
        exit 1
        ;;
esac