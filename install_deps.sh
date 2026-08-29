#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Dependency Installer
#
# Usage:
#   ./install_deps.sh           # Check & install all tools
#   ./install_deps.sh check     # Only check, don't install
#   ./install_deps.sh download  # Only download binaries (no apt)
#
# Authorized lab/assessment environments only (Kali Linux).
# ============================================================

set -u

MODE="${1:-install}"

# This script is meant to be run as a normal user - it escalates via
# `sudo` internally exactly where needed (apt-get, moving binaries into
# root-owned /usr/local/bin). Running the whole script itself with
# `sudo` sets $HOME to /root instead of the real user's home, so every
# path derived from $HOME (privesc tool downloads, firmwalker's clone
# destination) silently splits into a second, empty-to-everyone-else
# directory tree under /root - tools installed in a normal, unprivileged
# run then show up as "missing" here even though they're right there.
# Resolve the invoking user's real home via $SUDO_USER so this can't
# happen even if the script IS run with sudo by mistake.
REAL_HOME="$HOME"
if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != "root" ]]; then
    SUDO_USER_HOME="$(getent passwd "$SUDO_USER" 2>/dev/null | cut -d: -f6)"
    [[ -n "$SUDO_USER_HOME" ]] && REAL_HOME="$SUDO_USER_HOME"
fi

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'

ok()      { echo -e "${GREEN}[✓]${NC} $1"; }
warn()    { echo -e "${YELLOW}[!]${NC} $1"; }
info()    { echo -e "${BLUE}[*]${NC} $1"; }
missing() { echo -e "${RED}[✗]${NC} $1 — MISSING"; }
label()   { echo -e "\n${CYAN}━━━ $1 ━━━${NC}"; }

MISSING_COUNT=0
INSTALLED_COUNT=0

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║        CPENT TOOLKIT DEPENDENCY CHECKER & INSTALLER      ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo "Mode: $MODE"
echo

check_tool() {
    local name="$1"
    if command -v "$name" >/dev/null 2>&1; then
        ok "$name ($(command -v "$name"))"
        INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
        return 0
    else
        missing "$name"
        MISSING_COUNT=$((MISSING_COUNT + 1))
        return 1
    fi
}

apt_install() {
    local pkg="$1"
    if [[ "$MODE" == "install" ]]; then
        info "Installing $pkg..."
        sudo apt-get install -y "$pkg" >/dev/null 2>&1 && ok "Installed: $pkg" || warn "Failed to install: $pkg"
    fi
}

pip_install() {
    local pkg="$1"
    if [[ "$MODE" == "install" ]]; then
        info "pip3 install $pkg..."
        local errlog; errlog="$(mktemp)"
        if pip3 install "$pkg" --quiet >"$errlog" 2>&1; then
            ok "pip3: $pkg"
        elif pip3 install "$pkg" --quiet --break-system-packages >"$errlog" 2>&1; then
            ok "pip3 (--break-system-packages): $pkg"
        elif command -v pipx >/dev/null 2>&1 && pipx install "$pkg" >"$errlog" 2>&1; then
            ok "pipx: $pkg"
        else
            warn "Failed: pip3 install $pkg"
            echo "    Kali/Debian blocks bare pip3 installs (PEP 668). Try manually:"
            echo "      pip3 install $pkg --break-system-packages"
            echo "      # or: pipx install $pkg"
            if [[ -s "$errlog" ]]; then
                echo "    Last error (tail):"
                tail -n 5 "$errlog" | sed 's/^/      /'
            fi
        fi
        rm -f "$errlog"
    fi
}

# Checks a Python library via `import`, since libraries like pwntools have
# no matching command-line binary and `command -v pwntools` would always
# report missing even when the library is correctly installed.
check_python_lib() {
    local display="$1" mod="$2"
    if python3 -c "import $mod" >/dev/null 2>&1; then
        ok "$display (python3 import '$mod')"
        INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
        return 0
    else
        missing "$display"
        MISSING_COUNT=$((MISSING_COUNT + 1))
        return 1
    fi
}

# ─────────────────────────────────────────────
# Core Scanning Tools
# ─────────────────────────────────────────────
label "CORE SCANNING & ENUMERATION"
check_tool nmap          || apt_install nmap
check_tool masscan       || apt_install masscan
check_tool nc            || apt_install netcat-openbsd
check_tool curl          || apt_install curl
check_tool wget          || apt_install wget
check_tool whois         || apt_install whois
check_tool dig           || apt_install dnsutils
check_tool nslookup      || apt_install dnsutils

# ─────────────────────────────────────────────
# Web Exploitation Tools
# ─────────────────────────────────────────────
label "WEB EXPLOITATION"
check_tool gobuster      || apt_install gobuster
check_tool ffuf          || apt_install ffuf
check_tool feroxbuster   || apt_install feroxbuster
check_tool nikto         || apt_install nikto
check_tool whatweb       || apt_install whatweb
check_tool wpscan        || apt_install wpscan
check_tool sqlmap        || apt_install sqlmap
check_tool cewl          || apt_install cewl
check_tool scrot         || apt_install scrot
check_tool cutycapt      || apt_install cutycapt
check_tool theHarvester  || apt_install theharvester
check_tool burpsuite 2>/dev/null || warn "BurpSuite: manual install from portswigger.net"

# ─────────────────────────────────────────────
# SMB / AD Tools
# ─────────────────────────────────────────────
label "SMB / ACTIVE DIRECTORY"
check_tool smbclient     || apt_install smbclient
check_tool enum4linux    || apt_install enum4linux
check_tool enum4linux-ng || apt_install enum4linux-ng
check_tool rpcclient     || apt_install smbclient
check_tool crackmapexec  || apt_install crackmapexec
check_tool evil-winrm    || gem install evil-winrm 2>/dev/null
check_tool bloodhound    || apt_install bloodhound
check_tool neo4j         || apt_install neo4j
check_tool kerbrute      || {
    # kerbrute isn't in Kali's apt repos - it's a Go binary distributed
    # only as a GitHub release. ad_full_attack.sh's Phase 1 (user
    # enumeration) checks for it first and falls back to a weaker
    # method without it, so it's worth fetching here rather than
    # leaving it permanently unaddressed.
    if [[ "$MODE" == "install" || "$MODE" == "download" ]]; then
        info "Downloading kerbrute..."
        KERBRUTE_URL="https://github.com/ropnop/kerbrute/releases/latest/download/kerbrute_linux_amd64"
        # /usr/local/bin is root-owned - download to /tmp first (no sudo
        # needed for the network fetch itself), then sudo the final move
        # into place, same pattern as the chisel block below.
        wget -q "$KERBRUTE_URL" -O /tmp/kerbrute 2>/dev/null && \
        sudo mv /tmp/kerbrute /usr/local/bin/kerbrute && \
        sudo chmod +x /usr/local/bin/kerbrute && \
        ok "kerbrute installed to /usr/local/bin/kerbrute" || \
        warn "kerbrute download failed. Get from: https://github.com/ropnop/kerbrute/releases"
    else
        warn "kerbrute: download from https://github.com/ropnop/kerbrute/releases"
    fi
}

# ─────────────────────────────────────────────
# Impacket Suite
# ─────────────────────────────────────────────
label "IMPACKET SUITE"
for tool in impacket-secretsdump impacket-GetUserSPNs impacket-GetNPUsers \
            impacket-psexec impacket-wmiexec impacket-smbexec impacket-ticketer; do
    check_tool "$tool" || true
done
if ! command -v impacket-secretsdump >/dev/null 2>&1; then
    warn "Impacket missing. Install:"
    echo "  pip3 install impacket"
    echo "  # or: sudo apt install python3-impacket impacket-scripts"
    [[ "$MODE" == "install" ]] && pip_install impacket
fi

# ─────────────────────────────────────────────
# Password Attacks
# ─────────────────────────────────────────────
label "PASSWORD ATTACKS"
check_tool hashcat       || apt_install hashcat
check_tool john          || apt_install john
check_tool hydra         || apt_install hydra
check_tool medusa        || apt_install medusa
check_tool crunch        || apt_install crunch

# ─────────────────────────────────────────────
# Exploitation Frameworks
# ─────────────────────────────────────────────
label "EXPLOITATION FRAMEWORKS"
check_tool msfconsole    || warn "Metasploit: curl https://raw.githubusercontent.com/rapid7/metasploit-omnibus/master/config/templates/metasploit-framework-wrappers/msfupdate.erb | sudo sh"
check_tool searchsploit  || apt_install exploitdb

# ─────────────────────────────────────────────
# Pivoting Tools
# ─────────────────────────────────────────────
label "PIVOTING & TUNNELING"
check_tool chisel        || {
    if [[ "$MODE" == "install" || "$MODE" == "download" ]]; then
        info "Downloading Chisel..."
        CHISEL_URL="https://github.com/jpillora/chisel/releases/latest/download/chisel_linux_amd64.gz"
        # /usr/local/bin is root-owned - the mv/chmod into place need sudo
        # even though the download itself (to /tmp) doesn't.
        wget -q "$CHISEL_URL" -O /tmp/chisel.gz 2>/dev/null && \
        gunzip -f /tmp/chisel.gz && sudo mv /tmp/chisel /usr/local/bin/chisel && \
        sudo chmod +x /usr/local/bin/chisel && ok "chisel installed to /usr/local/bin/chisel" || \
        warn "chisel download failed. Get from: https://github.com/jpillora/chisel/releases"
    fi
}
check_tool proxychains4  || apt_install proxychains4
check_tool socat         || apt_install socat
check_tool sshuttle      || apt_install sshuttle
check_tool plink         || warn "plink: download PuTTY suite from putty.org"
check_tool responder     || apt_install responder
check_tool bettercap     || apt_install bettercap
check_tool arpspoof      || apt_install dsniff
check_tool onesixtyone   || apt_install onesixtyone

# ─────────────────────────────────────────────
# Wireless Tools
# ─────────────────────────────────────────────
label "WIRELESS ATTACKS"
check_tool aircrack-ng   || apt_install aircrack-ng
check_tool airodump-ng   || apt_install aircrack-ng
check_tool aireplay-ng   || apt_install aircrack-ng
check_tool reaver        || apt_install reaver
check_tool bully         || apt_install bully
check_tool wash          || apt_install reaver

# ─────────────────────────────────────────────
# Binary / BOF Tools
# ─────────────────────────────────────────────
label "BINARY EXPLOITATION"
check_tool gdb           || apt_install gdb
check_tool gdbserver     || apt_install gdbserver
check_tool checksec      || apt_install checksec
check_tool ROPgadget     || pip_install ROPgadget
check_tool objdump       || apt_install binutils
check_tool readelf       || apt_install binutils
check_tool strings       || apt_install binutils
check_python_lib pwntools pwn || {
    # Kali ships a prebuilt python3-pwntools apt package - more reliable
    # than pip here, since pwntools' C-extension deps (unicorn, capstone)
    # can fail to build from source against newer Python versions.
    apt_install python3-pwntools
    python3 -c "import pwn" >/dev/null 2>&1 || pip_install pwntools
}

# ─────────────────────────────────────────────
# IoT / Firmware Tools
# ─────────────────────────────────────────────
label "IOT & FIRMWARE"
check_tool binwalk       || apt_install binwalk
FW_DIR="${REAL_HOME}/tools/firmwalker"
if command -v firmwalker >/dev/null 2>&1; then
    ok "firmwalker ($(command -v firmwalker))"
    INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
elif [[ -d "$FW_DIR" ]]; then
    ok "firmwalker already at: $FW_DIR"
    INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
else
    missing "firmwalker"
    MISSING_COUNT=$((MISSING_COUNT + 1))
    if [[ "$MODE" == "install" || "$MODE" == "download" ]]; then
        info "Cloning firmwalker..."
        git clone -q https://github.com/craigz28/firmwalker "$FW_DIR" 2>/dev/null && \
            chmod +x "$FW_DIR"/firmwalker.sh 2>/dev/null && \
            ok "firmwalker → $FW_DIR/firmwalker.sh" || \
            warn "firmwalker clone failed. Get from: https://github.com/craigz28/firmwalker"
    else
        warn "firmwalker: git clone https://github.com/craigz28/firmwalker"
    fi
fi
check_tool mosquitto_sub || apt_install mosquitto-clients
check_tool snmpwalk      || apt_install snmp

# ─────────────────────────────────────────────
# PrivEsc Tools to Download
# ─────────────────────────────────────────────
label "PRIVESC TOOLS (Download)"

TOOLS_DIR="${REAL_HOME}/tools/privesc"
mkdir -p "$TOOLS_DIR"

download_if_missing() {
    local name="$1" url="$2" dest="$3"
    if [[ ! -f "$dest" ]]; then
        if [[ "$MODE" == "install" || "$MODE" == "download" ]]; then
            info "Downloading $name..."
            wget -q "$url" -O "$dest" 2>/dev/null && chmod +x "$dest" && ok "$name → $dest" || warn "Failed: $name"
        else
            missing "$name (run with 'install' or 'download' to get)"
        fi
    else
        ok "$name already at: $dest"
    fi
}

download_if_missing "LinPEAS" \
    "https://github.com/carlospolop/PEASS-ng/releases/latest/download/linpeas.sh" \
    "$TOOLS_DIR/linpeas.sh"

download_if_missing "WinPEAS.exe" \
    "https://github.com/carlospolop/PEASS-ng/releases/latest/download/winPEASx64.exe" \
    "$TOOLS_DIR/winPEASx64.exe"

download_if_missing "pspy64" \
    "https://github.com/DominicBreuker/pspy/releases/latest/download/pspy64" \
    "$TOOLS_DIR/pspy64"

download_if_missing "PrintSpoofer64.exe" \
    "https://github.com/itm4n/PrintSpoofer/releases/latest/download/PrintSpoofer64.exe" \
    "$TOOLS_DIR/PrintSpoofer64.exe"

download_if_missing "GodPotato.exe" \
    "https://github.com/BeichenDream/GodPotato/releases/latest/download/GodPotato-NET4.exe" \
    "$TOOLS_DIR/GodPotato-NET4.exe"

download_if_missing "PwnKit" \
    "https://raw.githubusercontent.com/ly4k/PwnKit/main/PwnKit" \
    "$TOOLS_DIR/PwnKit"

download_if_missing "Watson.exe" \
    "https://github.com/rasta-mouse/Watson/releases/download/v2.0/Watson.exe" \
    "$TOOLS_DIR/Watson.exe"

# ─────────────────────────────────────────────
# Wordlists Check
# ─────────────────────────────────────────────
label "WORDLISTS"

# Checks a set of candidate paths for the same logical wordlist and
# passes if any one of them exists. Upstream SecLists periodically
# renames files (e.g. the "10 million passwords" series is now under
# the xato-net-* prefix) and some classic lists like DirBuster's
# directory-list-2.3-medium.txt live under /usr/share/wordlists/
# instead of seclists entirely - a single fixed path was a guaranteed
# false positive against a real, populated install.
check_wordlist() {
    local label="$1"; shift
    local candidate
    for candidate in "$@"; do
        if [[ -f "$candidate" ]]; then
            ok "$label -> $candidate"
            return 0
        fi
    done
    missing "$label (checked: $*)"
    SECLISTS_MISSING=true
    return 1
}

SECLISTS_MISSING=false
check_wordlist "rockyou" \
    "/usr/share/wordlists/rockyou.txt"
check_wordlist "directory-list-medium" \
    "/usr/share/seclists/Discovery/Web-Content/directory-list-2.3-medium.txt" \
    "/usr/share/wordlists/dirbuster/directory-list-2.3-medium.txt" \
    "/usr/share/seclists/Discovery/Web-Content/raft-medium-directories.txt"
check_wordlist "web-content-common" \
    "/usr/share/seclists/Discovery/Web-Content/common.txt" \
    "/usr/share/wordlists/dirb/common.txt"
check_wordlist "top-1000-passwords" \
    "/usr/share/seclists/Passwords/Common-Credentials/10-million-password-list-top-1000.txt" \
    "/usr/share/seclists/Passwords/Common-Credentials/xato-net-10-million-passwords-1000.txt" \
    "/usr/share/seclists/Passwords/Common-Credentials/2023-200_most_used_passwords.txt"
check_wordlist "usernames" \
    "/usr/share/seclists/Usernames/Names/names.txt"

if [[ "$SECLISTS_MISSING" == true && "$MODE" == "install" ]]; then
    info "Installing SecLists..."
    sudo apt-get install -y seclists >/dev/null 2>&1
    [[ -f "/usr/share/wordlists/rockyou.txt.gz" ]] && \
        sudo gunzip /usr/share/wordlists/rockyou.txt.gz 2>/dev/null || true

    # The Kali seclists package populates /usr/share/seclists via a
    # postinst download step that can fail/truncate silently under
    # apt-get's suppressed output above. A handful of files (some present,
    # some missing) usually means that step didn't fully complete, not
    # that upstream renamed a file that has existed unchanged for years.
    SECLISTS_FILE_COUNT=$(find /usr/share/seclists -type f 2>/dev/null | wc -l)
    if [[ "$SECLISTS_FILE_COUNT" -lt 100 ]]; then
        warn "/usr/share/seclists only has $SECLISTS_FILE_COUNT files - the apt"
        warn "package's post-install download likely failed/truncated silently."
        warn "For the full, reliable wordlist set, replace it with a direct clone:"
        echo "    sudo rm -rf /usr/share/seclists"
        echo "    sudo git clone --depth 1 https://github.com/danielmiessler/SecLists /usr/share/seclists"
    fi
fi

if [[ "$SECLISTS_MISSING" == true ]]; then
    warn "Some wordlist filenames above may also have been renamed/reorganized"
    warn "upstream in a newer SecLists release. If /usr/share/seclists exists"
    warn "and has substantial content, locate the current equivalent instead"
    warn "of assuming it's absent, e.g.:"
    echo "    find /usr/share/seclists -iname '*medium*'"
    echo "    find /usr/share/seclists -iname '*top-1000*' -o -iname '*most_used*'"
fi

# ─────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────
echo
echo "============================================================"
echo "                DEPENDENCY CHECK SUMMARY"
echo "============================================================"
echo "Mode           : $MODE"
echo "Installed/OK   : $INSTALLED_COUNT"
echo "Missing        : $MISSING_COUNT"
if [[ "$MISSING_COUNT" -gt 0 ]]; then
    warn "Run '$0 install' to install all missing tools."
else
    ok "All dependencies satisfied!"
fi
echo "PrivEsc tools  : $TOOLS_DIR"
echo "============================================================"
