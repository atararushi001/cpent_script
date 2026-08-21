#!/usr/bin/env bash
set -u

VERSION="3.0"
BASE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULE_DIR="$BASE_DIR/modules"
OUTPUT_BASE="$BASE_DIR/output"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'

usage() {
    echo -e "${CYAN}"
    echo "============================================================"
    echo "            CPENT AUTOMATIC TOOLKIT v$VERSION"
    echo "============================================================"
    echo -e "${NC}"
    echo "Usage: $0 <TARGET> [MODE]"
    echo
    echo "Modes:"
    echo "  full       Run everything (default)"
    echo "  recon      Recon + port scan only"
    echo "  enum       Service enumeration only (needs prior nmap)"
    echo "  web        Web-focused enumeration"
    echo "  ad         Active Directory enumeration"
    echo "  iot        IoT device enumeration"
    echo "  vuln       Vulnerability scanning"
    echo "  pivot      Print pivoting reference"
    echo "  cheat      Print exam cheatsheet"
    echo
    echo "Examples:"
    echo "  $0 10.10.10.10"
    echo "  $0 10.10.10.10 web"
    echo "  $0 10.10.10.10 pivot"
    exit 1
}

log()  { echo -e "${BLUE}[*]${NC} $1"; }
ok()   { echo -e "${GREEN}[+]${NC} $1"; }
warn() { echo -e "${YELLOW}[!]${NC} $1"; }
die()  { echo -e "${RED}[-]${NC} $1"; exit 1; }
info() { echo -e "${MAGENTA}[>]${NC} $1"; }

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

banner() {
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════════════════╗"
    echo "║            CPENT AUTOMATIC TOOLKIT v$VERSION              ║"
    echo "║       5 Ranges: AD • Binary • IoT • Web • CTF          ║"
    echo "╚══════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
    echo "Target : $TARGET"
    echo "Mode   : $MODE"
    echo "Started: $(date)"
    echo
}

validate_target() {
    [[ -n "$TARGET" ]] || die "Target cannot be empty."
    [[ "$TARGET" != *[[:space:]]* ]] || die "Target must not contain whitespace."
}

setup_output() {
    TARGET_DIR="$OUTPUT_BASE/$TARGET"
    mkdir -p "$TARGET_DIR"/{01_recon,02_nmap,03_web,04_smb,05_rpc_nfs,06_dns,07_ftp,08_smtp,09_ssh,10_ldap,11_ad,12_other}
    {
        echo "Target: $TARGET"
        echo "Started: $(date)"
        echo "Toolkit: CPENT Automatic Toolkit v$VERSION"
        echo "Mode: $MODE"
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

# ============================================================
# PHASE: RECON
# ============================================================

run_recon() {
    info "═══ PHASE: RECON ═══"
    if [[ -f "$MODULE_DIR/recon.sh" ]]; then
        run_module "recon.sh"
    else
        warn "modules/recon.sh not found; skipping."
    fi

    if [[ -f "$MODULE_DIR/host_info.sh" ]]; then
        run_module "host_info.sh"
    fi
}

# ============================================================
# PHASE: NMAP
# ============================================================

run_nmap() {
    info "═══ PHASE: PORT SCANNING ═══"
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
    nmap -Pn -n -sC -sV -p "$OPEN_PORTS" "$TARGET" \
        -oN "$TARGET_DIR/02_nmap/services.txt"
    ok "Service enumeration saved."
}

# ============================================================
# PHASE: UDP
# ============================================================

run_udp() {
    info "═══ PHASE: UDP SCANNING ═══"
    if [[ -f "$MODULE_DIR/udp_enum.sh" ]]; then
        run_module "udp_enum.sh"
    else
        log "Running UDP top-ports scan..."
        nmap -Pn -n -sU --top-ports 50 "$TARGET" \
            -oN "$TARGET_DIR/02_nmap/udp_top50.txt" 2>/dev/null || true
        ok "UDP scan saved."
    fi
}

# ============================================================
# PHASE: SERVICE-BASED ENUMERATION
# ============================================================

detect_and_run() {
    local ports="$1"
    info "═══ PHASE: SERVICE ENUMERATION ═══"

    # Web (80, 443, 8000, 8008, 8080, 8081, 8443)
    if [[ "$ports" =~ (^|,)(80|443|8000|8008|8080|8081|8443)(,|$) ]]; then
        [[ -f "$MODULE_DIR/web.sh" ]] && run_module "web.sh" ||
            warn "Web detected, but modules/web.sh is not available."
        [[ -f "$MODULE_DIR/http_enum.sh" ]] && run_module "http_enum.sh"
        [[ -f "$MODULE_DIR/web_tech.sh" ]] && run_module "web_tech.sh"
    fi

    # FTP (21)
    if [[ "$ports" =~ (^|,)21(,|$) ]]; then
        [[ -f "$MODULE_DIR/ftp.sh" ]] && run_module "ftp.sh" ||
            warn "FTP detected, but modules/ftp.sh is not available."
        [[ -f "$MODULE_DIR/ftp_enum.sh" ]] && run_module "ftp_enum.sh"
    fi

    # SSH (22)
    if [[ "$ports" =~ (^|,)22(,|$) ]]; then
        [[ -f "$MODULE_DIR/ssh.sh" ]] && run_module "ssh.sh" ||
            warn "SSH detected, but modules/ssh.sh is not available."
        [[ -f "$MODULE_DIR/ssh_enum.sh" ]] && run_module "ssh_enum.sh"
    fi

    # Telnet (23)
    if [[ "$ports" =~ (^|,)23(,|$) ]]; then
        [[ -f "$MODULE_DIR/telnet_enum.sh" ]] && run_module "telnet_enum.sh" ||
            warn "Telnet detected, but modules/telnet_enum.sh not available."
    fi

    # SMTP (25, 465, 587)
    if [[ "$ports" =~ (^|,)(25|465|587)(,|$) ]]; then
        [[ -f "$MODULE_DIR/smtp.sh" ]] && run_module "smtp.sh" ||
            warn "SMTP detected, but modules/smtp.sh is not available."
        [[ -f "$MODULE_DIR/smtp_enum.sh" ]] && run_module "smtp_enum.sh"
    fi

    # DNS (53)
    if [[ "$ports" =~ (^|,)53(,|$) ]]; then
        [[ -f "$MODULE_DIR/dns.sh" ]] && run_module "dns.sh" ||
            warn "DNS detected, but modules/dns.sh is not available."
        [[ -f "$MODULE_DIR/dns_enum.sh" ]] && run_module "dns_enum.sh"
    fi

    # Kerberos (88)
    if [[ "$ports" =~ (^|,)88(,|$) ]]; then
        [[ -f "$MODULE_DIR/kerberos_enum.sh" ]] && run_module "kerberos_enum.sh" ||
            warn "Kerberos detected, but modules/kerberos_enum.sh not available."
    fi

    # RPC/NFS (111, 2049)
    if [[ "$ports" =~ (^|,)(111|2049)(,|$) ]]; then
        [[ -f "$MODULE_DIR/rpc_nfs.sh" ]] && run_module "rpc_nfs.sh" ||
            warn "RPC/NFS detected, but modules/rpc_nfs.sh is not available."
        [[ -f "$MODULE_DIR/nfs_enum.sh" ]] && run_module "nfs_enum.sh"
        [[ -f "$MODULE_DIR/rpc_enum.sh" ]] && run_module "rpc_enum.sh"
    fi

    # SMB (139, 445)
    if [[ "$ports" =~ (^|,)(139|445)(,|$) ]]; then
        [[ -f "$MODULE_DIR/smb.sh" ]] && run_module "smb.sh" ||
            warn "SMB detected, but modules/smb.sh is not available."
        [[ -f "$MODULE_DIR/smb_enum.sh" ]] && run_module "smb_enum.sh"
    fi

    # LDAP (389, 636, 3268, 3269)
    if [[ "$ports" =~ (^|,)(389|636|3268|3269)(,|$) ]]; then
        [[ -f "$MODULE_DIR/ldap.sh" ]] && run_module "ldap.sh" ||
            warn "LDAP detected, but modules/ldap.sh is not available."
        [[ -f "$MODULE_DIR/ldap_enum.sh" ]] && run_module "ldap_enum.sh"
    fi

    # MSSQL (1433)
    if [[ "$ports" =~ (^|,)1433(,|$) ]]; then
        [[ -f "$MODULE_DIR/mssql_enum.sh" ]] && run_module "mssql_enum.sh" ||
            warn "MSSQL detected, but modules/mssql_enum.sh not available."
    fi

    # MySQL (3306)
    if [[ "$ports" =~ (^|,)3306(,|$) ]]; then
        [[ -f "$MODULE_DIR/mysql_enum.sh" ]] && run_module "mysql_enum.sh" ||
            warn "MySQL detected, but modules/mysql_enum.sh not available."
    fi

    # PostgreSQL (5432)
    if [[ "$ports" =~ (^|,)5432(,|$) ]]; then
        [[ -f "$MODULE_DIR/postgres_enum.sh" ]] && run_module "postgres_enum.sh" ||
            warn "PostgreSQL detected, but modules/postgres_enum.sh not available."
    fi

    # RDP (3389)
    if [[ "$ports" =~ (^|,)3389(,|$) ]]; then
        [[ -f "$MODULE_DIR/rdp_enum.sh" ]] && run_module "rdp_enum.sh" ||
            warn "RDP detected, but modules/rdp_enum.sh not available."
    fi

    # Redis (6379)
    if [[ "$ports" =~ (^|,)6379(,|$) ]]; then
        [[ -f "$MODULE_DIR/redis_enum.sh" ]] && run_module "redis_enum.sh" ||
            warn "Redis detected, but modules/redis_enum.sh not available."
    fi

    # WinRM (5985, 5986)
    if [[ "$ports" =~ (^|,)(5985|5986)(,|$) ]]; then
        [[ -f "$MODULE_DIR/winrm_enum.sh" ]] && run_module "winrm_enum.sh" ||
            warn "WinRM detected, but modules/winrm_enum.sh not available."
    fi

    # VNC (5900-5910)
    if [[ "$ports" =~ (^|,)(5900|5901|5902|5903|5904|5905)(,|$) ]]; then
        [[ -f "$MODULE_DIR/vnc_enum.sh" ]] && run_module "vnc_enum.sh" ||
            warn "VNC detected, but modules/vnc_enum.sh not available."
    fi

    # IIS-specific
    if [[ "$ports" =~ (^|,)(80|443|8080)(,|$) ]]; then
        [[ -f "$MODULE_DIR/iis_enum.sh" ]] && run_module "iis_enum.sh"
    fi

    # DevOps, Cloud & Orchestration (SaltStack 4505/4506, Docker 2375/2376, K8s 6443/10250, Elasticsearch 9200, MongoDB 27017)
    if [[ "$ports" =~ (^|,)(4505|4506|2375|2376|5601|6443|8443|9200|10250|10255|27017)(,|$) ]]; then
        if [[ -f "$MODULE_DIR/services/devops_enum.sh" ]]; then
            chmod +x "$MODULE_DIR/services/devops_enum.sh"
            "$MODULE_DIR/services/devops_enum.sh" "$TARGET" "$TARGET_DIR"
        fi
    fi
}

# ============================================================
# PHASE: VULNERABILITY SCANNING
# ============================================================

run_vuln() {
    info "═══ PHASE: VULNERABILITY SCANNING ═══"

    if [[ -f "$MODULE_DIR/nmap_vuln.sh" ]]; then
        run_module "nmap_vuln.sh"
    fi

    if [[ -f "$MODULE_DIR/searchsploit.sh" ]]; then
        run_module "searchsploit.sh"
    fi

    if [[ -f "$MODULE_DIR/tls_enum.sh" ]]; then
        run_module "tls_enum.sh"
    fi
}

# ============================================================
# PHASE: FINDINGS & SUMMARY
# ============================================================

generate_findings() {
    info "═══ PHASE: FINDINGS ═══"

    if [[ -f "$MODULE_DIR/findings.sh" ]]; then
        run_module "findings.sh"
    fi
}

generate_summary() {
    local summary="$TARGET_DIR/SUMMARY.txt"
    {
        echo "============================================================"
        echo "              CPENT ENUMERATION SUMMARY"
        echo "============================================================"
        echo "Target  : $TARGET"
        echo "Mode    : $MODE"
        echo "Finished: $(date)"
        echo
        echo "Open TCP ports:"
        [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]] &&
            cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt" || echo "None recorded"
        echo
        echo "Files collected:"
        find "$TARGET_DIR" -type f -printf '%P\n' 2>/dev/null | sort
        echo
        echo "============================================================"
        echo "NEXT STEPS:"
        echo "  1. Review findings: $TARGET_DIR/FINDINGS.txt"
        echo "  2. Check for second NIC on any shell (ip a / ipconfig /all)"
        echo "  3. Set up pivoting: ./modules/pivoting/pivot_helper.sh"
        echo "  4. AD attacks: ./modules/ad/ad_attack_helper.sh"
        echo "  5. Quick reference: ./modules/cheatsheet.sh"
        echo "============================================================"
    } > "$summary"
    ok "Summary saved to $summary"
}

# ============================================================
# MODE: PIVOT REFERENCE
# ============================================================

run_pivot_ref() {
    if [[ -f "$MODULE_DIR/pivoting/pivot_helper.sh" ]]; then
        chmod +x "$MODULE_DIR/pivoting/pivot_helper.sh"
        "$MODULE_DIR/pivoting/pivot_helper.sh" all
    else
        die "modules/pivoting/pivot_helper.sh not found."
    fi
}

# ============================================================
# MODE: CHEATSHEET
# ============================================================

run_cheatsheet() {
    if [[ -f "$MODULE_DIR/cheatsheet.sh" ]]; then
        chmod +x "$MODULE_DIR/cheatsheet.sh"
        "$MODULE_DIR/cheatsheet.sh" all
    else
        die "modules/cheatsheet.sh not found."
    fi
}

# ============================================================
# MAIN
# ============================================================

main() {
    [[ $# -ge 1 ]] || usage
    TARGET="$1"
    MODE="${2:-full}"

    # Non-target modes
    if [[ "$MODE" == "pivot" ]]; then
        run_pivot_ref
        exit 0
    fi

    if [[ "$MODE" == "cheat" ]]; then
        run_cheatsheet
        exit 0
    fi

    validate_target
    setup_output
    banner
    check_dependencies

    case "$MODE" in
        full)
            run_recon
            run_nmap
            run_udp
            if [[ -n "${OPEN_PORTS:-}" ]]; then
                detect_and_run "$OPEN_PORTS"
            fi
            run_vuln
            generate_findings
            generate_summary
            ;;
        recon)
            run_recon
            run_nmap
            run_udp
            generate_summary
            ;;
        enum)
            if [[ -f "$TARGET_DIR/02_nmap/open_tcp_ports.txt" ]]; then
                OPEN_PORTS="$(cat "$TARGET_DIR/02_nmap/open_tcp_ports.txt")"
                detect_and_run "$OPEN_PORTS"
            else
                warn "No prior nmap results found. Run 'recon' mode first."
            fi
            generate_summary
            ;;
        web)
            run_nmap
            if [[ -n "${OPEN_PORTS:-}" ]]; then
                [[ -f "$MODULE_DIR/web.sh" ]] && run_module "web.sh"
                [[ -f "$MODULE_DIR/http_enum.sh" ]] && run_module "http_enum.sh"
                [[ -f "$MODULE_DIR/web_tech.sh" ]] && run_module "web_tech.sh"
                [[ -f "$MODULE_DIR/iis_enum.sh" ]] && run_module "iis_enum.sh"
            fi
            generate_summary
            ;;
        ad)
            run_nmap
            [[ -f "$MODULE_DIR/ldap_enum.sh" ]] && run_module "ldap_enum.sh"
            [[ -f "$MODULE_DIR/kerberos_enum.sh" ]] && run_module "kerberos_enum.sh"
            [[ -f "$MODULE_DIR/smb_enum.sh" ]] && run_module "smb_enum.sh"
            [[ -f "$MODULE_DIR/ad_enum.sh" ]] && run_module "ad_enum.sh"
            generate_summary
            ;;
        iot)
            if [[ -f "$MODULE_DIR/iot/iot_enum.sh" ]]; then
                chmod +x "$MODULE_DIR/iot/iot_enum.sh"
                "$MODULE_DIR/iot/iot_enum.sh" "$TARGET" "$TARGET_DIR/12_other/iot"
            else
                warn "modules/iot/iot_enum.sh not found."
            fi
            generate_summary
            ;;
        vuln)
            run_nmap
            run_vuln
            generate_findings
            generate_summary
            ;;
        *)
            die "Unknown mode: $MODE"
            ;;
    esac

    echo
    ok "Automatic enumeration completed."
    ok "Results: $TARGET_DIR"
    echo
    info "TIP: Run './modules/cheatsheet.sh pivot' for pivoting reference"
    info "TIP: Run './modules/ad/ad_attack_helper.sh' for AD attack commands"
}

main "$@"