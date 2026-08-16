#!/usr/bin/env bash
set -u

VERSION="2.0"
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$BASE_DIR/modules"
OUTPUT_BASE="$BASE_DIR/output"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

usage() {
    echo "Usage: $0 <TARGET>"
    echo "Example: $0 10.10.10.10"
    exit 1
}

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
die()  { echo -e "${RED}[-]${NC} $1"; exit 1; }

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

banner() {
    echo -e "${CYAN}"
    echo "============================================================"
    echo "                 CPENT AUTOMATIC TOOLKIT"
    echo "                         v$VERSION"
    echo "============================================================"
    echo -e "${NC}"
    echo "Target: $TARGET"
    echo
}

validate_target() {
    [[ -n "$TARGET" ]] || die "Target cannot be empty."
    [[ "$TARGET" != *[[:space:]]* ]] || die "Target must not contain whitespace."
}

setup_output() {
    TARGET_DIR="$OUTPUT_BASE/$TARGET"
    mkdir -p "$TARGET_DIR"/{01_recon,02_nmap,03_web,04_smb,05_rpc_nfs,06_dns,07_ftp,08_smtp,09_ssh,10_ldap,11_other}
    {
        echo "Target: $TARGET"
        echo "Started: $(date)"
        echo "Toolkit: CPENT Automatic Toolkit v$VERSION"
    } > "$TARGET_DIR/00_target.txt"
}

check_dependencies() {
    log "Checking required tools..."
    local missing=0
    for tool in nmap curl; do
        if command_exists "$tool"; then ok "$tool"; else warn "$tool is not installed"; missing=1; fi
    done
    (( missing == 0 )) || die "Required tools are missing."
    echo
}

run_module() {
    local module="$1"
    if [[ ! -f "$MODULE_DIR/$module" ]]; then
        warn "Module not found: modules/$module"
        return 1
    fi
    chmod +x "$MODULE_DIR/$module"
    log "Running module: $module"
    "$MODULE_DIR/$module" "$TARGET" "$TARGET_DIR"
}

run_nmap() {
    local nmap_file="$TARGET_DIR/02_nmap/all_ports.txt"

    log "Running full TCP port discovery..."
    nmap -Pn -n -T4 -p- --open "$TARGET" -oN "$nmap_file"

    [[ -s "$nmap_file" ]] || { warn "Nmap produced no output."; return 1; }

    ok "Full TCP scan saved to $nmap_file"

    OPEN_PORTS="$(
        awk '/^[0-9]+\/tcp[[:space:]]+open/ {
            split($1,a,"/");
            print a[1]
        }' "$nmap_file" | sort -n -u | paste -sd, -
    )"

    if [[ -z "$OPEN_PORTS" ]]; then
        warn "No open TCP ports detected."
        return 0
    fi

    echo "$OPEN_PORTS" > "$TARGET_DIR/02_nmap/open_tcp_ports.txt"
    log "Open TCP ports: $OPEN_PORTS"

    log "Running service/version detection..."
    nmap -Pn -n -sC -sV -p "$OPEN_PORTS" "$TARGET"         -oN "$TARGET_DIR/02_nmap/services.txt"
    ok "Service enumeration saved."
}

detect_and_run() {
    local ports="$1"

    if [[ "$ports" =~ (^|,)(80|443|8000|8008|8080|8081|8443)(,|$) ]]; then
        [[ -f "$MODULE_DIR/web.sh" ]] && run_module "web.sh" ||
            warn "Web detected, but modules/web.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)21(,|$) ]]; then
        [[ -f "$MODULE_DIR/ftp.sh" ]] && run_module "ftp.sh" ||
            warn "FTP detected, but modules/ftp.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)22(,|$) ]]; then
        [[ -f "$MODULE_DIR/ssh.sh" ]] && run_module "ssh.sh" ||
            warn "SSH detected, but modules/ssh.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)(25|465|587)(,|$) ]]; then
        [[ -f "$MODULE_DIR/smtp.sh" ]] && run_module "smtp.sh" ||
            warn "SMTP detected, but modules/smtp.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)53(,|$) ]]; then
        [[ -f "$MODULE_DIR/dns.sh" ]] && run_module "dns.sh" ||
            warn "DNS detected, but modules/dns.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)(111|2049)(,|$) ]]; then
        [[ -f "$MODULE_DIR/rpc_nfs.sh" ]] && run_module "rpc_nfs.sh" ||
            warn "RPC/NFS detected, but modules/rpc_nfs.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)(139|445)(,|$) ]]; then
        [[ -f "$MODULE_DIR/smb.sh" ]] && run_module "smb.sh" ||
            warn "SMB detected, but modules/smb.sh is not available."
    fi

    if [[ "$ports" =~ (^|,)(389|636|3268|3269)(,|$) ]]; then
        [[ -f "$MODULE_DIR/ldap.sh" ]] && run_module "ldap.sh" ||
            warn "LDAP detected, but modules/ldap.sh is not available."
    fi
}

generate_summary() {
    local summary="$TARGET_DIR/SUMMARY.txt"
    {
        echo "============================================================"
        echo "                 CPENT ENUMERATION SUMMARY"
        echo "============================================================"
        echo "Target : $TARGET"
        echo "Finished: $(date)"
        echo
        echo "Open TCP ports:"
        [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]] &&
            cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt" || echo "None recorded"
        echo
        echo "Files collected:"
        find "$TARGET_DIR" -type f -printf '%P\n' 2>/dev/null | sort
    } > "$summary"
    ok "Summary saved to $summary"
}

main() {
    [[ $# -eq 1 ]] || usage
    TARGET="$1"
    validate_target
    setup_output
    banner
    check_dependencies

    if [[ -f "$MODULE_DIR/recon.sh" ]]; then
        run_module "recon.sh"
    else
        warn "modules/recon.sh not found; continuing."
    fi

    run_nmap

    if [[ -n "${OPEN_PORTS:-}" ]]; then
        detect_and_run "$OPEN_PORTS"
    fi

    generate_summary
    echo
    ok "Automatic enumeration completed."
    ok "Results: $TARGET_DIR"
}

main "$@"