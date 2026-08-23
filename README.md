# CPENT Automated Penetration Testing & Assessment Toolkit v3.0

An enterprise-grade, multi-stage assessment and automation framework tailored for **CPENT (Certified Penetration Testing Professional)**, **LPT (Master)**, and advanced network penetration testing environments.

---

## 📋 Table of Contents
1. [Overview & Architecture](#overview--architecture)
2. [Prerequisites & Installation](#prerequisites--installation)
3. [Main Orchestrator (`cpent.sh`)](#main-orchestrator-cpentsh)
4. [Assessment Modes](#assessment-modes)
5. [Pivoting & Proxy Support](#pivoting--proxy-support)
6. [Module Catalog](#module-catalog)
7. [Validation & Quality Assurance](#validation--quality-assurance)

---

## 🏗 Overview & Architecture

The toolkit operates as a modular framework:
- **`cpent.sh`**: Central orchestrator coordinating host reconnaissance, dynamic service detection, exploit assistance, background parallel scanning (UDP + TCP), and automated findings generation.
- **`USAGE_MANUAL.md`**: [Full Operational Handbook & Step-by-Step Playbook](USAGE_MANUAL.md) covering all exam ranges, attack killchains, and pivoting strategies.
- **`modules/`**: Over 103 specialized standalone and chained assessment scripts covering Network, Web, Active Directory, Pivoting, Binary Analysis, IoT/Firmware, SCADA, Privilege Escalation, and AI-assisted workflow guidance.
- **`output/`**: Structured per-target directory structure maintaining scan artifacts, raw logs, proof submissions, and evidence archives.

---

## ⚡ Prerequisites & Installation

Run the automated dependency checker to inspect and install all required Kali Linux utilities, Python modules, and pre-compiled binaries:

```bash
# Verify missing tools
./install_deps.sh check

# Install all missing tools and download privesc binaries
./install_deps.sh install

# Download binaries only (LinPEAS, WinPEAS, GodPotato, pspy64, Watson, PwnKit)
./install_deps.sh download
```

---

## 🚀 Main Orchestrator (`cpent.sh`)

### Syntax
```bash
./cpent.sh <TARGET_IP_OR_HOST> [MODE] [OPTIONS]
```

### Options
- `--proxy HOST:PORT`: Automatically routes all TCP scans and probes through a SOCKS5 proxy (e.g. `127.0.0.1:1080`), auto-switching Nmap into `-sT -Pn` connect mode for complete Proxychains compatibility.

---

## 🎯 Assessment Modes

| Mode | Command Example | Description |
|---|---|---|
| **`full`** | `./cpent.sh 10.10.10.10` | Full scan: TCP recon + parallel background UDP + dynamic service enum + vuln audit + summary |
| **`recon`** | `./cpent.sh 10.10.10.10 recon` | Port discovery (TCP + UDP) only without deep service probing |
| **`enum`** | `./cpent.sh 10.10.10.10 enum` | Service enumeration based on existing `02_nmap/open_tcp_ports.txt` |
| **`web`** | `./cpent.sh 10.10.10.10 web` | Targeted web enumeration, technology identification, CMS discovery, and HTTP security audits |
| **`ad`** | `./cpent.sh 10.10.10.10 ad` | Active Directory enumeration: LDAP, Kerberos, SMB, and domain attack helpers |
| **`iot`** | `./cpent.sh 10.10.10.10 iot` | IoT and embedded device scanning: MQTT, UPnP, CoAP, RTSP, and firmware review |
| **`vuln`** | `./cpent.sh 10.10.10.10 vuln` | Vulnerability scanning: Nmap Vuln NSE scripts, Searchsploit correlation, SSL/TLS audit |
| **`osint`** | `./cpent.sh example.com osint` | Passive intelligence gathering: WHOIS, DNS records, crt.sh, theHarvester, Wayback, Google Dorks |
| **`map`** | `./cpent.sh x map` | Parses all scan output files and outputs an ASCII network topology map and host inventory |
| **`exam`** | `./cpent.sh 10.10.10.10 exam 48` | Exam session manager: interactive checklist, countdown timer, auto-backup every 10 min |
| **`spray`** | `./cpent.sh 10.10.10.10 spray ssh` | Password spraying and brute-forcing with built-in lockout protection |
| **`wireless`** | `./cpent.sh wlan0 wireless` | Wireless assessment helper: WPA2 handshake capture, PMKID, WPS Pixie Dust, evil twin |
| **`mitm`** | `./cpent.sh eth0 mitm` | MITM & NTLM capture: Responder, NTLM relay (ntlmrelayx), ARP spoofing, Bettercap |
| **`ipv6`** | `./cpent.sh eth0 ipv6` | IPv6 neighbor discovery, sweep, and attack techniques (often unfiltered) |
| **`docker`** | `./cpent.sh x docker` | Container & Docker escape audit: socket exposure, privileged mounts, cgroup release agent |
| **`hash`** | `./cpent.sh hashes.txt hash` | Auto-detects hash algorithm, extracts NTLM from secretsdump, launches Hashcat/John |
| **`privesc`** | `./cpent.sh x privesc` | Instant Linux and Windows privilege escalation cheatsheet and triage commands |
| **`persist`** | `./cpent.sh x persist` | Linux and Windows persistence reference and interactive Linux backdoor installer |
| **`pivot`** | `./cpent.sh x pivot` | Pivoting reference guide (SSH tunnels, Chisel, Proxychains, Socat, Netsh) |
| **`cheat`** | `./cpent.sh x cheat` | Quick-reference command cheatsheet for all 5 CPENT exam ranges |
| **`cleanup`** | `./cpent.sh x cleanup` | Post-assessment cleanup checklist: removes files, clears history, terminates listeners |

---

## 🔀 Pivoting & Proxy Support

When pivoting through compromised dual-homed hosts into internal subnets:

1. **Establish Chisel / SSH Tunnel**:
   ```bash
   # On Kali (Listener)
   chisel server -p 8000 --reverse

   # On Pivot Host (Client)
   ./chisel client <KALI_IP>:8000 R:socks
   ```

2. **Run Scans through Tunnel**:
   ```bash
   ./cpent.sh 172.16.20.10 full --proxy 127.0.0.1:1080
   ```

---

## 📁 Module Catalog

### 1. Active Directory & Domain Escalation (`modules/ad/`)
- `ad_full_attack.sh`: Automated 8-phase chain (User enum → AS-REP → Kerberoast → BloodHound → DCSync → PtH).
- `ad_attack_helper.sh`: Interactive guide for Kerberoasting, AS-REP roasting, DCSync, and Golden Ticket.
- `adcs_audit.sh`: Active Directory Certificate Services audit & exploitation (Certipy, ESC1-ESC13, PKINIT).
- `ad_shadow_credentials.sh`: Shadow Credentials / `msDS-KeyCredentialLink` injection via PyWhiskey & PKINITtools.
- `bloodhound_helper.sh`: BloodHound and SharpHound ingestion and query generator.
- `adrecon_powerview_helper.sh`: ADRecon full-domain snapshot and PowerView ACL/delegation abuse query reference, plus Kali-only cross-platform equivalents.

### 2. Web Application Security (`modules/web/`)
- `cms_detect.sh`: Multi-CMS fingerprinting (WordPress, Joomla, Drupal, Jenkins, Tomcat).
- `lfi_tester.sh`: 60+ LFI/RFI payloads, PHP filter wrappers, and log poisoning verification.
- `upload_tester.sh`: File upload filter bypass (MIME spoofing, polyglot GIFs, double extensions).
- `jwt_helper.sh`: JWT header/payload decoding, `alg: none` testing, HMAC secret brute-force.
- `xxe_tester.sh`: XML External Entity injection (local file read, SSRF, blind OOB DTD).
- `ssrf_tester.sh`: Server-Side Request Forgery tester (Cloud metadata, localhost services, protocol smuggling).
- `ssti_tester.sh`: Server-Side Template Injection (Jinja2, Twig, Smarty, Freemarker RCE).
- `web_fuzzer.sh`: Smart fuzzing wrapper with auto-wordlist selection.
- `auth_bypass.sh`: SQL injection login bypass and default credentials reference for 25+ services.
- `cmdi_tester.sh`: OS Command Injection tester (direct reflection, blind time delays, filter bypass).
- `deserialization_helper.sh`: Deserialization payload generator (Python pickle, PHP PHPGGC, Java ysoserial, Node.js, .NET).
- `graphql_tester.sh`: GraphQL introspection extractor, batching rate-limit tester, and attack guide.
- `idor_tester.sh`: IDOR / BOLA assessment tester with automated ID fuzzing and method tampering.
- `cache_poison_tester.sh`: Web cache poisoning & deception diagnostic (unkeyed header reflection).
- `prototype_pollution.sh`: Client-side & server-side prototype pollution audit + Node.js RCE gadgets.
- `api_security_audit.sh`: REST, OpenAPI, Swagger & SOAP WSDL API security auditor and doc extractor.
- `nosqli_tester.sh`: NoSQL injection & MongoDB operator fuzzer ($ne, $regex, blind extraction).
- `oauth_tester.sh`: OAuth 2.0 & OpenID Connect auditor (redirect_uri bypass, CSRF state, token leakage).
- `business_logic_tester.sh`: Session cookie flag/entropy audit, API rate-limiting & DoS resilience probe, workflow-step tampering check, and a manual business-logic testing checklist (workflow skipping, race conditions, trust-boundary abuse).

### 3. Exploits & Payloads (`modules/exploits/`)
- `av_evasion.sh`: Encoded executables, AMSI bypass PowerShell templates, PyInstaller droppers.
- `reverse_shell_gen.sh`: Multi-language reverse shell generator with integrated TTY upgrade cheatsheet.
- `password_spray.sh`: Safe password spraying across SSH, SMB, RDP, WinRM, FTP, HTTP.
- `postex_enum.sh`: Instant situational awareness dump after obtaining an interactive shell.
- `msf_helper.sh`: Ranked Metasploit module finder and command builder by service.
- `exploit_suggester.sh`: Linux & Windows kernel exploit correlator.
- `macro_payload.sh`: Office VBA macro and HTA payload generator.
- `file_transfer.sh`: HTTP, SMB, FTP, Certutil, PowerShell file transfer helpers.

### 4. Privilege Escalation & Persistence (`modules/privesc/`)
- `linux_privesc.sh` & `windows_privesc.sh`: Comprehensive OS triage and enumeration.
- `cron_monitor.sh`: Real-time process and cron monitoring with fallback `/proc` diffing.
- `persistence.sh`: Linux crontab/SSH and Windows registry/task/service persistence.
- `docker_escape.sh`: Container escape detection and exploit reference.

### 5. Network, MITM & Pivoting (`modules/network/`)
- `port_forward_auto.sh`: Interactive wizard generating exact SSH, Chisel, Socat, and Netsh commands.
- `ligolo_helper.sh`: Ligolo-ng modern TUN-interface pivoting wizard (raw Nmap / Masscan routing).
- `ipv6_enum.sh`: IPv6 neighbor discovery and router advertisement assessment.
- `mitm_helper.sh`: Responder, NTLM relay, ARP spoofing, and Bettercap setup.
- `wireless_enum.sh`: Wireless network discovery, WPA2 handshake capture, PMKID, and WPS tools.
- `coercion_helper.sh`: Windows authentication coercion engine (PetitPotam, PrinterBug, ShadowCoerce, DFSCoerce).
- `perimeter_evasion.sh`: Firewall rule inference/bypass, IDS/IPS evasion (decoys, timing, idle scan), router security evaluation (SNMP, FHRP/HSRP/VRRP spoofing), and switch security evaluation (VLAN hopping, DTP/STP abuse, CAM overflow).

### 6. IoT, OT & SCADA (`modules/iot/`)
- `iot_enum.sh`: MQTT, UPnP, CoAP, RTSP smart device scanner.
- `firmware_analysis.sh`: Automated Binwalk extraction, password hash search, and private key harvesting.
- `scada_enum.sh`: OT/ICS & SCADA scanner for Modbus (502), Siemens S7 (102), BACnet, EtherNet/IP, DNP3.

### 7. Binary Exploitation (`modules/binary/`)
- `bof_helper.sh`: Fuzzing methodology (Python/boofuzz/SPIKE/AFL++) plus the 5-step buffer overflow workflow and mona.py debugging assistant.
- `shellcode_gen.sh`: Shellcode generation across multiple architectures and formats.
- `rop_builder.sh`: ROP chain builder, ROPgadget parameter parser, and ret2libc pwntools template.

### 8. Reporting & Evidence Collection (`modules/reporting/`)
- `proof_collector.sh`: Automatically locates `proof.txt`/`local.txt`, captures screenshots, and packages a timestamped ZIP.
- `network_map.sh`: Generates an ASCII network topology map and host inventory.
- `hash_crack.sh`: Hash identification and automated Hashcat/John cracking.
- `web_screenshot.sh`: Automated screenshots for all discovered web endpoints.
- `final_report.sh`: Markdown assessment report compiler.
- `roe_template.sh`: Generates a fillable Rules of Engagement draft and a scope-creep escalation checklist (RFP elements, legal/regulatory notes, post-engagement obligations).

### 9. AI-Assisted Testing Workflow (`modules/recon/`)
- `ai_pentest_helper.sh`: Reference guide and copy-paste prompt templates for responsibly using an LLM across recon triage, AD attack-path planning, web/API analysis, binary/fuzzing crash triage, and report drafting — plus a risk/governance checklist for the CPENT v2 blueprint's "Role of AI in Penetration Testing" topics.

---

## 🔍 Validation & Quality Assurance

To verify script integrity, execute the validator:
```bash
./validate_toolkit.sh .
```
Validates bash syntax across all 103 modules and checks orchestrator dispatch mappings.


