# Homelab model in SkyView

Open [System Overall in the local SkyView project](http://127.0.0.1:8081/?project=project-7b62c1b11ada656f&file=models%2Farchitecture%2Flogical%2FHomelabLogicalArchitecture.sysml&view=system-overall).
The project is **Homelab architecture foundation** in **Default workspace**.
The detailed [three-host placement](../../architecture/generated/HomelabThreeHostPlacement.svg)
also has a [local SkyView route](http://127.0.0.1:8081/?project=project-7b62c1b11ada656f&file=models%2Fviews%2FHomelabPlacementViews.sysml&view=three-host-placement).
Read [configuration design](../../architecture/generated/HomelabConfigurationDesign.svg), or open
its [local SkyView route](http://127.0.0.1:8081/?project=project-7b62c1b11ada656f&file=models%2Farchitecture%2Flogical%2Fplatform%2FPlatformConfiguration.sysml&view=configuration-design),
for reusable parameters rather than the selected three-host arrangement.

To find it from the project tree:

1. Expand **models → architecture → logical**.
2. Open **HomelabLogicalArchitecture.sysml**.
3. Expand its **Diagrams** group and choose **Homelab | System overall**. You can also choose
   that saved view from **Diagram view** above the canvas.
4. Use **Fit diagram to window** to see all tiers and the custody boundary.

For three-host placement, expand **models → views**, open **HomelabPlacementViews.sysml**, and
choose **Homelab | Three-host placement** under its **Diagrams** group or **Diagram view** selector.
The route requires the placement model and sidecar to be present in the imported project; the
[publication guide](../engineering/publication.md#use-skyview) records current refresh/parity status.
For configuration design, expand **models → architecture → logical → platform**, open
**PlatformConfiguration.sysml**, and select **Homelab | Reusable configuration design**. The
verified refresh installed all 36 native sources in the existing project and kept its saved layouts.
The [publication record](../engineering/publication.md#use-skyview) and
[readiness review](../engineering/readiness-review.md#current-verification-gates) document
the refresh and the live renderer's differences from the pinned CLI.

`models/views/HomelabViews.sysml` contains the native viewpoint and view declarations. Opening
its automatic **Model diagram** shows those declarations; the saved architecture overview belongs
to the logical model file above. The placement file instead contains typed references bound to
existing occurrences, with its own saved sidecar. They remain part of the same project.

Use the [current SkyView publication workflow](../engineering/publication.md) to prepare the native
project ZIP, import a fresh project into the local workbench, edit saved layout, export proposals,
validate and regenerate the four selected views. Git owns the accepted native model and standard
saved layouts. The project uses SkyView's default colours.

`models/configurations/ThreeHostBaseline.sysml` selects the accepted counts and A/B/C slots.
Generic definitions use count-driven collections and placement predicates; worker and per-host OSD
values remain unknown. Illustrative twenty-host eligibility and two-host rejection are analytical
screens, not deployed configurations or runtime resilience results.

## Whole-system review

Start with System Overall, then follow these owning native files in the same project. Use **Code**
to read the exact contracts and planned assessment criteria; the four curated views select their
own structural questions and do not display every behavior or obligation.

| Review question | Project file under `models/` |
| --- | --- |
| What does the private cloud provide, and whose authority is preserved? | `concept/HomelabConcept.sysml` |
| How does a client reach a named service, sign in and receive an authorized response or refusal? | `specification/HomelabServiceAccess.sysml` |
| What admits a new network connection, and which execution and access boundaries protect a Lab environment? | `architecture/logical/platform/HomelabNetworkPolicy.sysml` and `specification/HomelabLabEnvironmentSpecification.sysml` |
| How do tiers request capacity, publish baselines, maintain nodes and release software? | `specification/HomelabChangeUseCases.sysml` |
| Where are authorization, denial, state custody and recovery handoffs connected? | `architecture/functional/HomelabChangeFunctionalArchitecture.sysml` |
| Who retains approved artifacts, and how does the runtime retrieve the accepted digest? | `architecture/functional/HomelabArtifactSupply.sysml` |
| Which sources can a publisher change, and what confirms the accepted release actually reached its target? | `architecture/functional/HomelabDeliveryIntegration.sysml` |
| What does Services KaaS host, and what remains independent of Control KaaS? | `architecture/logical/HomelabCapabilityArchitecture.sysml` |
| How do public trust objects, evidence and compatible recovery sets cross boundaries? | `architecture/logical/HomelabTrustAndEvidenceContracts.sysml` |
| How are certificate enrollment and access to a scoped secret accepted or refused? | `architecture/functional/HomelabCertificateEnrollment.sysml` and `architecture/functional/HomelabSecretAccess.sysml` |
| Who detects loss of the monitoring service itself? | `architecture/logical/HomelabCapabilityArchitecture.sysml` and `verification/HomelabTrustAndEvidenceVerification.sysml` |
| Which Control writes count as successful and what does a host-loss check observe? | `verification/HomelabControlWriteCoverage.sysml` |
| When may an audit-required Control write report success? | `specification/HomelabRecoveryRequirements.sysml` and `architecture/logical/HomelabTrustAndEvidenceContracts.sysml` |
| What still needs implementation or operational evidence? | `verification/HomelabChangeVerification.sysml` and `verification/HomelabTrustAndEvidenceVerification.sysml` |

The [readiness review](../engineering/readiness-review.md) records closure scope and remaining
adoption gates. A refreshed project is a review snapshot; it does not approve a merge or establish
deployed enforcement, durability or recovery.

Placement host frames annotate the native allocations; they do not compose guests into Proxmox or
replace allocation relationships. Tier bands repeat per host. Ceph remains proposed, selected members
have independent volumes, and PostgreSQL/Vault leaders are not permanently assigned to a host.
The view records intended placement, not a deployed inventory or an executed failover result.

The former pre-foundation integration and its acceptance reports belong to the preserved
working copy. They do not establish parity, round-trip safety or verification of this new baseline.
See the [migration audit](../engineering/legacy-migration.md) and [verification strategy](../engineering/verification.md).
