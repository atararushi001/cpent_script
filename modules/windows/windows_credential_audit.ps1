# CPENT Toolkit - Windows Credential Exposure Audit
# Authorized Windows lab/assessment hosts only.
# Does not dump password stores or secret values.

param([string]$OutputDir = ".\windows_credentials")

$ErrorActionPreference = "SilentlyContinue"
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

"WINDOWS CREDENTIAL EXPOSURE AUDIT" | Out-File "$OutputDir\01_summary.txt"
"Date: $(Get-Date)" | Out-File "$OutputDir\01_summary.txt" -Append

"`n=== ENVIRONMENT VARIABLE NAMES ===" | Out-File "$OutputDir\02_environment.txt"
Get-ChildItem Env: | Select-Object Name | Sort-Object Name |
    Out-File "$OutputDir\02_environment.txt" -Append

"`n=== AUTORUN / RUN KEYS ===" | Out-File "$OutputDir\03_autoruns.txt"
$keys = @(
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run",
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run",
    "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run"
)
foreach ($key in $keys) {
    if (Test-Path $key) {
        Get-ItemProperty $key | Select-Object PSPath,* | Format-List
    }
} | Out-File "$OutputDir\03_autoruns.txt" -Append

"`n=== HIGH-PRIVILEGE SERVICES ===" | Out-File "$OutputDir\04_services.txt"
Get-CimInstance Win32_Service |
    Where-Object {
        $_.StartName -match "LocalSystem|LocalService|NetworkService" -and
        $_.State -eq "Running"
    } |
    Select-Object Name,StartName,State,PathName |
    Format-Table -Wrap -AutoSize |
    Out-File "$OutputDir\04_services.txt" -Append

"`n=== CONFIG / SECRET-LIKE FILENAMES ===" | Out-File "$OutputDir\05_file_candidates.txt"
$roots = @("$env:ProgramData", "$env:PUBLIC")
foreach ($root in $roots) {
    if (Test-Path $root) {
        Get-ChildItem $root -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -match '\.(config|ini|conf|xml|json|env)$' -or
                $_.Name -match 'credential|password|secret|token'
            } |
            Select-Object FullName,Length,LastWriteTime |
            Select-Object -First 1000
    }
} | Format-Table -AutoSize | Out-File "$OutputDir\05_file_candidates.txt" -Append

@"
MANUAL REVIEW
=============
[ ] Service account identities
[ ] Service executable paths and permissions
[ ] Autorun entries
[ ] Configuration-file candidates
[ ] Whether candidates contain usable credentials

No password stores, LSASS, SAM, SECURITY, or browser stores are dumped.
"@ | Out-File "$OutputDir\06_manual_review.txt"

Write-Host "[+] Windows credential exposure audit complete: $OutputDir" -ForegroundColor Green