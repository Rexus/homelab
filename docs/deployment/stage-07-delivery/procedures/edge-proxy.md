# Edge proxy path

**Branch from:** [Stage 7, Step 12b](../README.md#step-12-complete-selected-distribution-and-edge-options) for an existing
approved backend, or [Stage 10, Step 4b](../../stage-10-lab-environments/README.md#step-4-select-website-exposure)
when the website needs a new pool.
**Return:** to Stage 7 after private listener/failover acceptance; to Stage 10's
[public HTTPS guide](../../stage-10-lab-environments/step-4b-public-https.md) before website publication.

<a id="figure-edge-pool"></a>

## Expected outcome: edge pool

[![Public Edge Reference Deployment](../../../../architecture/generated/service-access/PublicEdgeReference.svg)](../../../../architecture/generated/service-access/PublicEdgeReference.svg)

**Design view:** One configured listener VIP reaches an approved origin through the HAProxy/Keepalived
pool. The deployment figure below describes the full configured VIP set and
its placement assumptions. [SysML source](../../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml).
In SkyView, open [HomelabAccessProductArchitecture.sysml](../../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml)
and select **Public Edge Reference Deployment**.


<a id="reference-expected-outcome-edge-pool"></a>

```mermaid
%%{init: {"theme":"base","flowchart":{"nodeSpacing":16,"rankSpacing":12,"padding":12,"subGraphTitleMargin":{"top":4,"bottom":18}},"themeVariables":{"lineColor":"#627581","edgeLabelBackground":"#f8fafc","fontFamily":"Arial, sans-serif","fontSize":"14px"},"fontFamily":"Arial, sans-serif"}}%%
flowchart LR
  Clients["Approved clients<br/>External / internal"]
  subgraph T2["Tier 2"]
    direction LR
    subgraph Zone["Edge Network / external_edge"]
      direction LR
      VIP{{"Configured VIP set<br/>Preferred owners / failover"}}
      subgraph Pool["Edge Services"]
        direction TB
        A["lb-1<br/>HAProxy / keepalived"]
        B["lb-2<br/>HAProxy / keepalived"]
        C["lb-3<br/>HAProxy / keepalived"]
        A ~~~ B ~~~ C
      end
      VIP -. Address ownership .-> Pool
    end
  end
  Backends["Approved origins<br/>After listener configuration"]
  Clients -->|Selected published listeners| VIP
  Pool -->|Configured backend TLS| Backends
  classDef default fill:#f8fafc,stroke:#64748b,color:#1f2937
  classDef boundary fill:#eef2f6,stroke:#64748b,color:#1f2937
  classDef edge fill:#fce8ec,stroke:#9b4d67,color:#502638
  classDef actor fill:#edf0f3,stroke:#697682,color:#293642
  classDef replicas fill:#f5f6f7,stroke:#89939e,color:#273340,stroke-dasharray:2 3
  classDef zoneEdge fill:#fff0f3,stroke:#9b4d67,color:#502638
  class A,B,C edge
  class Clients,Backends actor
  class Pool replicas
  classDef traffic fill:#d8cbb9,stroke:#83715a,color:#352a1e
  class VIP traffic
  classDef tier2 fill:#f2f2f2,stroke:#a6a6a6,color:#404040
  class T2 tier2
  classDef network fill:#f4eded,stroke:#9b7378,color:#50383d
  class Zone network
```

**IaC:** *Figure: Three edge VMs manage the selected VIPs. Client and origin traffic becomes available only after
listeners, verified backend TLS and network policy are configured.*
Tier 2 [edge inputs](../../../../tier-2/terraform/deployments/edge/terraform.tfvars.example)
and [edge recipe](../../../../tier-2/ansible/playbooks/deployment/edge-proxy.yml).
The starter creates three VMs and configures the VIP/service machinery, but has no application listeners enabled.
The drawn client/backend traffic exists only after reviewed listener, TLS and firewall configuration.

[![A public edge guest with its Linux services, one network attachment, disk and Proxmox backing](../../../../architecture/generated/service-access/PublicEdgeGuestRealization.svg)](../../../../architecture/generated/service-access/PublicEdgeGuestRealization.svg)

**Design view:** *Figure: HAProxy and Keepalived run inside each example Linux VM. A single VirtIO NIC attaches to `external_edge`. The `scsi0` system disk and fresh vTPM state use the local VM-image datastore. The site still selects the host, backing devices, approved clone source, application listener and origin.*
In SkyView, open [HomelabAccessProductArchitecture.sysml](../../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml)
and select **Public Edge | Load-balancer guest and platform backing**.

The example disk size follows the [Edge capacity binding](../../../engineering/implementation-binding.md#edge-boot-disk).

[![Approved Linux template boot image and virtual hardware defaults linked to the cloned guest](../../../../architecture/generated/service-access/PublicEdgeCloneProvenance.svg)](../../../../architecture/generated/service-access/PublicEdgeCloneProvenance.svg)

**Design view:** *Figure: The guest OS boots from its own `scsi0`, copied from the stopped template's `scsi0`. The template disk holds the approved Enterprise Linux image. The template supplies the first VirtIO NIC and CloudInit device defaults. The guest detail shows where the clone runs and how it attaches to storage and the network.*
In SkyView, open [HomelabAccessProductArchitecture.sysml](../../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml)
and select **Public Edge | Approved template and cloned guest**.

[![Approved Enterprise Linux template disk, OS contents and the QEMU guest-agent package](../../../../architecture/generated/service-access/PublicEdgeTemplateContents.svg)](../../../../architecture/generated/service-access/PublicEdgeTemplateContents.svg)

**Design view:** *Figure: The stopped Proxmox template holds the approved Enterprise Linux image. The QEMU guest-agent package belongs to that selected OS image. The running guest service and its Proxmox channel are shown in the guest detail.*
In SkyView, open [HomelabAccessProductArchitecture.sysml](../../../../architecture/model/application-services/public-edge/HomelabAccessProductArchitecture.sysml)
and select **Public Edge | Approved Linux template contents**.

**Working repository:** `<prefix>-tier-2` (source: `tier-2/`).
Run repository scripts from this root; paths below are repository-relative.
**Prerequisites:** approved RedHat-family guest image, reserved VIPs and reviewed network/host rules.
The `edge_load_balancer` role rejects other distro families.

**Design:** [traffic boundaries](../../../reference/capabilities/10-delivery/README.md).

## Main path

1. [Initialize and configure](#configuration)
2. [Step 2: Deploy](#plan-and-deploy)
3. [Step 3: Verify before publication](#verify-before-publication)

Defaults and VIP behavior below explain the pattern; the starter has no application
frontends/backends enabled. Provisioning the edge set alone does not publish an application.

## Purpose

Use this path from Tier 2 to deploy the public `external_edge` load-balancer layer. This
is the north-south boundary for public application listeners and approved backend
load balancing. Outbound proxy/cache is a separate `cache` deployment.

The reference implementation is `HAProxy` with `keepalived`. The default is a
3-node edge set with multiple VIPs. Each VIP has a different preferred owner,
so healthy traffic is spread while every VIP can still fail over.

## Default deployment

The [edge-pool figure](#figure-edge-pool) shows these selected guests and the conditional traffic paths.


| Component | Terraform default | Inventory entry | Network key | Purpose |
| --- | --- | --- | --- | --- |
| edge load balancers | `lb-1`, `lb-2`, `lb-3` active | present by default | `external_edge` | public ingress and application load balancing |
| extra edge nodes | add matching inventory and IP entries | not present by default | `external_edge` | more capacity, site spread, or policy separation |

The default uses three nodes so one edge host can be updated or changed while
traffic still has two remaining edge hosts. This is not cluster quorum in the
database sense; it is an operational HA pattern for maintenance headroom and
better VIP distribution.

## VIP distribution

Use one keepalived `vrrp_instance` per VIP. Each VIP needs its own
`virtual_router_id`, and all nodes stay in `BACKUP` state so priority decides
ownership after restarts.

The example rotates priority ownership:

| VIP | Preferred owner | First backup | Second backup |
| --- | --- | --- | --- |
| `internal_prod` | `lb-1` | `lb-2` | `lb-3` |
| `internal_services` | `lb-2` | `lb-3` | `lb-1` |
| `dmz_ingress` | `lb-3` | `lb-1` | `lb-2` |

Normal state:

```text
lb-1 owns internal_prod
lb-2 owns internal_services
lb-3 owns dmz_ingress
```

During a failure, the affected VIP moves to its next highest-priority backup.
That gives the edge layer "spread when healthy, consolidate only during
failure" behavior.

HAProxy uses nonlocal bind by default, so every edge node can load the same
frontend configuration even when it does not currently own every VIP.

Use VIP names as policy boundaries, not only as addresses:

| VIP type | Typical traffic | Why it is separate |
| --- | --- | --- |
| `internal_prod` | approved application APIs, ingress and user interfaces | stable application delivery and user/service traffic |
| `internal_services` | separately approved platform application listeners, not privileged control APIs | separate application access policy; the name grants no Tier 0 access |
| `dmz_ingress` | internet-facing or externally reachable services | tighter exposure control and separate firewall/TLS policy |

Additional application VIPs may separate firewall rules, certificates, logging
or maintenance ownership. Proxmox, privileged jump access, secret/PKI administration
and Kubernetes control APIs use protected paths owned by their respective tiers,
not this Tier 2 edge deployment.

## Service shape

| Service | Default role |
| --- | --- |
| `HAProxy` | runs the edge load-balancer configuration |
| `keepalived` | owns edge VIPs and fails them over between edge hosts |
| local HAProxy stats | enabled on `127.0.0.1:8404` for local checks |

<a id="what-you-configure"></a>

<a id="configuration"></a>

## Step 1: Configure inputs

Initialize local inputs from Tier 2 before editing their example-derived live files:

Run from **`<prefix>-tier-2/`**.

```bash
bash scripts/init-local-files.sh --setup edge
```

| Repository | Path inside that repository | Configuration |
| --- | --- | --- |
| Tier 2 | [`terraform/common.tfvars.example`](../../../../tier-2/terraform/common.tfvars.example) | `external_edge` attachment and optional overrides; common storage and local SSH paths follow [platform inputs](../../../reference/platform-inputs.md) |
| Tier 2 | [`terraform/deployments/edge/terraform.tfvars.example`](../../../../tier-2/terraform/deployments/edge/terraform.tfvars.example) | edge VM count, size, storage, and tags |
| Tier 2 | [`ansible/inventory/hosts.yml.example`](../../../../tier-2/ansible/inventory/hosts.yml.example) | `edge_load_balancers` host group |
| Tier 2 | [`ansible/group_vars/all.yml.example`](../../../../tier-2/ansible/group_vars/all.yml.example) | hostname, domain, SSH, and baseline settings |
| Tier 2 | [`ansible/group_vars/edge.yml.example`](../../../../tier-2/ansible/group_vars/edge.yml.example) | edge host IPs, VIPs, keepalived router IDs, rotated priorities, HAProxy stats listener, and frontend/backend entries |

The Tier 2 [deployment recipe](../../../../tier-2/ansible/playbooks/deployment/edge-proxy.yml)
uses its [edge_load_balancer role](../../../../tier-2/ansible/roles/edge_load_balancer).
Shared supplies the [deploy helper](../../../../shared/scripts/deploy.sh) and
[Keepalived primitive](../../../../shared/ansible/roles/shared/tasks/keepalived.yml),
not the edge inventory, Terraform or frontend definitions.

<a id="plan-and-deploy"></a>

## Step 2: Deploy

Review the planned guests and VIP machinery against the [edge-pool figure](#figure-edge-pool).

Configure host IPs, unused VIPs/VRRP IDs and approved application frontends/backends.
For multiple environments, complete [environment isolation](../../../reference/repository-scripts.md#environment-isolation).

Run from **`<prefix>-tier-2/`**.

```bash
bash scripts/deploy.sh edge
```

Review the inline Terraform plan and enter `yes` only for the intended changes.
Add `--plan-only` for a preview without installation; approved unattended jobs use
`--auto-approve`.

<a id="verify-before-publication"></a>

## Step 3: Verify before publication

For **Stage 7 Step 12b**, finish checks 1–2 below and return to the Delivery README.
Keep public DNS/NAT closed; the backend and private TLS must already exist.
For **Stage 10 Step 4b**, the [public HTTPS procedure](../../stage-10-lab-environments/step-4b-public-https.md)
owns public DNS, challenge reachability, certificates and renewal. Follow its order.
Use check 3 below for the final exposure review. The generic edge recipe does not
obtain public certificates.

1. Test the selected VIP/listener from an approved internal client, backend health,
   TLS/service hostname and denied access from an unauthorized subnet.
2. Verify VIP failover on disposable traffic; check remaining capacity and endpoint
   continuity before relying on the HA pattern.
3. Confirm only the selected application DNS/NAT/firewall path is published. Keep administrative
   APIs private, and test the actual WAN/VPN path and IPv6 policy separately.

Never open the whole edge host or backend subnet merely because one app works.
Retain [logging and recovery](../../../operations/README.md) before carrying important traffic.

## How other paths use it

Application paths supply approved backend references to the Tier 2 edge owner.
Only reviewed application listeners are published. Internal Kubernetes API,
Tier 0 administration and foundational signing use independent protected paths.
An optional consumer-facing cryptography API needs the separate
[publication contract](../../../reference/capabilities/08-cryptography/04-usb-hsm.md#authority-and-transport);
it is never Tier 0's internal or recovery route.

Keep this boundary:

- the edge setup owns the edge hosts
- service paths own their backend snippets or routing entries
- edge VIPs are stable addresses other services consume
- raw service protocols should not be exposed directly through the edge layer
- more edge nodes are added by extending `vm_instances`, inventory, and IP map

## Read more

- [Shared services path](../../../reference/implementation-support.md)
- [Network architecture](../../../reference/capabilities/05-networking/README.md)
