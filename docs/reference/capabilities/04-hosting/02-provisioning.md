# Infrastructure control

Tier 0 owns the hardware-facing control plane. Workload owners describe what
they need; Tier 0 controls how infrastructure operations are authorized and run.
This applies across all tiers, not only to the machines hosting Tier 0 itself.


<a id="reference-infrastructure-control"></a>

```mermaid
sequenceDiagram
  actor Operator as Authorized operator
  participant Execute as Protected execution host
  participant State as Owning tier inputs / state
  participant Platform as Proxmox / guests
  Operator->>Execute: Select accepted code and deployment scope
  Execute->>State: Read definitions and existing resource bindings
  Execute->>Platform: Inspect resources and prepare plan
  Execute-->>Operator: Proposed changes
  Operator->>Execute: Accept reviewed scope
  Execute->>Platform: Apply scoped infrastructure changes
  Execute->>State: Record resulting resource bindings
  Execute->>Platform: Configure guests with selected Ansible recipe
  Execute-->>Operator: Results and verification evidence
```

*Figure: Current operator execution uses protected credentials with the owning tier's inputs and
state. Infrastructure creation and guest configuration are separate parts of the same workflow.*

The execution host may be an independent workstation, a bootstrap VM or a protected
runner. Its credentials determine infrastructure authority; the selected repository
determines which resources and state it operates on. The
[deployment helper](../../../../shared/scripts/deploy.sh) implements this operator path.
Delegating requests to a controller is a further capability, described below.

## Table of contents

- [Ownership](#ownership)
- [Execution contexts](#execution-contexts)
- [Delegated provisioning](#delegated-provisioning)
- [Request boundary](#request-boundary)
- [Guest provisioning and acceptance](#guest-provisioning-and-acceptance)
  - [Guest provisioning examples](#guest-provisioning-examples)
- [Independent operation](#independent-operation)
- [Implementation boundary](#implementation-boundary)
  - [Trusted CI option](#trusted-ci-option)

## Ownership

[Tier ownership](../02-organization/01-tier-ownership.md#repository-role) defines the repository split.
Tier 0 controls hardware, networks, templates, credentials, and privileged
execution. Other tiers retain their workload definitions and state roots.

A workload VM does not become Tier 0 just because it runs on a hypervisor.
Conversely, a provisioning controller remains Tier 0 even when every VM it
manages belongs to Tier 2. Guest network attachments consume approved networks;
they do not grant permission to administer the underlying fabric.

Keep the existing tier-local definitions, inventory, and separate state roots.
Workload ownership does not imply access to infrastructure credentials or raw
state. Under delegated execution, Tier 0 must protect the state backend and
serialize writes for each existing root; never create a second state owner.

<a id="bootstrap-before-workloads"></a>

<a id="bootstrap-execution"></a>

## Execution contexts

Protected workstations and protected runner VMs are Tier 0 execution contexts.
Both use the owning tier's definitions and state. Template publication remains
possible without hosted CI or the guests built from those templates. The initial
bootstrap is an independently recoverable execution host, not a permanent hosted CI dependency.

A runner belongs in the management network with separately controlled credentials
and accepted code. In the independently authorized request pattern, Tier 1 source
control coordinates requests while Tier 0 authorizes changes separately. The
[trusted-CI option](#trusted-ci-option) instead accepts its GitLab control plane
as Tier 0 trusted authority. Protecting a Tier 1 branch alone does not protect
Tier 0 from compromise of that service. [Deployment](../../../deployment/README.md)
defines the bootstrap and runner handover sequence.

<a id="infrastructure-changes"></a>

## Delegated provisioning

[![Lab and Services request VM lifecycle changes through Tier 0 Infrastructure Control](../../../../architecture/generated/platform/DelegatedProvisioning.svg)](../../../../architecture/generated/platform/DelegatedProvisioning.svg)

**Authority view.** Lab and Services choose their capacity within delegated policy and maintain
their own clusters. Infrastructure Control protects VM creation, sizing and retirement and publishes
the mandatory template baseline. The [native change model](../../../../architecture/model/cloud-service-management/change-management/HomelabChangeFunctionalArchitecture.sysml)
owns admission, apply and refusal. The sequence below shows those branches and the scoped response.
In SkyView, open [PlatformLogicalArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformLogicalArchitecture.sysml)
and select **Shared Platform | Delegated VM lifecycle authority**.

The target capability is **Tier 1 and Tier 2 self-service through Tier 0-owned automation**.
Tier 0 operators enable and configure the provisioning service in their own
GitOps definitions. Tier 2 users may then request approved VM creation and
updates without administering the infrastructure or changing the controller.


<a id="reference-delegated-provisioning"></a>

```mermaid
sequenceDiagram
  actor Request as Tier 2 requester
  participant Policy as Tier 0 request policy
  participant Execute as Protected executor
  participant Platform as Infrastructure APIs
  Request->>Policy: Bounded create or update request
  Policy->>Policy: Authorize caller and validate requested scope
  alt Rejected or incomplete request
    Policy-->>Request: Refuse the operation
  else Accepted operation
    Policy->>Execute: Accepted bounded operation
    Execute->>Execute: Select scoped credentials and tier-owned state
    Execute->>Platform: Authorized resource changes
    Platform-->>Execute: Operation result
    Execute-->>Request: Result within the granted scope
  end
  Note over Policy,Platform: Proposed delegation service<br/>Project integration, not a supplied controller
```

*Figure: Proposed delegation admits bounded requests before protected execution can reach infrastructure
APIs. The requester receives project-scoped status, never execution credentials or raw state.*

Arrows show the request contract, not a dependency on Tier 2 for control-plane
operation. The [protected writer](../../../engineering/delegated-capacity.md) handles
bounded Terraform requests for the Tier 2 cache and Tier 1 publication worker. The site
provides authenticated ingress, independent policy decisions and isolated execution.
Generation alone does not enable a request service.

## Request boundary

Tier 0 defines the permitted request fields and operations. The controller contract is:

| Function | Required guarantee |
| --- | --- |
| Admission | Authenticated requester with verified project/resource ownership |
| Policy | Approved size, quota, image revision, storage and network |
| Planning | Accepted request revision and plan produced with Tier 0-reviewed code |
| Execution | Scoped credentials, state locking and sanitized result |

The creating tier owns its VM definitions and desired capacity. It chooses and changes
CPU, memory, storage capacity and VM/node counts within the delegated profiles, quotas
and accepted topology/availability constraints. Tier 0 enforces those limits and protects
reserved platform capacity; its operators do not choose each consuming VM's size.
Routine in-policy creation and resizing may execute automatically without a separate
Tier 0 sizing approval. Destructive operations, infrastructure administration outside
the delegated scope, and out-of-policy changes require a separate approval or rejection. A request is
data, not permission to run arbitrary Terraform, providers, provisioners,
Ansible tasks, shell commands, or cluster manifests with Tier 0 credentials.
Do not execute untrusted repository hooks or workload-controlled CI definitions.

| Requested change | Required boundary |
| --- | --- |
| Create or resize a workload VM | approved image/size, project quota, and assigned network/storage |
| Update a guest OS or application | workload-scoped configuration/credentials and maintenance policy |
| Rebuild or replace a VM | explicit lifecycle action, data protection, and rollback/recovery plan |
| Publish a new base template | separate Tier 0 image lifecycle, never a workload user's publish right |
| Alter hosts, networks, policy, or controller permissions | Tier 0 administration, not workload self-service |

A new template version does not update running VMs. Guest patching, rebuilding,
and infrastructure changes remain distinct operations with recorded outcomes.
Return project-scoped status, not infrastructure tokens, raw plans, or state.

## Guest provisioning and acceptance

The [platform obligations](README.md#design-constraints) lead to two decisions for each
new template guest. May Tier 0 create it? Can the owning tier start configuring it?

[![Guest creation or refusal and the decision to release the guest or reconcile its state](../../../../architecture/generated/platform/PlatformGuestProvisioning.svg)](../../../../architecture/generated/platform/PlatformGuestProvisioning.svg)

**Intended behavior.** Tier 0 checks that the authorized change covers this guest,
uses the approved image and a full clone, and meets the profile and resource constraints.
A refusal leaves the infrastructure unchanged. After creation, Tier 0 inspects the result.
Read the three bands from top to bottom. Dashed lines show dependencies. The action
`TemplateGuestProvisioning` defines execution order and alternative paths.
In SkyView, open [PlatformFunctionalArchitecture.sysml](../../../../architecture/model/cloud-infrastructure/shared-platform/PlatformFunctionalArchitecture.sysml)
and select **Shared Platform | Guest provisioning and acceptance**.

The provider reports placement and disk backing. Inside the guest, check the devices and
network interface that the operating system sees. Both reports must be current, refer to
the same approved change and guest, and agree on identity, disks, attachment and protected
profile. A match releases only that guest for configuration. On missing or conflicting
evidence, preserve the original state bindings and partial result. Reconcile them and
repeat the checks before retrying. A failed check gives no authority to replace or delete the VM.

In the current [operator workflow](../../../development/code-layout.md#linux-provisioning-path),
a checkpoint after applying a saved Terraform plan lets configuration resume. That
checkpoint preserves progress. For cache and intake, the deployment helper requires
[provider and guest evidence](../../../engineering/guest-handoff.md) before Ansible can
configure the selected inventory. The other roots need independent qualification.

### Guest provisioning examples

[![The Tier 2 cache pair and Tier 1 publication worker use the same platform behavior for each guest](../../../../architecture/generated/platform/PlatformGuestExamples.svg)](../../../../architecture/generated/platform/PlatformGuestExamples.svg)

**One decision per VM.** The same platform behavior applies to `cache-1`, `cache-2` and
`intake-1`. Each has its own identity, disks, network attachment and acceptance result.
Only the two cache guests belong to the protected group.
In SkyView, open [SoftwareIntakeProductArchitecture.sysml](../../../../architecture/model/platform-services/software-supply/software-intake/SoftwareIntakeProductArchitecture.sysml)
and select **Shared Platform | Guest provisioning examples**.

- **Tier 2 cache.** If the observations for `cache-2` identify `cache-1`, withhold
  configuration of `cache-2`. Even after both guests pass, Tier 0 still checks
  [host separation](../../../deployment/stage-01-software-intake/README.md#cache-host-separation)
  for the pair. The owner checks that clients can use the shared virtual IP.
- **Tier 1 publication.** The [single worker](../../../deployment/stage-02-trust/step-15b-verified-intake.md#figure-2-intake-worker-and-disks)
  has its own data disk. Accepting its attachment still leaves the owner to check the
  `/srv/intake` mount and [verify the first publication](../../../deployment/stage-02-trust/step-15b-verified-intake.md#7-run-and-inspect-the-first-intake).

## Independent operation

Tier 0 must start, operate, update, and recover without Tier 2 services.
Requests are optional inputs, not runtime or bootstrap dependencies.

- Keep controller definitions, policy, credentials, approved code, and recovery material under Tier 0 control.
- Retain accepted intent and resource records independently of the request source.
- An unavailable request source pauses new requests; it does not stop Tier 0 or delete workloads.
- Missing request files are not deletion approval; require an explicit authorized lifecycle operation.
- Keep local administrative execution available when the controller or hosted tooling is unavailable.

Normal request delivery can use a higher-tier service, but Tier 0 recovery and
existing-resource control must not require that service. Do not let its users
edit the privileged controller, acceptance policy, or shared execution revision.

## Implementation boundary

### Trusted CI option

The selected [development-platform variant](../10-delivery/03-development-platform.md#privileged-ci)
permits direct IaC from a dedicated GitLab project. GitLab and administrators able
to alter its hosting are Tier 0 trusted principals in that option.
It does not provide the independent authorization guarantee described above.
Ordinary lab users still require the bounded request interface; trusted CI is
not permission to execute their code with infrastructure credentials.

The kit provides Tier 0 template publication, control-cluster bootstrap,
operator-run Terraform and Ansible workflows and the bounded capacity writer.
Keep the operator workflows outside the self-service interface. Host and network
administration still includes manual work.
The `clusters/tierN/` GitOps manifests are adoption starters; tier-owned Ansible
installers separately configure the supported cluster platform and services.
No provisioning controller is enabled by generation.

Keep the existing roots, inputs and state during a documentation or generator refresh.
Before enabling a controller, bind the [request schema](../../../engineering/delegated-capacity.md#bind-the-operation)
to the authorized ingress and prove exclusive access to the original state. Test loss of
the controller, tenant isolation and rejection of arbitrary code before admitting requests. See [Tier 0 bootstrap](../../../deployment/README.md).
