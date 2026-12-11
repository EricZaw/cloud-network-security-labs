# Lab 1: Security baseline (scan and fix)

**Result: 30 security findings → 0.** An intentionally insecure Azure network-and-data setup was scanned with [Checkov](https://www.checkov.io/), then rebuilt so every finding is fixed, the way it would have to be before a bank's change advisory board approves it.

| | Checks passed | Checks failed |
|---|---|---|
| [`before/`](before/) (original) | 35 | **30** |
| [`after/`](after/) (hardened) | 108 | **0** |

Full scanner output: [`results/checkov-before.txt`](results/checkov-before.txt) and [`results/checkov-after.txt`](results/checkov-after.txt). CI repeats both scans on every push.

> ⚠️ **Scan only.** `before/` is deliberately insecure: never deploy it. `after/` is written for a sandbox subscription; it uses private endpoints and Entra ID-only storage access, so a real deployment needs to run from inside the network.

## What was wrong, and how it was fixed

### Network perimeter
| Finding (Checkov ID) | Risk | Fix in `after/` |
|---|---|---|
| SSH open to the internet (CKV_AZURE_10) | Brute-force and exploit attempts on every VM | SSH/RDP allowed **only from the Bastion/admin subnet**; explicit deny-all at the end of every NSG |
| RDP open to the internet (CKV_AZURE_9) | Same; RDP is a common ransomware entry point | Same as above |
| Subnet with no NSG (CKV2_AZURE_31) | No traffic control inside the VNet | Every subnet has its own NSG (workload, private endpoints, App Gateway) |
| Flow logs disabled, 10-day retention (CKV_AZURE_12) | No evidence to investigate an incident | **VNet flow logs on**, 90-day retention, Traffic Analytics in Log Analytics |
| (not flagged, but a bank control) | Subnets get implicit internet egress | `default_outbound_access_enabled = false` on private subnets |

### Web front door
| Finding | Risk | Fix |
|---|---|---|
| No Web Application Firewall (CKV_AZURE_120) | SQL injection, XSS and other web attacks reach the app | **WAF_v2** with OWASP 3.2 managed rules in **Prevention** mode |
| HTTP listener (CKV_AZURE_217) | Credentials and data in clear text | HTTPS listener only, certificate from Key Vault (auto-renewing) |
| No TLS policy (CKV_AZURE_218) | Old TLS versions and weak ciphers allowed | Predefined policy `AppGwSslPolicy20220101S` (TLS 1.2+), HTTPS to the backend too |

### Keys and secrets
| Finding | Risk | Fix |
|---|---|---|
| Key Vault reachable from the internet (CKV_AZURE_189, CKV_AZURE_109, CKV2_AZURE_32) | Keys exposed to the internet | Public access off, firewall default **Deny**, private endpoint |
| No purge protection / not recoverable (CKV_AZURE_110, CKV_AZURE_42) | A mistake or attacker can permanently destroy keys, and with them the encrypted data | Purge protection on, 90-day soft delete |
| Software key, no expiry (CKV_AZURE_112, CKV_AZURE_40) | Keys never rotated | **HSM-backed** RSA 3072 key with expiry and **automatic rotation** |
| Secret with no type or expiry (CKV_AZURE_114, CKV_AZURE_41) | Stale secrets live forever | Content type and expiry set |
| (design) | One identity with broad rights | Least privilege: separate identities for storage, disks and App Gateway, each with only the permissions it uses |

### Data at rest
| Finding | Risk | Fix |
|---|---|---|
| Storage account open to public access (CKV_AZURE_59, CKV_AZURE_190, CKV2_AZURE_47) | Data leak through public blobs | Public network access off, no anonymous blobs, private endpoint (CKV2_AZURE_33) |
| Old TLS allowed (CKV_AZURE_44) | Downgrade attacks | Minimum TLS 1.2, HTTPS only |
| Shared-key access (CKV2_AZURE_40) | A leaked key gives full access, no identity trail | Shared keys disabled: Entra ID only |
| Microsoft-managed keys (CKV2_AZURE_1) | Bank does not control the encryption key | **Customer-managed key** from Key Vault, plus infrastructure (double) encryption |
| No soft delete (CKV2_AZURE_38) | Deleted data cannot be recovered | Blob versioning, 30-day soft delete for blobs and containers |
| No SAS expiry (CKV2_AZURE_41) | Long-lived shared links | SAS expiration policy (1 day) |
| Queue logging incomplete (CKV_AZURE_33) | No audit trail of reads and deletes | Read, write and delete logging, 90 days |
| Trusted Microsoft services blocked (CKV_AZURE_36) | Logging and backup services cannot reach storage | Trusted Azure services allowed through the firewall |
| Unencrypted, publicly reachable disk (CKV_AZURE_2, CKV_AZURE_93, CKV_AZURE_251) | Disk export or snapshot leaks data | Disk encryption set with the customer-managed key; public network access off, `DenyAll` export policy |

## How this maps to a bank's controls

| Control area | MAS reference (summary, not legal text) | Where it shows up here |
|---|---|---|
| Network perimeter defence | Notice on Cyber Hygiene: restrict unauthorised network traffic | NSGs, deny-all, no admin ports from the internet, WAF |
| Secure administrative access | Notice on Cyber Hygiene: secure every administrative account | Admin access only via the Bastion subnet; Entra ID instead of shared keys |
| Cryptography and key management | MAS TRM Guidelines | HSM keys, rotation, purge protection, customer-managed keys |
| Logging and monitoring | MAS TRM Guidelines | Flow logs, Key Vault audit logs, WAF logs, 90-day retention |
| Data recovery | MAS TRM Guidelines and BCM Guidelines | Soft delete, versioning, zone- and geo-redundant storage (GZRS) |

This is a learning lab, not legal advice. Each institution's own policies and interpretation apply.

## Run it yourself

```bash
pip install checkov
checkov -d labs/01-security-baseline/before --framework terraform --compact   # 30 failures
checkov -d labs/01-security-baseline/after  --framework terraform --compact   # 0 failures
```

## Credits

`before/` is taken unchanged from [TerraGoat](https://github.com/bridgecrewio/terragoat) (Azure folder, commit `729f8da`) by Bridgecrew, licensed under Apache 2.0 ([`before/LICENSE-terragoat`](before/LICENSE-terragoat)). Only the network, storage, Key Vault and Application Gateway files are included. `after/` is new code written for this lab.
