#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - ADRecon & PowerView Command Reference
#
# Usage:
#   ./adrecon_powerview_helper.sh [section]
#
# Sections: adrecon | powerview | crossplat | all
#
# ADRecon and PowerView are standard low-privilege AD enumeration
# staples (used from a domain-joined foothold or via a Kerberos
# ticket) that complement the toolkit's existing BloodHound and
# impacket-based tooling (ad_recon.sh, bloodhound_helper.sh,
# ad_attack_helper.sh). Reference/command guide - run from an
# authorized foothold in the assessment.
# ============================================================

set -u

CYAN='\033[0;36m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; RED='\033[0;31m'; NC='\033[0m'

banner() {
    echo -e "${CYAN}"
    echo "============================================================"
    echo "     CPENT ADRECON & POWERVIEW COMMAND REFERENCE"
    echo "============================================================"
    echo -e "${NC}"
}

section() { echo -e "\n${GREEN}═══ $1 ═══${NC}\n"; }
cmd()     { echo -e "  ${YELLOW}\$ ${NC}$1"; }
note()    { echo -e "  ${BLUE}[*]${NC} $1"; }
warn()    { echo -e "  ${RED}[!]${NC} $1"; }

show_adrecon() {
    section "1. ADRECON - Full Domain Snapshot (low-priv, any valid user)"

    note "Windows PowerShell, run from a domain-joined host/foothold:"
    cmd "Import-Module .\\ADRecon.ps1"
    cmd ".\\ADRecon.ps1 -OutputDir C:\\Temp\\adrecon_out"
    echo
    note "Scope to specific collectors only (faster on large domains):"
    cmd ".\\ADRecon.ps1 -Collect Domain,Users,Groups,GPOs,ACLs,Trusts -OutputDir C:\\Temp\\adrecon_out"
    echo
    note "Cross-platform version (adrecon.py) from Kali against a"
    note "reachable DC using valid credentials:"
    cmd "python3 ADRecon.py -d corp.local -u lowuser -p 'Passw0rd!' --dc-ip <DC_IP>"
    echo
    note "Key outputs to review first (in the generated Excel/CSV):"
    echo "  - Domain password policy (lockout threshold before spraying)"
    echo "  - Users with 'Password never expires' or 'PreAuth not required'"
    echo "    (AS-REP roast candidates - cross-check: ad_attack_helper.sh asrep)"
    echo "  - Group membership - Domain Admins, Enterprise Admins, nested groups"
    echo "  - ACLs sheet - GenericAll/WriteDACL/WriteOwner on users or DCs"
    echo "  - Trusts sheet - forest/domain trust direction for lateral scope"
    echo "  - GPOs - misconfigured GPP passwords, logon scripts with creds"
}

show_powerview() {
    section "2. POWERVIEW - Interactive AD Object & ACL Queries"

    note "Load (from a domain-joined foothold or via evil-winrm session):"
    cmd "Import-Module .\\PowerView.ps1"
    echo
    note "Domain / trust overview:"
    cmd "Get-Domain"
    cmd "Get-DomainTrust"
    cmd "Get-ForestDomain"
    echo
    note "User & group enumeration:"
    cmd "Get-DomainUser -Properties samaccountname,memberof,pwdlastset | Format-Table"
    cmd "Get-DomainGroupMember -Identity 'Domain Admins' -Recurse"
    cmd "Get-DomainUser -SPN                       # Kerberoastable accounts"
    cmd "Get-DomainUser -PreauthNotRequired         # AS-REP roastable accounts"
    echo
    note "ACL abuse discovery (the core PowerView value-add over"
    note "read-only enumeration - finds your actual attack path):"
    cmd "Find-InterestingDomainAcl -ResolveGUIDs"
    cmd "Get-DomainObjectAcl -Identity 'Domain Admins' -ResolveGUIDs"
    cmd "Get-ObjectAcl -SamAccountName <targetuser> -ResolveGUIDs | ? {\$_.ActiveDirectoryRights -match 'GenericAll|WriteDACL|WriteOwner'}"
    echo
    note "Delegation abuse discovery:"
    cmd "Get-DomainComputer -Unconstrained                          # unconstrained delegation"
    cmd "Get-DomainUser -TrustedToAuth                               # constrained delegation"
    cmd "Get-DomainComputer -TrustedToAuth"
    cmd "Get-DomainRBCD                                              # resource-based constrained delegation"
    echo
    note "GPO & local admin mapping (find where a user has effective rights):"
    cmd "Get-DomainGPO | select displayname"
    cmd "Find-GPOLocation -Identity <user>                          # where is user a local admin"
    cmd "Get-NetLocalGroupMember -ComputerName <host> -GroupName Administrators"
    echo
    note "Shortest attack path style query (crude, prefer BloodHound"
    note "for a real graph - see bloodhound_helper.sh):"
    cmd "Invoke-UserHunter -CheckAccess               # find hosts where current user has session + is local admin"
}

show_crossplat() {
    section "3. CROSS-PLATFORM ALTERNATIVES (no PowerShell foothold)"

    note "When you only have a Kerberos ticket or plaintext creds from"
    note "Kali, without an interactive Windows shell, use these instead"
    note "of ADRecon/PowerView for equivalent low-priv enumeration:"
    echo
    cmd "impacket-GetADUsers corp.local/lowuser:'Pass123' -dc-ip <DC_IP> -all"
    cmd "bloodhound-python -u lowuser -p 'Pass123' -d corp.local -c All -ns <DC_IP>"
    cmd "ldapdomaindump -u 'corp.local\\lowuser' -p 'Pass123' <DC_IP>"
    cmd "windapsearch.py --dc-ip <DC_IP> -u lowuser@corp.local -p 'Pass123' --da   # Domain Admins"
    cmd "windapsearch.py --dc-ip <DC_IP> -u lowuser@corp.local -p 'Pass123' --privileged-users"
    echo
    note "These feed the same attack-path questions ADRecon/PowerView"
    note "answer, so use whichever fits your current access level -"
    note "PowerView from a Windows foothold, impacket/bloodhound-python"
    note "from Kali with just credentials or a ticket."
}

usage() {
    banner
    echo "Usage: $0 [section]"
    echo
    echo "Sections:"
    echo "  adrecon     ADRecon full-domain snapshot commands"
    echo "  powerview   PowerView interactive query commands"
    echo "  crossplat   Kali-only equivalents (no PS foothold needed)"
    echo "  all         Print everything"
    echo
}

main() {
    banner
    case "${1:-all}" in
        adrecon)    show_adrecon ;;
        powerview)  show_powerview ;;
        crossplat)  show_crossplat ;;
        all)
            show_adrecon; show_powerview; show_crossplat
            ;;
        *) usage; exit 1 ;;
    esac
}

main "$@"
