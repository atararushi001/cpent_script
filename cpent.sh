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

# Global proxy setting (set by --proxy flag)
PROXY_HOST=""
PROXY_PORT=""
PROXY_MODE=false

usage() {
    echo -e "${CYAN}"
    echo "============================================================"
    echo "            CPENT AUTOMATIC TOOLKIT v$VERSION"
    echo "============================================================"
    echo -e "${NC}"
    echo "Usage: $0 <TARGET> [MODE] [--proxy HOST:PORT]"
    echo
    echo "Modes:"
    echo "  full       Run everything (default)"
    echo "  recon      Recon + port scan only"
    echo "  enum       Service enumeration only (needs prior nmap)"
    echo "  web        Web-focused enumeration"
    echo "  ad         Active Directory enumeration"
    echo "  iot        IoT device enumeration"
    echo "  vuln       Vulnerability scanning"
    echo "  privesc    Print Linux & Windows PrivEsc reference"
    echo "  persist    Print Linux & Windows persistence reference"
    echo "  spray      Password spray helper (interactive)"
    echo "  pivot      Print pivoting reference"
    echo "  cheat      Print exam cheatsheet"
    echo "  cleanup    Print post-engagement cleanup checklist"
    echo "  osint      Passive OSINT & reconnaissance"
    echo "  map        Generate ASCII network topology map"
    echo "  exam       Exam session manager (timer + auto-backup)"
    echo "  wireless   Wireless attack helper (WPA2/WPS/PMKID)"
    echo "  mitm       MITM & NTLM capture helper (Responder/Relay)"
    echo "  ipv6       IPv6 enumeration & attack"
    echo "  docker     Docker & container escape reference"
    echo "  hash       Hash identification & auto-cracking"
    echo "  ai         AI-assisted pentesting prompt templates & governance checklist"
    echo "  perimeter  Firewall/IDS evasion + router/switch security reference"
    echo "  adrecon    ADRecon/PowerView AD enumeration command reference"
    echo "  roe        Generate a Rules of Engagement draft + scope-creep checklist"
    echo
    echo "Options:"
    echo "  --proxy HOST:PORT   Route scans through SOCKS5 proxy (e.g. 127.0.0.1:1080)"
    echo "                      Auto-switches Nmap to -sT -Pn mode (required for proxychains)"
    echo
    echo "Examples:"
    echo "  $0 10.10.10.10"
    echo "  $0 10.10.10.10 web"
    echo "  $0 172.16.20.10 full --proxy 127.0.0.1:1080"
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

# Runs the credential-free AD enumeration pipeline in modules/ad/
# (ad_recon, ad_users_groups, ad_spn_audit, ad_delegation_audit,
# ad_gpo_audit, then ad_attack_surface as the aggregator) - previously
# only reachable by invoking each script by hand with a domain name.
# All of these need a domain name, not just the DC's IP, so this first
# tries an anonymous LDAP rootDSE query (no credentials needed) to
# derive it; if that fails and $TARGET doesn't look like an IPv4
# address, $TARGET is already a domain name (e.g. via /etc/hosts) and
# is used directly.
run_ad_readonly_pipeline() {
    info "Discovering AD domain name (anonymous LDAP rootDSE query)..."
    local ad_domain=""
    if command -v ldapsearch >/dev/null 2>&1; then
        ad_domain=$(ldapsearch -x -H "ldap://$TARGET" -s base -b "" defaultNamingContext 2>/dev/null \
            | grep -i '^defaultNamingContext:' \
            | sed -E 's/^defaultNamingContext:[[:space:]]*//I' \
            | sed -E 's/DC=//Ig; s/,/./g')
    fi
    if [[ -z "$ad_domain" && ! "$TARGET" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        ad_domain="$TARGET"
    fi

    if [[ -z "$ad_domain" ]]; then
        warn "Could not determine AD domain name (anonymous LDAP bind may be disabled)."
        warn "Re-run once you know it: ./cpent.sh <DOMAIN> ad"
        return 1
    fi

    ok "Domain resolved: $ad_domain"
    local adm
    for adm in ad_recon ad_users_groups ad_spn_audit ad_delegation_audit ad_gpo_audit; do
        if [[ -f "$MODULE_DIR/ad/${adm}.sh" ]]; then
            chmod +x "$MODULE_DIR/ad/${adm}.sh"
            "$MODULE_DIR/ad/${adm}.sh" "$ad_domain" "$TARGET_DIR" "$TARGET"
        fi
    done
    if [[ -f "$MODULE_DIR/ad/ad_attack_surface.sh" ]]; then
        chmod +x "$MODULE_DIR/ad/ad_attack_surface.sh"
        "$MODULE_DIR/ad/ad_attack_surface.sh" "$ad_domain" "$TARGET_DIR" "$TARGET"
    fi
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

    # Subdomain enumeration only makes sense against a domain name, not
    # a bare IP - run it automatically when the target isn't an IPv4
    # address, instead of requiring a manual module invocation.
    if [[ ! "$TARGET" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        info "Target looks like a domain - running subdomain enumeration..."
        [[ -f "$MODULE_DIR/enum_subdomains.sh" ]] && run_module "enum_subdomains.sh"
        if [[ -f "$MODULE_DIR/web/web_subdomains.sh" ]]; then
            chmod +x "$MODULE_DIR/web/web_subdomains.sh"
            "$MODULE_DIR/web/web_subdomains.sh" "$TARGET" "$TARGET_DIR"
        fi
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

    # LDAP (389, 636, 3268, 3269) - likely a Domain Controller
    if [[ "$ports" =~ (^|,)(389|636|3268|3269)(,|$) ]]; then
        [[ -f "$MODULE_DIR/ldap.sh" ]] && run_module "ldap.sh" ||
            warn "LDAP detected, but modules/ldap.sh is not available."
        [[ -f "$MODULE_DIR/ldap_enum.sh" ]] && run_module "ldap_enum.sh"
        run_ad_readonly_pipeline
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

    # CMS Detection on all web ports
    if [[ "$ports" =~ (^|,)(80|443|8000|8008|8080|8081|8443|8888|3000|5000)(,|$) ]]; then
        if [[ -f "$MODULE_DIR/web/cms_detect.sh" ]]; then
            chmod +x "$MODULE_DIR/web/cms_detect.sh"
            for WEB_PORT in 80 443 8000 8008 8080 8081 8443; do
                if [[ "$ports" =~ (^|,)${WEB_PORT}(,|$) ]]; then
                    PROTO="http"
                    [[ "$WEB_PORT" == "443" || "$WEB_PORT" == "8443" ]] && PROTO="https"
                    "$MODULE_DIR/web/cms_detect.sh" "${PROTO}://${TARGET}:${WEB_PORT}" "$TARGET_DIR/03_web/cms_${WEB_PORT}"
                fi
            done
        fi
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
# MODE: CLEANUP CHECKLIST
# ============================================================

run_cleanup() {
    local CYAN='\033[0;36m'; local YELLOW='\033[1;33m'; local RED='\033[0;31m'; local NC='\033[0m'
    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════════════════╗"
    echo "║        POST-ENGAGEMENT CLEANUP CHECKLIST                ║"
    echo "╚══════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
    echo -e "${RED}[!] Run these ONLY on targets you are authorized to clean!${NC}"
    echo
    echo -e "${CYAN}━━━ LINUX TARGET CLEANUP ━━━${NC}"
    echo "  # Remove uploaded files:"
    echo "  rm -f /tmp/shell /tmp/*.sh /tmp/chisel /tmp/pspy64 /tmp/*.py"
    echo "  rm -f /var/www/html/shell.php /var/www/html/*.php"
    echo
    echo "  # Clear bash history:"
    echo "  history -c && history -w"
    echo "  cat /dev/null > ~/.bash_history"
    echo "  export HISTFILE=/dev/null"
    echo
    echo "  # Remove crontab backdoors:"
    echo "  crontab -l | grep -v 'bash -i' | crontab -"
    echo
    echo "  # Remove SSH keys you injected:"
    echo "  sed -i '/attacker@kali/d' ~/.ssh/authorized_keys"
    echo "  sed -i '/attacker@kali/d' /root/.ssh/authorized_keys"
    echo
    echo "  # Remove SUID shells:"
    echo "  rm -f /tmp/.bash /tmp/.systemd-priv"
    echo
    echo "  # Remove systemd service:"
    echo "  systemctl stop <service> && systemctl disable <service>"
    echo "  rm /etc/systemd/system/<service>.service"
    echo "  systemctl daemon-reload"
    echo
    echo "  # Clear auth logs (careful - may alert defenders):"
    echo "  echo > /var/log/auth.log"
    echo "  echo > /var/log/syslog"
    echo
    echo -e "${CYAN}━━━ WINDOWS TARGET CLEANUP ━━━${NC}"
    echo "  # Remove uploaded files:"
    echo "  del /f /q C:\\Temp\\shell.exe"
    echo "  del /f /q C:\\Temp\\chisel.exe"
    echo "  del /f /q C:\\Temp\\winpeas.exe"
    echo
    echo "  # Remove scheduled task:"
    echo "  schtasks /delete /tn <TaskName> /f"
    echo
    echo "  # Remove registry run key:"
    echo "  reg delete HKCU\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run /v <Name> /f"
    echo
    echo "  # Remove service:"
    echo "  sc stop <ServiceName> && sc delete <ServiceName>"
    echo
    echo "  # Clear event logs:"
    echo "  wevtutil cl Security"
    echo "  wevtutil cl System"
    echo "  wevtutil cl Application"
    echo
    echo "  # Clear PowerShell history:"
    echo "  Remove-Item \"\$env:APPDATA\\Microsoft\\Windows\\PowerShell\\PSReadLine\\ConsoleHost_history.txt\" -Force"
    echo
    echo -e "${CYAN}━━━ KALI CLEANUP ━━━${NC}"
    echo "  # Kill all listeners:"
    echo "  kill \$(lsof -t -i:4444) 2>/dev/null"
    echo "  kill \$(lsof -t -i:1080) 2>/dev/null   # SOCKS proxy"
    echo
    echo "  # Remove chisel tunnel:"
    echo "  pkill chisel"
    echo
    echo "  # Flush proxychains config:"
    echo "  grep -v 'socks5' /etc/proxychains4.conf > /tmp/px.conf && mv /tmp/px.conf /etc/proxychains4.conf"
    echo
    echo "  # Archive and clean output dir:"
    echo "  tar czf \${TARGET}_evidence_\$(date +%s).tar.gz output/\$TARGET/"
    echo
}

# ============================================================
# MODE: PERSIST REFERENCE
# ============================================================

run_persist() {
    if [[ -f "$MODULE_DIR/privesc/persistence.sh" ]]; then
        chmod +x "$MODULE_DIR/privesc/persistence.sh"
        "$MODULE_DIR/privesc/persistence.sh" all
    else
        warn "modules/privesc/persistence.sh not found."
    fi
}

# ============================================================
# MODE: PASSWORD SPRAY
# ============================================================

run_spray() {
    if [[ -f "$MODULE_DIR/exploits/password_spray.sh" ]]; then
        chmod +x "$MODULE_DIR/exploits/password_spray.sh"
        "$MODULE_DIR/exploits/password_spray.sh" "$TARGET" "${3:-ssh}"
    else
        warn "modules/exploits/password_spray.sh not found."
    fi
}

# ============================================================
# MAIN
# ============================================================
# MODE: EXAM SESSION MANAGER
# ============================================================

run_exam() {
    local CYAN='\033[0;36m' GREEN='\033[0;32m' YELLOW='\033[1;33m' RED='\033[0;31m' NC='\033[0m'
    local EXAM_HOURS="${3:-48}"
    local EXAM_SECONDS=$((EXAM_HOURS * 3600))
    local START_TIME=$(date +%s)
    local END_TIME=$((START_TIME + EXAM_SECONDS))
    local SESSION_LOG="$OUTPUT_BASE/$TARGET/00_exam_session.log"
    local BACKUP_DIR="$OUTPUT_BASE/$TARGET/backups"

    mkdir -p "$BACKUP_DIR" 2>/dev/null || true

    echo -e "${CYAN}"
    echo "╔══════════════════════════════════════════════════════════╗"
    echo "║            CPENT EXAM SESSION STARTED                   ║"
    echo "╚══════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
    echo "Exam Duration : ${EXAM_HOURS} hours"
    echo "Start Time    : $(date)"
    echo "End Time      : $(date -d "@$END_TIME" 2>/dev/null || date -r "$END_TIME" 2>/dev/null || echo 'see countdown')"
    echo "Session Log   : $SESSION_LOG"
    echo

    {
        echo "=== CPENT EXAM SESSION LOG ==="
        echo "Target   : $TARGET"
        echo "Started  : $(date)"
        echo "Duration : ${EXAM_HOURS}h"
        echo "=========================="
    } > "$SESSION_LOG"

    echo -e "${YELLOW}[!] Auto-backup every 10 minutes to: $BACKUP_DIR${NC}"
    echo -e "${YELLOW}[!] Press Ctrl+C to stop the timer (won't stop scans).${NC}"
    echo

    # Exam checklist
    echo -e "${CYAN}=== CPENT EXAM CHECKLIST ===${NC}"
    echo "  [ ] VPN connected (check: ip addr show tun0)"
    echo "  [ ] install_deps.sh run"
    echo "  [ ] Target IP confirmed"
    echo "  [ ] Screenshot tools ready (gowitness/scrot)"
    echo "  [ ] Listener ready: nc -lvnp 4444"
    echo "  [ ] Proof location known: /root/proof.txt"
    echo

    # Countdown timer with auto-backup
    while true; do
        NOW=$(date +%s)
        REMAINING=$((END_TIME - NOW))
        [[ $REMAINING -le 0 ]] && break

        HH=$((REMAINING / 3600))
        MM=$(( (REMAINING % 3600) / 60 ))
        SS=$((REMAINING % 60))

        printf "\r${CYAN}[EXAM TIMER]${NC} Time remaining: %02d:%02d:%02d | Backup: %s" \
            "$HH" "$MM" "$SS" "$(ls -t $BACKUP_DIR/*.tar.gz 2>/dev/null | head -n1 | xargs basename 2>/dev/null || echo 'none')"

        # Auto-backup every 10 minutes
        ELAPSED=$((NOW - START_TIME))
        if [[ $((ELAPSED % 600)) -lt 2 && $ELAPSED -gt 5 ]]; then
            BACKUP_NAME="backup_${TARGET//./}_$(date +%H%M).tar.gz"
            tar czf "$BACKUP_DIR/$BACKUP_NAME" \
                "$OUTPUT_BASE/$TARGET/" 2>/dev/null && \
            echo " → Backed up: $BACKUP_NAME" >> "$SESSION_LOG" || true
        fi

        # Warn at 2h, 1h, 30min, 10min
        for WARN_AT in 7200 3600 1800 600; do
            if [[ $REMAINING -eq $WARN_AT ]]; then
                echo
                echo -e "${RED}[!!!] ${HH}h ${MM}m REMAINING IN EXAM!${NC}"
                echo "  Checkpoint: Have you collected proof.txt from all targets?"
            fi
        done

        sleep 2
    done

    echo
    echo -e "${RED}[!!!] EXAM TIME EXPIRED!${NC}"
    echo "  Final backup running..."
    tar czf "$BACKUP_DIR/FINAL_BACKUP_$(date +%H%M).tar.gz" \
        "$OUTPUT_BASE/$TARGET/" 2>/dev/null || true
    echo "  $(date)" >> "$SESSION_LOG"
    echo "=== EXAM ENDED ==" >> "$SESSION_LOG"
}

# ============================================================
# MODE: OSINT
# ============================================================

run_osint() {
    if [[ -f "$MODULE_DIR/recon/osint.sh" ]]; then
        chmod +x "$MODULE_DIR/recon/osint.sh"
        "$MODULE_DIR/recon/osint.sh" "$TARGET" "$TARGET_DIR/01_recon/osint"
    else
        warn "modules/recon/osint.sh not found."
    fi
}

# ============================================================
# MODE: NETWORK MAP
# ============================================================

run_network_map() {
    if [[ -f "$MODULE_DIR/reporting/network_map.sh" ]]; then
        chmod +x "$MODULE_DIR/reporting/network_map.sh"
        "$MODULE_DIR/reporting/network_map.sh" "$OUTPUT_BASE"
    else
        warn "modules/reporting/network_map.sh not found."
    fi
}

# ============================================================
# MODE: WIRELESS
# ============================================================

run_wireless() {
    if [[ -f "$MODULE_DIR/network/wireless_enum.sh" ]]; then
        chmod +x "$MODULE_DIR/network/wireless_enum.sh"
        "$MODULE_DIR/network/wireless_enum.sh" "$TARGET" "${3:-all}" "${4:-}" "${5:-}"
    else
        warn "modules/network/wireless_enum.sh not found."
    fi
}

# ============================================================
# MODE: MITM & RESPONDER
# ============================================================

run_mitm() {
    if [[ -f "$MODULE_DIR/network/mitm_helper.sh" ]]; then
        chmod +x "$MODULE_DIR/network/mitm_helper.sh"
        "$MODULE_DIR/network/mitm_helper.sh" "$TARGET" "${3:-all}"
    else
        warn "modules/network/mitm_helper.sh not found."
    fi
}

# ============================================================
# MODE: IPV6 ENUM
# ============================================================

run_ipv6() {
    if [[ -f "$MODULE_DIR/network/ipv6_enum.sh" ]]; then
        chmod +x "$MODULE_DIR/network/ipv6_enum.sh"
        "$MODULE_DIR/network/ipv6_enum.sh" "$TARGET" "$OUTPUT_BASE/$TARGET/ipv6"
    else
        warn "modules/network/ipv6_enum.sh not found."
    fi
}

# ============================================================
# MODE: DOCKER ESCAPE
# ============================================================

run_docker() {
    if [[ -f "$MODULE_DIR/privesc/docker_escape.sh" ]]; then
        chmod +x "$MODULE_DIR/privesc/docker_escape.sh"
        "$MODULE_DIR/privesc/docker_escape.sh" "${3:-all}"
    else
        warn "modules/privesc/docker_escape.sh not found."
    fi
}

# ============================================================
# MODE: HASH CRACK
# ============================================================

run_hash() {
    if [[ -f "$MODULE_DIR/reporting/hash_crack.sh" ]]; then
        chmod +x "$MODULE_DIR/reporting/hash_crack.sh"
        "$MODULE_DIR/reporting/hash_crack.sh" "$TARGET" "${3:-}"
    else
        warn "modules/reporting/hash_crack.sh not found."
    fi
}

# ============================================================
# MODE: AI-ASSISTED PENTESTING REFERENCE
# ============================================================

run_ai() {
    if [[ -f "$MODULE_DIR/recon/ai_pentest_helper.sh" ]]; then
        chmod +x "$MODULE_DIR/recon/ai_pentest_helper.sh"
        "$MODULE_DIR/recon/ai_pentest_helper.sh" "${3:-all}"
    else
        warn "modules/recon/ai_pentest_helper.sh not found."
    fi
}

# ============================================================
# MODE: PERIMETER DEFENSE EVASION REFERENCE
# ============================================================

run_perimeter() {
    if [[ -f "$MODULE_DIR/network/perimeter_evasion.sh" ]]; then
        chmod +x "$MODULE_DIR/network/perimeter_evasion.sh"
        "$MODULE_DIR/network/perimeter_evasion.sh" "${3:-all}"
    else
        warn "modules/network/perimeter_evasion.sh not found."
    fi
}

# ============================================================
# MODE: ADRECON / POWERVIEW REFERENCE
# ============================================================

run_adrecon() {
    if [[ -f "$MODULE_DIR/ad/adrecon_powerview_helper.sh" ]]; then
        chmod +x "$MODULE_DIR/ad/adrecon_powerview_helper.sh"
        "$MODULE_DIR/ad/adrecon_powerview_helper.sh" "${3:-all}"
    else
        warn "modules/ad/adrecon_powerview_helper.sh not found."
    fi
}

# ============================================================
# MODE: ROE / SCOPE-CREEP TEMPLATE
# ============================================================

run_roe() {
    if [[ -f "$MODULE_DIR/reporting/roe_template.sh" ]]; then
        validate_target; setup_output
        chmod +x "$MODULE_DIR/reporting/roe_template.sh"
        "$MODULE_DIR/reporting/roe_template.sh" "$TARGET_DIR" "${3:-CPENT Engagement}"
    else
        warn "modules/reporting/roe_template.sh not found."
    fi
}

# ============================================================

run_privesc() {
    echo
    echo -e "${CYAN}=== LINUX PRIVILEGE ESCALATION ===${NC}"
    if [[ -f "$MODULE_DIR/privesc/linux_privesc.sh" ]]; then
        chmod +x "$MODULE_DIR/privesc/linux_privesc.sh"
        "$MODULE_DIR/privesc/linux_privesc.sh"
    else
        warn "modules/privesc/linux_privesc.sh not found."
    fi
    echo
    echo -e "${CYAN}=== WINDOWS PRIVILEGE ESCALATION ===${NC}"
    if [[ -f "$MODULE_DIR/privesc/windows_privesc.sh" ]]; then
        chmod +x "$MODULE_DIR/privesc/windows_privesc.sh"
        "$MODULE_DIR/privesc/windows_privesc.sh"
    else
        warn "modules/privesc/windows_privesc.sh not found."
    fi
}

main() {
    [[ $# -ge 1 ]] || usage
    TARGET="$1"
    MODE="${2:-full}"

    # Parse --proxy flag from any argument position
    for arg in "$@"; do
        if [[ "$arg" == --proxy=* ]]; then
            PROXY_ADDR="${arg#--proxy=}"
            PROXY_HOST="${PROXY_ADDR%%:*}"
            PROXY_PORT="${PROXY_ADDR##*:}"
            PROXY_MODE=true
        elif [[ "$arg" == --proxy && -n "${3:-}" ]]; then
            PROXY_ADDR="$3"
            PROXY_HOST="${PROXY_ADDR%%:*}"
            PROXY_PORT="${PROXY_ADDR##*:}"
            PROXY_MODE=true
        fi
    done

    # Strip --proxy argument from MODE if accidentally passed
    [[ "$MODE" == --proxy* ]] && MODE="full"

    if [[ "$PROXY_MODE" == true ]]; then
        warn "PROXY MODE ACTIVE: $PROXY_HOST:$PROXY_PORT"
        warn "Nmap will use -sT -Pn (TCP connect, no ping) for proxychains compatibility"
        export PROXYCHAINS_SOCKS5_HOST="$PROXY_HOST"
        export PROXYCHAINS_SOCKS5_PORT="$PROXY_PORT"
        # Add proxy-safe wrapper around run_nmap calls
        NMAP_PROXY_FLAGS="-sT -Pn"
        warn "Route scans via: proxychains4 -q nmap $NMAP_PROXY_FLAGS $TARGET"
        echo
    fi

    # Non-target modes
    if [[ "$MODE" == "pivot" ]]; then
        run_pivot_ref
        exit 0
    fi

    if [[ "$MODE" == "cheat" ]]; then
        run_cheatsheet
        exit 0
    fi

    if [[ "$MODE" == "privesc" ]]; then
        run_privesc
        exit 0
    fi

    if [[ "$MODE" == "persist" ]]; then
        run_persist
        exit 0
    fi

    if [[ "$MODE" == "cleanup" ]]; then
        run_cleanup
        exit 0
    fi

    if [[ "$MODE" == "spray" ]]; then
        run_spray "$@"
        exit 0
    fi

    if [[ "$MODE" == "osint" ]]; then
        validate_target; setup_output
        run_osint
        exit 0
    fi

    if [[ "$MODE" == "map" ]]; then
        run_network_map
        exit 0
    fi

    if [[ "$MODE" == "exam" ]]; then
        validate_target; setup_output
        run_exam "$@"
        exit 0
    fi

    if [[ "$MODE" == "wireless" ]]; then
        run_wireless "$@"
        exit 0
    fi

    if [[ "$MODE" == "mitm" ]]; then
        run_mitm "$@"
        exit 0
    fi

    if [[ "$MODE" == "ipv6" ]]; then
        run_ipv6
        exit 0
    fi

    if [[ "$MODE" == "docker" ]]; then
        run_docker "$@"
        exit 0
    fi

    if [[ "$MODE" == "hash" ]]; then
        run_hash "$@"
        exit 0
    fi

    if [[ "$MODE" == "ai" ]]; then
        run_ai "$@"
        exit 0
    fi

    if [[ "$MODE" == "perimeter" ]]; then
        run_perimeter "$@"
        exit 0
    fi

    if [[ "$MODE" == "adrecon" ]]; then
        run_adrecon "$@"
        exit 0
    fi

    if [[ "$MODE" == "roe" ]]; then
        run_roe "$@"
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
            # Run UDP in background while TCP enumeration proceeds
            log "Starting UDP scan in background (parallel)..."
            ( run_udp > "$TARGET_DIR/12_other/udp_bg.log" 2>&1 ) &
            UDP_BG_PID=$!
            if [[ -n "${OPEN_PORTS:-}" ]]; then
                detect_and_run "$OPEN_PORTS"
            fi
            run_vuln
            generate_findings
            # Wait for UDP background scan to finish
            if [[ -n "${UDP_BG_PID:-}" ]]; then
                log "Waiting for background UDP scan (PID $UDP_BG_PID) to complete..."
                wait "$UDP_BG_PID" 2>/dev/null || true
                ok "UDP background scan completed."
            fi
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

                # Full numbered web assessment pipeline (previously only
                # runnable one module at a time by hand). Skips web_dirs.sh
                # and web_nikto.sh - web.sh above already does directory
                # brute-force and a Nikto pass, so those two would just
                # duplicate work already done.
                info "Running extended web assessment pipeline..."
                for wm in web_discovery web_fingerprint web_files web_vhosts \
                          web_crawl web_js web_api web_headers web_cors \
                          web_auth_audit web_tls web_nuclei web_nmap web_searchsploit; do
                    [[ -f "$MODULE_DIR/web/${wm}.sh" ]] && run_module "web/${wm}.sh"
                done
                [[ -f "$MODULE_DIR/web/web_report.sh" ]] && run_module "web/web_report.sh"
                [[ -f "$MODULE_DIR/web/web_injection_surface.sh" ]] && run_module "web/web_injection_surface.sh"

                # CMS detection on every discovered web port
                if [[ -f "$MODULE_DIR/web/cms_detect.sh" ]]; then
                    chmod +x "$MODULE_DIR/web/cms_detect.sh"
                    for WEB_PORT in 80 443 8000 8008 8080 8081 8443; do
                        if [[ "$OPEN_PORTS" =~ (^|,)${WEB_PORT}(,|$) ]]; then
                            PROTO="http"
                            [[ "$WEB_PORT" == "443" || "$WEB_PORT" == "8443" ]] && PROTO="https"
                            "$MODULE_DIR/web/cms_detect.sh" "${PROTO}://${TARGET}:${WEB_PORT}" "$TARGET_DIR/03_web/cms_${WEB_PORT}"
                        fi
                    done
                fi
            fi
            generate_summary
            ;;
        ad)
            run_nmap
            [[ -f "$MODULE_DIR/ldap_enum.sh" ]] && run_module "ldap_enum.sh"
            [[ -f "$MODULE_DIR/kerberos_enum.sh" ]] && run_module "kerberos_enum.sh"
            [[ -f "$MODULE_DIR/smb_enum.sh" ]] && run_module "smb_enum.sh"
            [[ -f "$MODULE_DIR/ad_enum.sh" ]] && run_module "ad_enum.sh"
            run_ad_readonly_pipeline
            generate_summary
            ;;
        iot)
            if [[ -f "$MODULE_DIR/iot/iot_enum.sh" ]]; then
                chmod +x "$MODULE_DIR/iot/iot_enum.sh"
                "$MODULE_DIR/iot/iot_enum.sh" "$TARGET" "$TARGET_DIR/12_other/iot"
            else
                warn "modules/iot/iot_enum.sh not found."
            fi
            if [[ -f "$MODULE_DIR/iot/scada_enum.sh" ]]; then
                chmod +x "$MODULE_DIR/iot/scada_enum.sh"
                "$MODULE_DIR/iot/scada_enum.sh" "$TARGET" "$TARGET_DIR/12_other/scada"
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
    info "TIP: Run './cpent.sh <IP> privesc'     for PrivEsc commands"
    info "TIP: Run './modules/cheatsheet.sh pivot' for pivoting reference"
    info "TIP: Run './modules/ad/ad_attack_helper.sh' for AD attack commands"
    info "TIP: Proxy mode: './cpent.sh <IP> full --proxy 127.0.0.1:1080'"
}

main "$@"