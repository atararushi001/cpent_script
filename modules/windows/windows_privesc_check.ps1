# CPENT Toolkit - Windows Privilege Escalation Triage
# Authorized Windows lab/assessment hosts only.
# Detection/triage only; does not exploit findings.
param([string]$OutputDir = ".\windows_privesc")
$ErrorActionPreference = "SilentlyContinue"
New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

whoami /all | Out-File "$OutputDir\01_identity.txt"
whoami /priv | Out-File "$OutputDir\02_privileges.txt"
Get-LocalGroupMember Administrators | Format-List | Out-File "$OutputDir\03_local_admins.txt"

Get-CimInstance Win32_Service |
  Select Name,StartName,State,StartMode,PathName |
  Format-Table -Wrap -AutoSize |
  Out-File "$OutputDir\04_services.txt"

Get-ScheduledTask |
  Where-Object {$_.State -ne "Disabled"} |
  Select TaskName,TaskPath,State |
  Format-Table -AutoSize |
  Out-File "$OutputDir\05_tasks.txt"

Get-LocalUser |
  Select Name,Enabled,PasswordRequired,LastLogon |
  Format-Table -AutoSize |
  Out-File "$OutputDir\06_users.txt"

Get-NetTCPConnection -State Listen |
  Sort LocalPort |
  Select LocalAddress,LocalPort,OwningProcess |
  Format-Table -AutoSize |
  Out-File "$OutputDir\07_listening.txt"

Get-HotFix |
  Sort InstalledOn -Descending |
  Select HotFixID,InstalledOn,Description |
  Format-Table -AutoSize |
  Out-File "$OutputDir\08_hotfixes.txt"

Get-ChildItem Env: |
  Sort Name |
  Format-Table -AutoSize |
  Out-File "$OutputDir\09_environment.txt"

@"
WINDOWS PRIVESC TRIAGE
======================
Review:
01_identity.txt
02_privileges.txt
03_local_admins.txt
04_services.txt
05_tasks.txt
06_users.txt
07_listening.txt
08_hotfixes.txt
09_environment.txt

Validate service paths, permissions, scheduled-task configuration,
token privileges, patch state and application context manually.
No exploitation is performed by this script.
"@ | Out-File "$OutputDir\WINDOWS_PRIVESC_SUMMARY.txt"

Write-Host "[+] Windows privilege-escalation triage complete: $OutputDir" -ForegroundColor Green
