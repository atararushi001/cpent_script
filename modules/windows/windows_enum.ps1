# ============================================================
# CPENT Toolkit - Windows Enumeration
#
# Usage:
#   .\windows_enum.ps1 -OutputDir C:\Temp\cpent-windows
#
# Run on an authorized Windows lab/assessment host.
# Enumeration only - no exploitation or credential attacks.
# ============================================================

[CmdletBinding()]
param(
    [Parameter(Mandatory=$false)]
    [string]$OutputDir = ".\windows_enum"
)

$ErrorActionPreference = "SilentlyContinue"

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

function Write-Section {
    param([string]$Title, [string]$Path)
    "============================================================" | Out-File -FilePath $Path -Append
    $Title | Out-File -FilePath $Path -Append
    "============================================================" | Out-File -FilePath $Path -Append
}

Write-Host "[*] Windows enumeration started..." -ForegroundColor Cyan
Write-Host "[*] Output: $OutputDir"

# ------------------------------------------------------------
# System / OS information
# ------------------------------------------------------------

Write-Host "[*] Collecting system information..."

$system = Join-Path $OutputDir "01_system.txt"

Write-Section "SYSTEM INFORMATION" $system
Get-ComputerInfo |
    Select-Object WindowsProductName, WindowsVersion, OsBuildNumber,
        CsName, CsDomain, CsDomainRole, OsArchitecture |
    Format-List |
    Out-File $system -Append

"`n=== HOSTNAME ===" | Out-File $system -Append
hostname | Out-File $system -Append

"`n=== WHOAMI ===" | Out-File $system -Append
whoami /all | Out-File $system -Append

"`n=== ENVIRONMENT ===" | Out-File $system -Append
Get-ChildItem Env: |
    Sort-Object Name |
    Format-Table -AutoSize |
    Out-File $system -Append

# ------------------------------------------------------------
# Users / groups
# ------------------------------------------------------------

Write-Host "[*] Enumerating local users and groups..."

$users = Join-Path $OutputDir "02_users_groups.txt"

Write-Section "LOCAL USERS" $users
Get-LocalUser |
    Select-Object Name, Enabled, LastLogon, PasswordRequired, PasswordExpires |
    Format-Table -AutoSize |
    Out-File $users -Append

"`n=== LOCAL GROUPS ===" | Out-File $users -Append
Get-LocalGroup |
    Select-Object Name, Description |
    Format-Table -AutoSize |
    Out-File $users -Append

"`n=== ADMINISTRATORS GROUP ===" | Out-File $users -Append
Get-LocalGroupMember -Group "Administrators" |
    Format-Table -AutoSize |
    Out-File $users -Append

# ------------------------------------------------------------
# Network configuration
# ------------------------------------------------------------

Write-Host "[*] Collecting network information..."

$network = Join-Path $OutputDir "03_network.txt"

Write-Section "NETWORK CONFIGURATION" $network
ipconfig /all | Out-File $network -Append

"`n=== ROUTES ===" | Out-File $network -Append
route print | Out-File $network -Append

"`n=== LISTENING CONNECTIONS ===" | Out-File $network -Append
Get-NetTCPConnection -State Listen |
    Sort-Object LocalPort |
    Select-Object LocalAddress, LocalPort, OwningProcess |
    Format-Table -AutoSize |
    Out-File $network -Append

"`n=== ARP ===" | Out-File $network -Append
arp -a | Out-File $network -Append

# ------------------------------------------------------------
# Services / scheduled tasks
# ------------------------------------------------------------

Write-Host "[*] Enumerating services and scheduled tasks..."

$services = Join-Path $OutputDir "04_services_tasks.txt"

Write-Section "SERVICES" $services
Get-CimInstance Win32_Service |
    Select-Object Name, DisplayName, State, StartMode, StartName, PathName |
    Sort-Object Name |
    Format-Table -Wrap -AutoSize |
    Out-File $services -Append

"`n=== SCHEDULED TASKS ===" | Out-File $services -Append
Get-ScheduledTask |
    Where-Object {$_.State -ne "Disabled"} |
    Select-Object TaskName, TaskPath, State |
    Sort-Object TaskPath, TaskName |
    Format-Table -AutoSize |
    Out-File $services -Append

# ------------------------------------------------------------
# Installed software / updates
# ------------------------------------------------------------

Write-Host "[*] Collecting software and update information..."

$software = Join-Path $OutputDir "05_software_updates.txt"

Write-Section "INSTALLED HOTFIXES" $software
Get-HotFix |
    Sort-Object InstalledOn -Descending |
    Select-Object HotFixID, Description, InstalledOn |
    Format-Table -AutoSize |
    Out-File $software -Append

"`n=== INSTALLED SOFTWARE (REGISTRY) ===" | Out-File $software -Append
$uninstallPaths = @(
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
)

foreach ($path in $uninstallPaths) {
    Get-ItemProperty $path |
        Where-Object {$_.DisplayName} |
        Select-Object DisplayName, DisplayVersion, Publisher |
        Sort-Object DisplayName -Unique |
        Format-Table -AutoSize |
        Out-File $software -Append
}

# ------------------------------------------------------------
# Security / policy information
# ------------------------------------------------------------

Write-Host "[*] Collecting security policy information..."

$security = Join-Path $OutputDir "06_security_policy.txt"

Write-Section "SECURITY POLICY" $security

"=== LOCAL SECURITY POLICY ===" | Out-File $security -Append
secedit /export /cfg "$OutputDir\secpol.cfg" /quiet | Out-Null

if (Test-Path "$OutputDir\secpol.cfg") {
    Get-Content "$OutputDir\secpol.cfg" |
        Select-String -Pattern "MinimumPasswordLength|PasswordComplexity|LockoutBadCount|MaximumPasswordAge" |
        Out-File $security -Append
}

"`n=== WINDOWS DEFENDER STATUS ===" | Out-File $security -Append
Get-MpComputerStatus |
    Select-Object AMServiceEnabled, AntivirusEnabled, RealTimeProtectionEnabled,
        IoavProtectionEnabled, NISEnabled |
    Format-List |
    Out-File $security -Append

"`n=== FIREWALL PROFILES ===" | Out-File $security -Append
Get-NetFirewallProfile |
    Select-Object Name, Enabled, DefaultInboundAction, DefaultOutboundAction |
    Format-Table -AutoSize |
    Out-File $security -Append

# ------------------------------------------------------------
# Interesting writable locations
# ------------------------------------------------------------

Write-Host "[*] Checking common writable locations..."

$files = Join-Path $OutputDir "07_file_permissions.txt"

Write-Section "FILE / DIRECTORY PERMISSION INDICATORS" $files

$pathsToCheck = @(
    "$env:ProgramFiles",
    "${env:ProgramFiles(x86)}",
    "$env:ProgramData",
    "$env:PUBLIC"
)

foreach ($base in $pathsToCheck) {
    if (Test-Path $base) {
        "=== $base ===" | Out-File $files -Append
        Get-ChildItem $base -Directory -ErrorAction SilentlyContinue |
            Select-Object FullName |
            ForEach-Object {
                $_.FullName
            } |
            Out-File $files -Append
    }
}

# ------------------------------------------------------------
# PowerShell / execution environment
# ------------------------------------------------------------

Write-Host "[*] Collecting PowerShell information..."

$psinfo = Join-Path $OutputDir "08_powershell.txt"

Write-Section "POWERSHELL INFORMATION" $psinfo

$PSVersionTable | Out-String | Out-File $psinfo -Append

"`n=== EXECUTION POLICY ===" | Out-File $psinfo -Append
Get-ExecutionPolicy -List |
    Format-Table -AutoSize |
    Out-File $psinfo -Append

"`n=== POWERSHELL PATH ===" | Out-File $psinfo -Append
$env:PATH | Out-File $psinfo -Append

# ------------------------------------------------------------
# Domain / AD indicators
# ------------------------------------------------------------

Write-Host "[*] Collecting domain indicators..."

$domain = Join-Path $OutputDir "09_domain_indicators.txt"

Write-Section "DOMAIN / AD INDICATORS" $domain

$cs = Get-CimInstance Win32_ComputerSystem

$cs |
    Select-Object Name, Domain, PartOfDomain, DomainRole |
    Format-List |
    Out-File $domain -Append

"`n=== LOGON SERVER ===" | Out-File $domain -Append
$env:LOGONSERVER | Out-File $domain -Append

"`n=== USER DOMAIN ===" | Out-File $domain -Append
$env:USERDOMAIN | Out-File $domain -Append

"`n=== DOMAIN CONTROLLERS (DNS) ===" | Out-File $domain -Append
if ($cs.PartOfDomain) {
    try {
        Resolve-DnsName -Type SRV "_ldap._tcp.dc._msdcs.$($cs.Domain)" |
            Select-Object Name, Type, NameHost, Port |
            Format-Table -AutoSize |
            Out-File $domain -Append
    } catch {}
}

# ------------------------------------------------------------
# Create triage index
# ------------------------------------------------------------

Write-Host "[*] Creating Windows enumeration triage index..."

$index = Join-Path $OutputDir "10_triage_index.txt"

Write-Section "WINDOWS ENUMERATION INDICATORS" $index

Get-ChildItem $OutputDir -Filter "*.txt" |
    Where-Object {$_.Name -ne "10_triage_index.txt"} |
    ForEach-Object {
        Select-String -Path $_.FullName `
            -Pattern "Administrators|Enabled|PartOfDomain|Domain|Listen|Running|Automatic|Unquoted|Writable|Everyone|Users|Password|Defender|Firewall|HotFix|ProgramData|LOGONSERVER" `
            -SimpleMatch:$false |
            Select-Object Path, LineNumber, Line
    } |
    Select-Object -First 1500 |
    Format-Table -Wrap -AutoSize |
    Out-File $index

# ------------------------------------------------------------
# Summary
# ------------------------------------------------------------

$summary = Join-Path $OutputDir "WINDOWS_ENUM_SUMMARY.txt"

@"
============================================================
WINDOWS ENUMERATION SUMMARY
============================================================
Computer: $env:COMPUTERNAME
User: $env:USERNAME
Domain: $env:USERDOMAIN
Date: $(Get-Date)

Review:
  01_system.txt
  02_users_groups.txt
  03_network.txt
  04_services_tasks.txt
  05_software_updates.txt
  06_security_policy.txt
  07_file_permissions.txt
  08_powershell.txt
  09_domain_indicators.txt
  10_triage_index.txt

IMPORTANT:
This module performs enumeration and triage only. Findings must
be validated in the authorized assessment context before further
testing or reporting.

============================================================
"@ | Out-File $summary

Remove-Item "$OutputDir\secpol.cfg" -Force -ErrorAction SilentlyContinue

Write-Host "[+] Windows enumeration completed." -ForegroundColor Green
Write-Host "[+] Results: $OutputDir" -ForegroundColor Green