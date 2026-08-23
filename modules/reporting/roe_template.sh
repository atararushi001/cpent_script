#!/usr/bin/env bash

# ============================================================
# CPENT Toolkit - Rules of Engagement & Scope-Creep Template
#
# Usage:
#   ./roe_template.sh <TARGET_DIRECTORY> [ENGAGEMENT_NAME]
#
# Generates a fillable Rules of Engagement draft and a
# scope-creep escalation checklist. Covers CPENT v2 blueprint
# Domain 1 topics:
#   - Key Elements Required to Respond to Penetration Testing RFPs
#   - Drafting Effective Rules of Engagement (ROE)
#   - Legal and Regulatory Considerations Critical to Pen Testing
#   - Strategies to Effectively Manage Scope Creep
#
# Produces a document, does not perform any assessment activity.
# ============================================================

set -u
set -o pipefail

TARGET_DIR="${1:-}"
ENGAGEMENT_NAME="${2:-CPENT Engagement}"

if [[ -z "$TARGET_DIR" ]]; then
    echo "Usage: $0 <TARGET_DIRECTORY> [ENGAGEMENT_NAME]"
    exit 1
fi

OUT="$TARGET_DIR/reports/roe"
mkdir -p "$OUT"

BLUE='\033[0;34m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; NC='\033[0m'
log(){ echo -e "${BLUE}[*]${NC} $1"; }
ok(){ echo -e "${GREEN}[+]${NC} $1"; }

ROE="$OUT/ROE_DRAFT.md"
SCOPE_CREEP="$OUT/SCOPE_CREEP_CHECKLIST.md"

log "Generating Rules of Engagement draft..."

cat > "$ROE" <<EOF
# Rules of Engagement (ROE) - $ENGAGEMENT_NAME

**Generated:** $(date)
**Status:** DRAFT - requires client and provider sign-off before testing begins.

> This is a working template. Every bracketed field must be filled
> in and reviewed by both the assessment provider and the client
> authorizing signatory before any testing activity starts.

---

## 1. Engagement Overview
- **Client / Organization:** [NAME]
- **Assessment Provider:** [NAME]
- **Engagement Type:** [Black-box / Grey-box / White-box]
- **Engagement Name:** $ENGAGEMENT_NAME
- **Authorized Start Date/Time:** [DATE/TIME + TIMEZONE]
- **Authorized End Date/Time:** [DATE/TIME + TIMEZONE]
- **Primary Client Contact:** [NAME, ROLE, PHONE, EMAIL]
- **Emergency/Escalation Contact (24/7):** [NAME, PHONE]
- **Assessment Team Lead:** [NAME, PHONE, EMAIL]

## 2. Objectives
- [ ] Identify exploitable vulnerabilities across in-scope assets
- [ ] Demonstrate real-world business impact via controlled exploitation
- [ ] Evaluate detection/response capability of the client's SOC (if in scope)
- [ ] Produce a report meeting [compliance framework, e.g. PCI-DSS/SOC2/ISO27001]
- [ ] Other: [SPECIFY]

## 3. Scope - In-Scope Assets
| Asset / IP Range / Domain | Type | Notes |
|---|---|---|
| [10.10.10.0/24]           | Network | [DMZ segment] |
| [example.com, *.example.com] | Web/DNS | [Production - read caution below] |
| [AD domain: corp.local]   | Active Directory | [DC IP: x.x.x.x] |

## 4. Explicitly Out-of-Scope
- [ ] Third-party hosted infrastructure not owned by client (unless
      written authorization from the third party is attached)
- [ ] Production payment processing systems (unless explicitly named above)
- [ ] Physical/social engineering (unless a separate section 8 below is completed)
- [ ] Denial-of-Service / resource-exhaustion testing (unless explicitly authorized)
- [ ] [OTHER EXCLUSIONS]

## 5. Permitted Techniques
- [ ] Network scanning & enumeration
- [ ] Vulnerability exploitation (confirm: automatic exploit tools allowed? Y/N)
- [ ] Password attacks - specify: [online spraying / offline cracking / both]
      and lockout threshold to respect: [N attempts / M minutes]
- [ ] Active Directory attacks (Kerberoasting, DCSync, Golden/Silver Ticket)
- [ ] Client-side/social engineering: [phishing / pretexting / physical - Y/N each]
- [ ] Wireless attacks: [Y/N, SSIDs in scope: ______]
- [ ] Persistence mechanisms: [must be removed post-engagement - see section 9]

## 6. Testing Windows & Notifications
- **Testing Hours:** [24/7 or business-hours-only window]
- **Blackout Windows:** [e.g. no testing during month-end batch processing]
- **Notification requirement before high-risk actions:** [Y/N - e.g. before
  running any exploit expected to cause service disruption]

## 7. Rules for High-Impact Actions
- **Before exploiting a suspected production-impacting vulnerability:**
  pause and notify [CONTACT] before proceeding.
- **Before performing any action with a known DoS risk:** requires
  separate written sign-off, referenced here: [ATTACHMENT/REF].
- **Data handling:** [May extracted data be exfiltrated to the tester's
  system, or must proof be limited to file listings/screenshots only?]
- **AI tooling:** [May hosted/public LLMs be used for analysis? If yes,
  confirm no in-scope hostnames/credentials/PII may be pasted into them -
  see ./modules/recon/ai_pentest_helper.sh ethics]

## 8. Social Engineering (if applicable)
- **Pretexts approved:** [LIST]
- **Employee groups explicitly excluded:** [e.g. Legal, HR leadership]
- **Physical premises in scope:** [ADDRESSES]
- **De-confliction contact for on-site activity:** [NAME, PHONE]

## 9. Post-Engagement Obligations
- [ ] Remove all uploaded tools, shells, and persistence mechanisms
- [ ] Restore/rotate any credentials created or discovered during testing
- [ ] Securely destroy or return extracted data per [DATA RETENTION POLICY]
- [ ] Deliver report within [N] business days of testing conclusion
- [ ] Schedule remediation debrief / retest window: [DATE]

## 10. Legal & Authorization
- **Signed Statement of Work / Contract Reference:** [REF #]
- **Client Authorizing Signatory:** [NAME, TITLE] — Signature: __________ Date: ______
- **Provider Authorizing Signatory:** [NAME, TITLE] — Signature: __________ Date: ______
- **Liability & Indemnification Reference:** [CONTRACT SECTION #]
- **Applicable Law / Regulatory Notes:** [e.g. GDPR data-residency, HIPAA
  if healthcare data may be encountered, local computer-misuse statutes]

---
*Generated by CPENT Toolkit - fill every bracketed field before use.*
EOF

log "Generating scope-creep management checklist..."

cat > "$SCOPE_CREEP" <<'EOF'
# Scope-Creep Management Checklist

Use this DURING the engagement whenever you discover something that
looks in-scope-adjacent but was not explicitly authorized in the ROE.

## Immediate Triage (before touching the asset)
- [ ] Is this asset/IP/domain listed in the ROE's in-scope table? If
      unsure, treat as OUT OF SCOPE until confirmed.
- [ ] Did you reach it via a pivot FROM an in-scope host? Pivoting
      access alone does not authorize testing the new host - check
      the ROE's language on "reachable but unlisted" assets.
- [ ] Does it belong to a third party (cloud provider shared tenancy,
      CDN, SaaS vendor)? Third-party assets require separate written
      authorization even if technically reachable.

## Escalation Steps
1. STOP active testing against the ambiguous asset.
2. Document what was found and how it was reached (screenshot +
   timestamp + method) without further interaction.
3. Notify the engagement's Emergency/Escalation Contact per ROE §1.
4. Wait for explicit written expansion of scope before proceeding -
   verbal approval alone is not sufficient for liability purposes.
5. If approval is granted, record the expansion (date, who approved,
   exact asset added) as an addendum to the ROE document.
6. If approval is denied or unreachable within a reasonable time,
   note the finding as "identified but not tested - out of scope"
   in the final report and move on.

## Common Scope-Creep Triggers to Watch For
- [ ] A pivot lands you on a second NIC / VPN into an unlisted subnet
- [ ] A discovered API key or credential grants access to a SaaS
      platform not named in the ROE
- [ ] A phishing pretext response comes from a personal (non-corporate)
      email/device
- [ ] A vulnerability is shared infrastructure (e.g. a shared load
      balancer) that also serves out-of-scope tenants
- [ ] Client asks mid-engagement to "just quickly check" something
      not in the signed scope - always get it in writing first, even
      informally via email, before proceeding

## Time-Boxing Note (exam relevance)
On a timed assessment/exam, scope-creep chasing an interesting but
unauthorized lead also wastes clock time. Log it, flag it in the
report, and return to authorized objectives.
EOF

ok "ROE draft created."
ok "Markdown: $ROE"
ok "Scope-creep checklist: $SCOPE_CREEP"
