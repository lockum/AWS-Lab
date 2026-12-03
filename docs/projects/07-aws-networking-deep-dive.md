# Project 07 Notebook: Complete AWS Networking Deep-Dive (End-to-End Guide)

> **Lab Code:** [`labs/07-aws-networking-deep-dive`](../../labs/07-aws-networking-deep-dive/)

Since you work **on-premises** today (VLANs, BGP, routers, hardware load balancers, CoreDNS/Bind, IPSec VPNs), AWS networking becomes 10x easier once you see how every AWS service maps to physical networking gear. This guide covers **every core AWS networking building block**.

---

## 1. Inside a Single VPC: CIDR, Subnets & Gateways

| AWS Component | What It Actually Is (Plain English) | On-Prem Equivalent | Cost & Gotchas |
|---|---|---|---|
| **VPC CIDR (`10.x.0.0/16`)** | Your private RFC1918 IP block (65,536 IPs). AWS reserves **5 IPs per subnet** (`.0` network, `.1` VPC router, `.2` AWS DNS, `.3` future, `.255` broadcast). | Data Center Supernet / VRF | Free. Never overlap CIDRs across VPCs or your on-prem network! |
| **Public Subnet** | Subnet whose Route Table has `0.0.0.0/0 -> igw-...` (Internet Gateway). Used **only** for public Load Balancers, Bastions, or NAT Gateways. | DMZ VLAN | Free. Never put app servers or DBs here. |
| **Private App Subnet** | No direct inbound internet. Reaches internet (if needed) via NAT Gateway or reaches AWS APIs via VPC Endpoints. | Internal App VLAN | Free. |
| **Isolated Data Subnet** | `0.0.0.0/0` does **not** exist at all — strictly local VPC + Gateway Endpoints. | Air-gapped DB VLAN | Free. |
| **Internet Gateway (IGW)** | Horizontally scaled edge router doing 1:1 NAT between a public subnet resource's Private IP and Elastic/Public IP. | Edge ISP Router | **Free** (you only pay for outbound data transfer GBs). |
| **NAT Gateway** | Managed SNAT appliance placed in a **Public Subnet** so **Private Subnets** can download packages outbound without being reachable inbound. | Outbound Corporate SNAT / Proxy | **~$32/mo per AZ** + $0.045/GB! Always deploy 1 per AZ in real HA prod; skip in free labs. |
| **Egress-Only IGW** | Same as NAT Gateway, **but for IPv6** (since IPv6 addresses are globally unique, it blocks inbound while allowing outbound without NAT). | Stateful IPv6 Egress Firewall | **100% Free!** |

---

## 2. Load Balancing: ALB vs. NLB vs. GWLB

| Load Balancer | OSI Layer | When to Use It | On-Prem / K8s Equivalent |
|---|---|---|---|
| **ALB (Application Load Balancer)** | **Layer 7** (HTTP/HTTPS/gRPC) | Host/path routing (`/api` -> Target Group A), TLS termination, WAF attachment, OIDC login. | NGINX / HAProxy L7 / K8s `Ingress` (`aws-load-balancer-controller`) |
| **NLB (Network Load Balancer)** | **Layer 4** (TCP/UDP/TLS) | Ultra-low latency, millions of req/s, **static Elastic IPs** per AZ, or exposing PrivateLink services. | MetalLB / F5 L4 VIP / K8s `Service type=LoadBalancer` |
| **GWLB (Gateway Load Balancer)** | **Layer 3** (GENEVE encapsulation) | Transparent inline packet inspection through virtual firewalls (Palo Alto, Fortinet, Suricata). | Inline IPS / Tap Aggregator |

---

## 3. DNS: Amazon Route 53 & Route 53 Resolver

- **Public Hosted Zone:** Authoritative public DNS on the internet (`example.com`).
- **Private Hosted Zone (Split-Horizon DNS):** Internal DNS visible **only** inside attached VPCs (`db.internal.aws-lab.local -> 10.20.21.15`). Outside the VPC, the domain doesn't exist!
- **Route 53 Resolver (Inbound & Outbound Endpoints):** Bridges DNS between **your On-Premises Bind/Active Directory DNS** and **AWS Private Hosted Zones** over VPN / Direct Connect!

---

## 4. Multi-VPC Connectivity: VPC Peering vs. AWS Transit Gateway (TGW)

```mermaid
flowchart LR
  subgraph Peering["VPC Peering (1-to-1, Non-Transitive — Good for 2-3 VPCs)"]
    P1["VPC A"] <--> P2["VPC B"]
    P2 <--> P3["VPC C<br/>(Cannot reach A!)"]
  end

  subgraph TGW["AWS Transit Gateway (Hub-and-Spoke Router — Enterprise Standard for 5-500 VPCs)"]
    Hub(("Transit Gateway<br/>Central L3 Hub"))
    V1["Prod VPC"] <--> Hub
    V2["Shared Services VPC"] <--> Hub
    V3["Dev VPC"] <--> Hub
    OnPrem["On-Prem Data Center<br/>(VPN / Direct Connect)"] <--> Hub
  end
```

- **VPC Peering:** Direct 1-to-1 link between two VPCs. **Non-transitive** (if A peers with B, and B peers with C, A *cannot* talk to C unless you also peer A↔C -> $N(N-1)/2$ full-mesh nightmare at scale!). No hourly fee.
- **AWS Transit Gateway (TGW):** Central cloud L3 router (Hub-and-Spoke). Attach 100s of VPCs + your On-Prem VPN/Direct Connect once, with separate **TGW Route Tables** (VRFs!) to isolate Dev from Prod while letting both reach Shared Services!

---

## 5. Hybrid Cloud: Connecting Your On-Premises Network to AWS

- **AWS Site-to-Site VPN:** Encrypted IPSec tunnels over the public internet between your on-prem router (**Customer Gateway / CGW**, e.g., FortiGate/Cisco/strongSwan) and AWS (**Virtual Private Gateway / VGW** or **Transit Gateway**). Supports **BGP dynamic routing** and gives you 2 redundant tunnels per connection for HA. Fast to set up (minutes).
- **AWS Direct Connect (DX):** Dedicated physical fiber cross-connect (1 Gbps / 10 Gbps / 100 Gbps) at a colocation facility (Equinix/Interxion) straight into the AWS backbone — predictable latency, no public internet jitter, lower egress GB fees. Production enterprises run **Direct Connect (primary) + Site-to-Site IPSec VPN (encrypted backup)**!

---

## 6. What Lab 07 (`labs/07-aws-networking-deep-dive`) Will Build Next
1. **Full 3-Tier Enterprise VPC** (`Public Edge`, `Private App`, `Isolated Data`) + IGW + Elastic IPs + Route Tables.
2. **Multi-VPC Hub / Peering Topology** (`App VPC` <-> `Shared Services VPC` with non-overlapping CIDRs and cross-VPC routing).
3. **Route 53 Split-Horizon Private Hosted Zone** (`internal.aws-lab.local` resolving privately across both VPCs!).
4. **Application Load Balancer (ALB) + Target Groups + Health Checks** routing into private subnets.
5. **Hybrid On-Premises Customer Gateway (`aws_customer_gateway`) + Site-to-Site VPN Blueprint** (translating your on-prem BGP/IPSec router config directly into Terraform!).
