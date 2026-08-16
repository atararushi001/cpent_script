# ============================================================
# CPENT Toolkit - Windows Local Enumeration
#
# Usage on authorized Windows target:
#   powershell -ExecutionPolicy Bypass -File .\windows_enum.ps1
#
# Enumeration only.
# Does not exploit, modify, or brute-force the system.
# ============================================================

$ErrorActionPreference = "SilentlyContinue"

$TimeStamp = Get-Date -Format "yyyyMMdd_HHmmss"
$Computer = $env:COMPUTERNAME
$Out = ".\windows_enum_${Computer}_${TimeStamp}"

New-Item -ItemType Directory -Force -Path $Out | Out-Null

function Save-Section {
    param(
        [string]$Name,
        [scriptblock]$Command
    )

    Write-Host "[*] Collecting $Name..."

    $File = Join-Path $Out "$Name.txt"

    @"
============================================================
$Name
============================================================

"@ | Out-File $File -Encoding utf8

    & $Command 2>&1 |
        Out-File $File -Append -Encoding utf8
}

Write-Host ""
Write-Host "============================================================"
Write-Host "              WINDOWS ENUMERATION"
Write-Host "============================================================"
Write-Host ""
Write-Host "Target : $Computer"
Write-Host "Output : $Out"
Write-Host ""

# ------------------------------------------------------------
# Identity
# ------------------------------------------------------------

Save-Section "01_identity" {
    whoami /all
}

# ------------------------------------------------------------
# System information
# ------------------------------------------------------------

Save-Section "02_systeminfo" {
    systeminfo
}

# ------------------------------------------------------------
# Environment variables
# ------------------------------------------------------------

Save-Section "03_environment" {
    Get-ChildItem Env:
}

# ------------------------------------------------------------
# Network configuration
# ------------------------------------------------------------

Save-Section "04_network" {
    ipconfig /all
}

# ------------------------------------------------------------
# Routing
# ------------------------------------------------------------

Save-Section "05_routes" {
    route print
}

# ------------------------------------------------------------
# Network connections
# ------------------------------------------------------------

Save-Section "06_connections" {
    netstat -ano
}

# ------------------------------------------------------------
# ARP cache
# ------------------------------------------------------------

Save-Section "07_arp" {
    arp -a
}

# ------------------------------------------------------------
# Local users
# ------------------------------------------------------------

Save-Section "08_users" {
    net user

    Write-Host ""
    Write-Host "Current user:"
    whoami
}

# ------------------------------------------------------------
# Local administrators
# ------------------------------------------------------------

Save-Section "09_local_admins" {
    net localgroup Administrators
}

# ------------------------------------------------------------
# Local groups
# ------------------------------------------------------------

Save-Section "10_groups" {
    net localgroup
}

# ------------------------------------------------------------
# Privileges
# ------------------------------------------------------------

Save-Section "11_privileges" {
    whoami /priv
}

# ------------------------------------------------------------
# Windows services
# ------------------------------------------------------------

Save-Section "12_services" {
    Get-Service |
        Sort-Object Status, Name |
        Format-Table -AutoSize
}

# ------------------------------------------------------------
# Processes
# ------------------------------------------------------------

Save-Section "13_processes" {
    Get-Process |
        Sort-Object ProcessName |
        Format-Table Id, ProcessName, Path -AutoSize
}

# ------------------------------------------------------------
# Scheduled tasks
# ------------------------------------------------------------

Save-Section "14_scheduled_tasks" {
    schtasks /query /fo LIST /v
}

# ------------------------------------------------------------
# Startup locations
# ------------------------------------------------------------

Save-Section "15_startup" {
    Write-Host "[Current-user startup]"
    Get-ChildItem `
        "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup" `
        -Force

    Write-Host ""
    Write-Host "[All-users startup]"
    Get-ChildItem `
        "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup" `
        -Force
}

# ------------------------------------------------------------
# Installed software
# ------------------------------------------------------------

Save-Section "16_installed_software" {
    Get-ItemProperty `
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*" |
        Select-Object DisplayName, DisplayVersion, Publisher, InstallDate |
        Sort-Object DisplayName |
        Format-Table -AutoSize
}

# ------------------------------------------------------------
# Windows Defender status
# ------------------------------------------------------------

Save-Section "17_defender" {
    if (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue) {
        Get-MpComputerStatus
    }
    else {
        Write-Host "Windows Defender cmdlets unavailable."
    }
}

# ------------------------------------------------------------
# Firewall profiles
# ------------------------------------------------------------

Save-Section "18_firewall" {
    if (Get-Command Get-NetFirewallProfile -ErrorAction SilentlyContinue) {
        Get-NetFirewallProfile |
            Format-List Name, Enabled, DefaultInboundAction,
            DefaultOutboundAction
    }
    else {
        netsh advfirewall show allprofiles
    }
}

# ------------------------------------------------------------
# SMB configuration
# ------------------------------------------------------------

Save-Section "19_smb" {
    if (Get-Command Get-SmbServerConfiguration -ErrorAction SilentlyContinue) {
        Get-SmbServerConfiguration |
            Select-Object EnableSMB1Protocol,
            EnableSMB2Protocol,
            RequireSecuritySignature,
            EnableSecuritySignature
    }
    else {
        Write-Host "SMB PowerShell cmdlets unavailable."
    }
}

# ------------------------------------------------------------
# Shares
# ------------------------------------------------------------

Save-Section "20_shares" {
    Get-SmbShare |
        Format-Table Name, Path, Description -AutoSize
}

# ------------------------------------------------------------
# Domain information
# ------------------------------------------------------------

Save-Section "21_domain" {
    whoami /fqdn

    Write-Host ""

    if (Get-Command Get-CimInstance -ErrorAction SilentlyContinue) {
        Get-CimInstance Win32_ComputerSystem |
            Select-Object Name, Domain, PartOfDomain, UserName
    }

    Write-Host ""

    if (Get-Command nltest.exe -ErrorAction SilentlyContinue) {
        nltest /dsgetdc:$env:USERDNSDOMAIN
    }
}

# ------------------------------------------------------------
# PowerShell history
# ------------------------------------------------------------

Save-Section "22_powershell_history" {
    $History = (Get-PSReadLineOption).HistorySavePath

    Write-Host "History path:"
    Write-Host $History

    Write-Host ""

    if ($History -and (Test-Path $History)) {
        Get-Content $History
    }
}

# ------------------------------------------------------------
# Interesting files in common locations
# ------------------------------------------------------------

Save-Section "23_common_files" {

    $Locations = @(
        "C:\Users",
        "C:\ProgramData",
        "C:\inetpub\wwwroot"
    )

    foreach ($Location in $Locations) {

        if (Test-Path $Location) {

            Write-Host "===== $Location ====="

            Get-ChildItem `
                -Path $Location `
                -Recurse `
                -File `
                -ErrorAction SilentlyContinue |
                Where-Object {
                    $_.Extension -match
                    '\.(config|ini|xml|json|yml|yaml|txt|ps1|bat|cmd)$'
                } |
                Select-Object FullName
        }
    }
}

# ------------------------------------------------------------
# PATH
# ------------------------------------------------------------

Save-Section "24_path" {

    Write-Host "PATH:"
    $env:Path

    Write-Host ""
    Write-Host "PATH directories:"
    $env:Path -split ';'
}

# ------------------------------------------------------------
# Temp directory permissions
# ------------------------------------------------------------

Save-Section "25_temp_permissions" {

    $TempLocations = @(
        $env:TEMP,
        "C:\Windows\Temp"
    )

    foreach ($Path in $TempLocations) {

        if (Test-Path $Path) {

            Write-Host "===== $Path ====="

            Get-Acl $Path |
                Format-List
        }
    }
}

# ------------------------------------------------------------
# Generate summary
# ------------------------------------------------------------

$Summary = Join-Path $Out "SUMMARY.txt"

@"
============================================================
             WINDOWS ENUMERATION SUMMARY
============================================================

Computer:
$Computer

User:
$env:USERNAME

Domain:
$env:USERDOMAIN

Date:
$(Get-Date)

------------------------------------------------------------
IDENTITY
------------------------------------------------------------
"@ | Out-File $Summary -Encoding utf8

whoami /all |
    Out-File $Summary -Append -Encoding utf8

@"

------------------------------------------------------------
LOCAL ADMINISTRATORS
------------------------------------------------------------
"@ | Out-File $Summary -Append -Encoding utf8

net localgroup Administrators |
    Out-File $Summary -Append -Encoding utf8

@"

------------------------------------------------------------
CURRENT PRIVILEGES
------------------------------------------------------------
"@ | Out-File $Summary -Append -Encoding utf8

whoami /priv |
    Out-File $Summary -Append -Encoding utf8

@"

------------------------------------------------------------
NETWORK CONNECTIONS
------------------------------------------------------------
"@ | Out-File $Summary -Append -Encoding utf8

netstat -ano |
    Out-File $Summary -Append -Encoding utf8

@"

------------------------------------------------------------
DOMAIN
------------------------------------------------------------
"@ | Out-File $Summary -Append -Encoding utf8

if (Get-Command Get-CimInstance -ErrorAction SilentlyContinue) {
    Get-CimInstance Win32_ComputerSystem |
        Select-Object Name, Domain, PartOfDomain, UserName |
        Out-File $Summary -Append -Encoding utf8
}

@"

------------------------------------------------------------
OUTPUT FILES
------------------------------------------------------------
"@ | Out-File $Summary -Append -Encoding utf8

Get-ChildItem $Out -File |
    Select-Object -ExpandProperty Name |
    Sort-Object |
    Out-File $Summary -Append -Encoding utf8

Write-Host ""
Write-Host "[+] Windows enumeration completed."
Write-Host "[+] Results saved to: $Out"
Write-Host ""