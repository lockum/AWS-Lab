# Lab 07: Complete Enterprise AWS Networking Deep-Dive (Multi-VPC, DNS, ALB, TGW & Hybrid VPN)

> **Read First:** **[Project 07 Networking Master Guide](../../docs/projects/07-aws-networking-deep-dive.md)** — plain-English breakdown of CIDR math, Public/Private/Isolated tiers, IGW vs. NAT GW, ALB vs. NLB vs. GWLB, Route 53 Split-Horizon DNS, VPC Peering vs. Transit Gateway, and On-Premises VPN/Direct Connect.

This project brings **every major AWS networking concept together in one reference architecture**, designed specifically for an engineer experienced with **on-premises data centers**:

1. **Enterprise Non-Overlapping IPAM:**
   - `10.30.0.0/16` — **3-Tier Workload Spoke VPC** across 3 AZs:
     - **Public Edge (`10.30.1–3.0/24`)** + **Internet Gateway (`IGW`)** — strictly for Load Balancers.
     - **Private App (`10.30.11–13.0/24`)** — Per-AZ route tables reaching the Shared Hub VPC.
     - **Isolated Data (`10.30.21–23.0/24`)** — Air-gapped from **both** the internet **and** peered VPCs!
   - `10.40.0.0/16` — **Shared Services Hub VPC** (Argo CD, HashiCorp Vault, internal tools).
   - `192.168.0.0/16` — **On-Premises Data Center** CIDR reserved for hybrid BGP IPSec VPN.
2. **Bidirectional Multi-VPC Peering (`pcx-...`):**
   - Demonstrates why AWS routing requires **symmetric forward + return routes** (`App -> Shared` AND `Shared -> Workload`) while keeping the `Isolated Data` route table completely disconnected from the peer!
3. **3-Tier Security Group Chaining (`ALB SG -> App SG -> Data SG`):**
   - Port `8443` accepted by App Tier *only* from the Edge ALB SG; Port `5432` accepted by Data Tier *only* from the App SG.
4. **Route 53 Multi-VPC Split-Horizon Private DNS (`internal.aws-lab.local`):**
   - Single Private Hosted Zone bound to **both VPCs**, resolving `argocd.internal.aws-lab.local` (`10.40.11.10`), `vault.internal.aws-lab.local` (`10.40.12.10`), and `db.internal.aws-lab.local` (`10.30.21.50`) privately while 100% invisible on public DNS.
5. **Real-AWS Enterprise Blueprints (`enterprise_blueprints.tf` — Scanned by Trivy!):**
   - **Layer-7 ALB** (`TLS 1.3`, `drop_invalid_header_fields = true` anti-smuggling, HTTPS `/healthz` checks).
   - **AWS Transit Gateway (`ASN 64512`)** Hub-and-Spoke L3 router with explicit VRF isolation + ECMP.
   - **Hybrid On-Premises BGP Site-to-Site IPSec VPN** (`Customer Gateway ASN 65000` + `VPN Gateway` + dual-tunnel `aws_vpn_connection`).

---

## End-to-End Enterprise Hybrid Network Topology

```mermaid
flowchart TB
  Internet(("Public Internet")) --> IGW["Internet Gateway<br/>(Free)"]

  subgraph WorkloadVPC["Spoke: Workload VPC (10.30.0.0/16 — 3 AZs)"]
    IGW --> Edge["Tier 1: Public Edge Subnets<br/>10.30.1-3.0/24<br/>(ALB TLS 1.3 Only)"]
    Edge -- "TCP 8443<br/>(SG Chained)" --> App["Tier 2: Private App Subnets<br/>10.30.11-13.0/24<br/>(Per-AZ Route Tables)"]
    App -- "TCP 5432<br/>(SG Chained)" --> Data["Tier 3: Isolated Data Subnets<br/>10.30.21-23.0/24<br/>(Air-Gapped: No IGW, No Peering!)"]
  end

  subgraph SharedVPC["Hub: Shared Services VPC (10.40.0.0/16 — 3 AZs)"]
    Platform["Shared Platform Subnets<br/>10.40.11-13.0/24<br/>(Argo CD .11.10 / Vault .12.10)"]
  end

  subgraph DNS["Route 53 Split-Horizon Private DNS"]
    PHZ["internal.aws-lab.local<br/>(Attached to BOTH VPCs)"]
  end

  subgraph Hybrid["On-Premises Data Center (192.168.0.0/16)"]
    CGW["On-Prem Firewall / Router<br/>Customer Gateway (BGP ASN 65000)"]
    VPN["Site-to-Site IPSec VPN<br/>(2 Redundant BGP Tunnels)"]
    TGW["Scale-Up Option:<br/>AWS Transit Gateway (ASN 64512)"]
    CGW <--> VPN
  end

  App <== "VPC Peering (pcx)<br/>Forward + Return Routes" ==> Platform
  PHZ -. "Resolves Internal FQDNs" .-> WorkloadVPC
  PHZ -. "Resolves Internal FQDNs" .-> SharedVPC
  VPN -. "Hybrid Uplink" .-> SharedVPC
  TGW -. "Replaces Peering at 5+ VPCs" .-> SharedVPC
```

---

## How to Run & Inspect Every Routing Layer (100% Free via LocalStack)

```bash
cd labs/07-aws-networking-deep-dive
make init
make validate
make scan      # Verifies Multi-VPC + ALB + Transit Gateway + BGP VPN (0 findings!)
make apply
make verify
```

Look closely at the **Cross-VPC Route Tables** output in `make verify`:
- **`public-edge-rt`**: `10.30.0.0/16` (local) + **`0.0.0.0/0`** (IGW)
- **`private-app-rt-*`**: `10.30.0.0/16` (local) + **`10.40.0.0/16`** (Peering to Shared Hub) — *no internet!*
- **`isolated-data-rt`**: **`10.30.0.0/16` ONLY** — *no internet AND no peering!*
- **`shared-platform-rt`**: `10.40.0.0/16` (local) + **`10.30.0.0/16`** (Return route to Workload VPC)

### Tear Down
```bash
make destroy
```

---

## Interview Talking Points (Principal / Senior Network & Platform Engineer)
- **Why did my VPC Peering connection come up `active`, yet packets still time out?** The #1 real-world AWS networking mistake: creating the route in VPC A's route table (`10.40.0.0/16 -> pcx`) while forgetting the **return route** in VPC B's route table (`10.30.0.0/16 -> pcx`), OR forgetting that Security Group chaining (`sg-xxx`) only works across peered VPCs inside the **same region**.
- **When do you switch from VPC Peering to AWS Transit Gateway?** VPC Peering is **non-transitive** and free per-hour, making it ideal for 2–4 VPCs. Beyond ~5 VPCs (or when sharing an On-Premises Direct Connect / IPSec VPN across many accounts), full-mesh peering requires $N(N-1)/2$ links — **Transit Gateway** turns that into $N$ spoke attachments with VRF-like route table segmentation.
- **Why disable `default_route_table_association` on Transit Gateway?** By default, TGW puts every attached VPC into one flat route table (letting Dev talk to Prod!). Disabling default association/propagation lets you build isolated TGW route tables (just like **VRFs** on Cisco/Juniper routers on-prem).
