# Cloud Network Security Labs

[![CI](https://github.com/EricZaw/cloud-network-security-labs/actions/workflows/ci.yml/badge.svg)](https://github.com/EricZaw/cloud-network-security-labs/actions/workflows/ci.yml)

Hands-on Terraform labs that build, step by step, towards a **bank-grade cloud network with disaster recovery**: secure by default, resilient across availability zones and regions, and mapped to Singapore's MAS Technology Risk Management and Business Continuity Management requirements.

Each lab is small, scanned by policy-as-code in CI, and documented with what was built, why, and what went wrong along the way.

## Labs

| # | Lab | What it shows | Status |
|---|---|---|---|
| 1 | [Security baseline: scan and fix](labs/01-security-baseline/) | Find and fix cloud misconfigurations with Checkov: **30 findings → 0** | ✅ Done |
| 2 | Primary site: zone-redundant secure hub-spoke (Singapore) | Firewall, segmentation, private DNS, logging, spread across availability zones | Next |
| 3 | DR design: architecture, dependency map, MAS/BCM mapping | The design and evidence a bank needs before building DR | Planned |
| 4 | DR build: second region, failover, immutable backup, DR drill | A measured failover with a dated test report | Planned |
| 5 | Palo Alto VM-Series in place of Azure Firewall | Enterprise NGFW in the cloud, deployed with Terraform | Optional |

## Where the labs are heading: DR target architecture

```mermaid
flowchart TB
    users((Customers and staff))
    onprem["Bank data centre<br/>(on-premises)"]

    subgraph GLOBAL["Global layer"]
        FD["Global load balancer<br/>(health-probe failover)"]
        DNS["Private DNS zones<br/>(linked to both hubs)"]
    end

    subgraph PRI["Primary region: Singapore (3 availability zones)"]
        PHUB["Hub VNet<br/>Firewall (zone-redundant)<br/>VPN/ExpressRoute gateway"]
        PAPP["App spoke<br/>(instances in zones 1-3)"]
        PDB[("Database<br/>zone-redundant HA")]
        PLOG["Logs and monitoring"]
        PHUB --- PAPP --- PDB
    end

    subgraph SEC["Secondary region (warm standby)"]
        SHUB["Hub VNet<br/>Firewall<br/>VPN/ExpressRoute gateway"]
        SAPP["App spoke<br/>(scaled down until failover)"]
        SDB[("Database replica")]
        SHUB --- SAPP --- SDB
    end

    VAULT[("Immutable backup vault")]
    DRILL["DR drill pipeline<br/>failover → measure RTO → evidence report"]

    users --> FD
    FD -->|active| PAPP
    FD -.->|on failover| SAPP
    onprem ==>|circuit A| PHUB
    onprem ==>|circuit B, different carrier| SHUB
    PHUB <-->|hub-to-hub link| SHUB
    PDB -.->|async replication| SDB
    PDB --> VAULT
    DRILL -.-> FD
    DNS --- PHUB
    DNS --- SHUB
```

| Requirement (summary) | Source | How the design meets it |
|---|---|---|
| Recovery time objective of **not more than 4 hours** for each critical system, validated by recovery testing at least once every 12 months | MAS Notice on TRM | Scripted DR drill measures actual failover time and produces a dated evidence report |
| Unscheduled downtime of a critical system **not more than 4 hours in total within any 12 months** | MAS Notice on TRM | Zone redundancy prevents most outages; regional failover keeps recovery short |
| **Service** recovery time objective (SRTO) for each critical business service | MAS BCM Guidelines | Failover covers the whole service path (DNS, firewall, app, data), not only servers |
| End-to-end **dependency mapping** | MAS BCM Guidelines | Dependency map of DNS, identity, firewall, carriers and cloud region (Lab 3) |
| **Concentration risk** and third parties (including telcos) | MAS BCM Guidelines | Separate zones and regions; two circuits on different carriers |
| Immutable or offline backup of crucial data | Proposed amendment to the TRM Notices (consultation, 2026), **not yet in force** | Immutable backup vault, labelled as ahead of the rule |

**Decision point, not an assumption:** using a region outside Singapore for DR requires the institution's own data residency and outsourcing assessment. Lab 3 records this as a decision for the bank, with the alternatives.

## Tooling

- **Terraform** with the AzureRM 4.x provider
- **Checkov** (security policy-as-code) and **TFLint** with the Azure ruleset, on every push
- **GitHub Actions** for CI; Dependabot for updates

## Disclaimer

Learning labs and reference designs only. They are not legal or regulatory advice; each financial institution's own policies and interpretation of MAS requirements apply. Deploy only into a sandbox subscription and destroy resources after testing.

## Licence

MIT for original code. Third-party material is credited in each lab with its own licence.
