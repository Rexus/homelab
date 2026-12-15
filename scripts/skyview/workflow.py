"""Validate the native project, publish real SkyView SVGs, and prepare a reviewable ZIP."""

import argparse
import hashlib
from io import BytesIO
import json
import os
import stat
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
from check_configurations import assess_selected

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
MODELS = ROOT / "architecture/models"
RENDER_SOURCE = MODELS / "HomelabLogicalArchitecture.sysml"
PLACEMENT_SOURCE = MODELS / "views/HomelabPlacementViews.sysml"
CONFIGURATION_SOURCE = MODELS / "platform/PlatformConfiguration.sysml"
OUTPUT = ROOT / "architecture/generated"
WORK = ROOT / ".tmp/skyview"
CONFIG = HERE / "Homelab.views.json"
PLACEMENT_CONFIG = HERE / "HomelabPlacement.views.json"
CONFIGURATION_CONFIG = HERE / "HomelabConfiguration.views.json"
INTAKE_SOURCE = MODELS / "software-intake/solution/SoftwareIntakeProductArchitecture.sysml"
INTAKE_CONFIG = HERE / "SoftwareIntakeProxyPair.views.json"
LOCK = HERE / "toolchain.lock.json"
PROVENANCE = ROOT / "third-party/sysmod/source.json"
REVIEW_READER_FILES = (
    "docs/engineering/connected-architecture.md",
    "docs/08-reference/diagrams/legacy-model/SoftwareIntakeLogicalDesign.svg",
    "docs/08-reference/diagrams/legacy-model/SoftwareIntakeSolutionDesign.svg",
)
NAMES = {"system-context": "HomelabSystemContext.svg", "system-overall": "HomelabSystemOverall.svg",
         "private-cloud-boundary": "HomelabPrivateCloudBoundary.svg",
         "intake-commissioning": "deployment/SoftwareIntakeCommissioning.svg",
         "infrastructure-issuer-obligations": "trust/HomelabIssuerObligations.svg",
         "proxmox-dual-network-underlay": "platform/ProxmoxSwitchedHostNetworking.svg",
         "proxmox-direct-ceph-fabric": "platform/ProxmoxDirectCephFabric.svg",
         "vault-persistence-and-placement": "control-services/VaultPersistenceAndPlacement.svg",
         "vault-audit-delivery-and-acceptance": "control-services/VaultAuditDeliveryAndAcceptance.svg",
         "public-edge-guest-realization": "service-access/PublicEdgeGuestRealization.svg",
         "identity-guest-realization": "control-services/IdentityGuestRealization.svg",
         "protected-logging-receiver": "trust-and-evidence/ProtectedLoggingReceiverRealization.svg",
         "protected-logging-routing": "trust-and-evidence/ProtectedLoggingRoutingChoices.svg",
         "protected-checkpoint-recovery": "trust-and-evidence/ProtectedLoggingCheckpointRecovery.svg",
         "public-edge-clone-provenance": "service-access/PublicEdgeCloneProvenance.svg",
         "public-edge-template-contents": "service-access/PublicEdgeTemplateContents.svg",
         "boot-integrity-key-protection": "trust/HomelabBootIntegrityAndKeyProtection.svg",
         "secret-access-and-recovery-context": "trust/ScopedSecretAccessAndRecovery.svg",
         "three-host-placement": "HomelabThreeHostPlacement.svg",
         "infrastructure-issuer-realization": "trust/HomelabIssuerProductArchitecture.svg",
         "infrastructure-issuer-routine-public-objects": "trust/InfrastructureIssuerRoutinePublicObjects.svg",
         "original-infrastructure-issuer-recovery": "trust/OriginalIssuerRecovery.svg",
         "infrastructure-trust-chain": "trust/HomelabInfrastructureTrustChain.svg",
         "software-intake-obligations": "software-intake/SoftwareIntakeObligations.svg",
         "cache-guest-realization": "software-intake/solution/SoftwareIntakeCacheGuestRealization.svg",
         "platform-reference-attachments": "platform/PlatformReferenceNetworkAttachments.svg",
         "platform-reference-network-plan": "platform/PlatformReferenceNetworkPlan.svg",
         "configuration-design": "HomelabConfigurationDesign.svg",
         "deployment-reference-order": "deployment/HomelabDeploymentOrder.svg",
         "foundation-bootstrap-reference": "deployment/HomelabFoundationReference.svg",
         "controlled-proxy-pair": "software-intake/solution/SoftwareIntakeControlledProxyPair.svg",
         "software-intake-logical": "software-intake/SoftwareIntakeLogicalView.svg",
         "hsm-client-path": "trust/HomelabHsmAccess.svg",
         "usb-hsm-internals": "trust/HomelabUsbHsm.svg",
         "offline-ca-ceremony": "trust/HomelabOfflineCertificateAuthority.svg",
         "resource-access-boundaries": "service-access/ResourceAccessBoundaries.svg",
         "delivery-cross-tier-authority": "software-delivery/CrossTierDeliveryAuthority.svg",
         "control-acknowledged-state-backing": "resilience/HomelabControlStateBacking.svg",
         "directory-initial-placement": "resilience/DirectoryInitialPlacement.svg",
         "directory-post-fence-placement": "resilience/DirectoryPostFencePlacement.svg",
         "platform-availability-mechanisms": "resilience/PlatformAvailabilityMechanisms.svg",
         "availability-planned-live-migration": "resilience/PlatformPlannedLiveMigration.svg",
         "availability-fenced-vm-restart": "resilience/PlatformFencedVmRestart.svg",
         "availability-running-member-failover": "resilience/PlatformRunningMemberFailover.svg",
         "observability-pipeline-placement": "trust-and-evidence/ObservabilityPipelinePlacement.svg",
         "observability-workload-placement": "trust-and-evidence/ObservabilityWorkloadPlacement.svg",
         "cluster-ha-maintenance-acceptance": "resilience/ClusterHaMaintenanceAcceptance.svg",
         "software-intake-use-case-coverage": "software-intake/SoftwareIntakeUseCaseCoverage.svg",
         "runtime-service-trust": "service-access/HomelabRuntimeTrust.svg",
         "shared-platform-providers": "platform/SharedPlatformProviders.svg",
         "delegated-provisioning": "platform/DelegatedProvisioning.svg",
         "control-write-coverage": "resilience/HomelabControlWriteCoverage.svg",
         "protected-evidence-receipt": "trust-and-evidence/HomelabProtectedEvidenceReceipt.svg",
         "logging-and-telemetry": "trust-and-evidence/HomelabLoggingAndTelemetry.svg",
         "verified-software-publication": "software-intake/solution/VerifiedSoftwarePublication.svg",
         "verified-publication-guest-realization": "software-intake/solution/VerifiedPublicationGuestRealization.svg",
         "approved-artifact-delivery": "software-delivery/ApprovedArtifactDelivery.svg",
         "registry-publication-retrieval": "software-delivery/ArtifactRegistryAuthority.svg",
         "identity-reference-deployment": "control-services/IdentityReferenceDeployment.svg",
         "private-kubernetes-api-endpoint": "platform/HomelabPrivateApiEndpoint.svg",
         "private-api-gateway-backing": "platform/PrivateApiGatewayBacking.svg",
         "published-service-reference": "service-access/PublicEdgeReference.svg",
         "lab-application-access": "service-access/PrivateLabApplication.svg",
         "public-certificate-distribution": "service-access/PublicCertificateDistribution.svg",
         "delivery-flux-authority": "software-delivery/TierOneDeliveryAuthority.svg",
         "delivery-promotion-boundary": "software-delivery/TierOnePromotionBoundary.svg",
         "delivery-gitlab-runtime": "software-delivery/GitLabReferencePlacement.svg",
         "delivery-ci-execution": "software-delivery/BuildExecutionBoundaries.svg",
         "delivery-kubernetes-job-image-start": "software-delivery/KubernetesJobImageStart.svg",
         "ceph-osd-physical-backing": "platform/CephOsdPhysicalBacking.svg",
         "guest-attachment-variants": "platform/ProxmoxGuestAttachmentVariants.svg",
         "protected-infrastructure-runner": "software-delivery/ProtectedInfrastructureRunner.svg",
         "delivery-spinnaker-recovery": "software-delivery/SpinnakerRuntimeAndRecovery.svg",
         "delivery-harbor-runtime": "software-delivery/HarborRegistryReference.svg",
         "delivery-boot-image-publication": "software-delivery/BootImagePublication.svg",
         "observability-signal-paths": "trust-and-evidence/ObservabilitySignalPaths.svg",
         "observability-reader-paths": "trust-and-evidence/ObservabilityReaderPaths.svg",
         "log-and-trace-queries": "trust-and-evidence/ObservabilityLogAndTraceQueries.svg",
         "observability-workload-export": "trust-and-evidence/ObservabilityWorkloadExport.svg",
         "foundation-network-commissioning-path": "platform/FoundationNetworkCommissioning.svg",
         "foundation-network-commissioning-order": "platform/FoundationNetworkCommissioningOrder.svg",
         "vmid-full-clone-cutover": "change-management/VmidFullCloneCutover.svg",
         "gitlab-standalone-vm": "software-delivery/GitLabStandaloneVm.svg",
         "observability-deployment-profiles": "trust-and-evidence/ObservabilityDeploymentProfiles.svg",
         "independent-health-runtime": "trust-and-evidence/IndependentHealthRuntime.svg",
         "dedicated-observability-vms": "trust-and-evidence/ObservabilityDedicatedVms.svg",
         "independent-monitoring-placement": "trust-and-evidence/IndependentMonitoringPlacement.svg",
         "orca-original-state-custody": "trust/OrcaOriginalStateCustody.svg",
         "ceremony-environment-reference": "trust/CeremonyEnvironmentReference.svg",
         "dedicated-observability-delivery": "trust-and-evidence/ObservabilityDedicatedDelivery.svg",
         "protected-logging-reference-path": "trust-and-evidence/ProtectedLoggingReferencePath.svg",
         "authorized-recovery-path": "resilience/AuthorizedRecoveryPath.svg",
         "complete-host-loss-recovery": "resilience/PlatformCompleteHostLossRecovery.svg",
         "gitlab-data-filesystem-backup": "software-delivery/GitLabDataFilesystemBackup.svg",
         "keycloak-files-backup": "control-services/KeycloakFilesBackup.svg",
         "offsite-recovery-path": "resilience/OffsiteRecoveryPath.svg",
         "keycloak-files-recovery": "control-services/KeycloakFilesRecovery.svg",
         "netbox-paired-recovery": "control-services/NetBoxPairedRecovery.svg",
         "control-basic-platform": "platform/ControlBasicPlatform.svg",
         "control-talos-vm-realization": "platform/ControlKaasTalosVmRealization.svg",
         "control-application-reference": "control-services/ControlApplicationReference.svg",
         "tier-repository-ownership": "change-management/HomelabTierOwnership.svg",
         "foundation-bootstrap-guest-realization": "deployment/HomelabBootstrapExecutionRealization.svg",
         "general-podman-runner-vm": "software-delivery/GeneralPodmanRunnerVm.svg",
         "logging-certificate-enrollment": "trust/LoggingCertificateEnrollment.svg",
         "delivery-argocd-scoped-application": "software-delivery/ArgoCdApplicationRealization.svg",
         "tier-guest-provisioning-inputs": "deployment/TierGuestProvisioningInputs.svg",
         "lab-runtime-profiles": "lab-environments/LabRuntimeProfiles.svg",
         "protected-log-producer-scope": "trust-and-evidence/ProtectedLogProducerScope.svg",
         "protected-control-node-collection": "trust-and-evidence/ProtectedControlNodeCollection.svg",
         "network-hsm-issuer-alternative": "trust/NetworkHsmIssuerRealization.svg",
         "cnpg-claim-storage-and-backing": "control-services/ControlDatabaseClaimStorage.svg",
         "cnpg-claim-collection-review": "control-services/ControlDatabaseInstancesAndClaims.svg",
         "services-promotion-network-dependencies": "software-delivery/kubernetes/ServicesPromotionNetworkDependencies.svg",
         "services-promotion-workload-ownership": "software-delivery/kubernetes/ServicesPromotionWorkloadOwnership.svg",
         "control-netbox-network-dependencies": "control-services/kubernetes/ControlNetBoxNetworkDependencies.svg",
         "control-netbox-cache-workload": "control-services/kubernetes/ControlNetBoxCacheWorkload.svg",
         "vault-dedicated-vm-runtime": "control-services/VaultDedicatedVm.svg",
         "vault-transit-unseal-alternative": "control-services/VaultTransitUnsealRealization.svg",
         "windows-identity-compatibility-options": "control-services/WindowsIdentityCompatibilityReference.svg",
         "published-tls-qualification": "service-access/PublishedTlsQualification.svg",
         "protected-logging-job-health": "trust-and-evidence/ProtectedLoggingJobHealth.svg",
         "observability-kubernetes-diagnostic-export": "trust-and-evidence/KubernetesDiagnosticRealization.svg",
         "vmid-allocation-convention": "change-management/HomelabVmidAllocationReference.svg",
         "software-issuer-key-custody": "trust/SoftwareIssuerKeyRealization.svg",
         "observability-dedicated-vm-initial-placement": "trust-and-evidence/ObservabilityInitialPlacementReference.svg",
         "platform-recovery-cutover": "resilience/PlatformRecoveryCutover.svg",
         "proxmox-host-management-ssh": "platform/ProxmoxHostManagementReference.svg",
         "linux-guest-deployment-state": "deployment/LinuxGuestDeploymentState.svg",
         "local-usb-issuer": "trust/LocalUsbIssuerRealization.svg",
         "independent-openbao-signing": "trust/OpenBaoSigningReference.svg",
         "usb-provider-members-and-recovery": "trust/HomelabHsmRecovery.svg",
         "availability-post-rejoin-placement": "resilience/PlatformPostRejoinPlacement.svg",
         "observability-approved-side-paths": "trust-and-evidence/ObservabilityApprovedSidePaths.svg"}
VIEW_INPUTS = {"system-context": (RENDER_SOURCE, CONFIG), "system-overall": (RENDER_SOURCE, CONFIG),
               "private-cloud-boundary": (RENDER_SOURCE, CONFIG),
               "intake-commissioning": (MODELS / "deployment/HomelabDeploymentLifecycle.sysml",
                                         HERE / "HomelabDeploymentLifecycle.views.json"),
               "infrastructure-issuer-obligations": (MODELS / "HomelabLogicalArchitecture.sysml",
                   HERE / "Homelab.views.json"),
               "proxmox-dual-network-underlay": (MODELS / "platform/networking/ProxmoxHostNetworkRealization.sysml",
                   HERE / "ProxmoxHostNetworkRealization.views.json"),
               "proxmox-direct-ceph-fabric": (MODELS / "platform/networking/ProxmoxHostNetworkRealization.sysml",
                   HERE / "ProxmoxHostNetworkRealization.views.json"),
               "vault-persistence-and-placement": (MODELS / "control-services/ControlServicesProductArchitecture.sysml",
                   HERE / "ControlServicesProductArchitecture.views.json"),
               "vault-audit-delivery-and-acceptance": (MODELS / "control-services/ControlServicesProductArchitecture.sysml",
                   HERE / "ControlServicesProductArchitecture.views.json"),
               "public-edge-guest-realization": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "identity-guest-realization": (MODELS / "HomelabLogicalArchitecture.sysml",
                   HERE / "Homelab.views.json"),
               "protected-logging-receiver": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-logging-routing": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-checkpoint-recovery": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "public-edge-template-contents": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "public-edge-clone-provenance": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "boot-integrity-key-protection": (RENDER_SOURCE, CONFIG),
               "secret-access-and-recovery-context": (MODELS / "trust/HomelabSecretAccess.sysml",
                   HERE / "HomelabSecretAccess.views.json"),
               "three-host-placement": (PLACEMENT_SOURCE, PLACEMENT_CONFIG),
               "infrastructure-issuer-realization": (MODELS / "trust/HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "infrastructure-issuer-routine-public-objects": (MODELS / "trust/HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "original-infrastructure-issuer-recovery": (MODELS / "trust/HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "infrastructure-trust-chain": (MODELS / "trust/HomelabInfrastructureTrustChain.sysml", HERE / "HomelabInfrastructureTrustChain.views.json"),
               "software-intake-obligations": (MODELS / "software-intake/SoftwareIntakeRequirements.sysml", HERE / "SoftwareIntakeRequirements.views.json"),
               "cache-guest-realization": (MODELS / "software-intake/solution/SoftwareIntakeProductArchitecture.sysml", HERE / "SoftwareIntakeProxyPair.views.json"),
               "platform-reference-attachments": (MODELS / "platform/networking/PlatformNetworkArchitecture.sysml", HERE / "PlatformNetworkArchitecture.views.json"),
               "platform-reference-network-plan": (MODELS / "platform/networking/PlatformNetworkArchitecture.sysml", HERE / "PlatformNetworkArchitecture.views.json"),
               "configuration-design": (CONFIGURATION_SOURCE, CONFIGURATION_CONFIG),
               "deployment-reference-order": (MODELS / "deployment/HomelabDeploymentLifecycle.sysml",
                                              HERE / "HomelabDeploymentLifecycle.views.json"),
               "foundation-bootstrap-reference": (MODELS / "deployment/HomelabFoundationReference.sysml",
                                                HERE / "HomelabFoundationReference.views.json"),
               "controlled-proxy-pair": (INTAKE_SOURCE, INTAKE_CONFIG),
               "software-intake-logical": (RENDER_SOURCE, CONFIG),
               "hsm-client-path": (MODELS / "trust/HomelabHsmAccess.sysml", HERE / "HomelabHsmAccess.views.json"),
               "usb-hsm-internals": (MODELS / "trust/HomelabUsbHsm.sysml", HERE / "HomelabUsbHsm.views.json"),
               "offline-ca-ceremony": (MODELS / "trust/HomelabOfflineCertificateAuthority.sysml",
                                       HERE / "HomelabOfflineCertificateAuthority.views.json"),
               "resource-access-boundaries": (MODELS / "service-access/HomelabServiceAccess.sysml",
                                              HERE / "HomelabServiceAccess.views.json"),
               "delivery-cross-tier-authority": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml", HERE / "DeliveryReferenceConfigurations.views.json"),
               "control-acknowledged-state-backing": (MODELS / "resilience/HomelabControlWriteCoverage.sysml", HERE / "HomelabControlWriteCoverage.views.json"),
               "directory-initial-placement": (MODELS / "resilience/ProxmoxHaBehavior.sysml", HERE / "ProxmoxHaBehavior.views.json"),
               "directory-post-fence-placement": (MODELS / "resilience/ProxmoxHaBehavior.sysml", HERE / "ProxmoxHaBehavior.views.json"),
               "platform-availability-mechanisms": (MODELS / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "availability-planned-live-migration": (MODELS / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "availability-fenced-vm-restart": (MODELS / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "availability-running-member-failover": (MODELS / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "observability-pipeline-placement": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml", HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-workload-placement": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml", HERE / "ObservabilityProductArchitecture.views.json"),
               "cluster-ha-maintenance-acceptance": (MODELS / "resilience/ProxmoxHaBehavior.sysml", HERE / "ProxmoxHaBehavior.views.json"),
               "software-intake-use-case-coverage": (MODELS / "software-intake/SoftwareIntakeUseCases.sysml", HERE / "SoftwareIntakeUseCases.views.json"),
               "runtime-service-trust": (MODELS / "service-access/HomelabRuntimeTrust.sysml",
                                         HERE / "HomelabRuntimeTrust.views.json"),
               "shared-platform-providers": (MODELS / "platform/PlatformLogicalArchitecture.sysml",
                                              HERE / "PlatformProviderViews.views.json"),
               "delegated-provisioning": (MODELS / "platform/PlatformLogicalArchitecture.sysml",
                                           HERE / "PlatformProviderViews.views.json"),
               "control-write-coverage": (MODELS / "resilience/HomelabControlWriteCoverage.sysml",
                                           HERE / "HomelabControlWriteCoverage.views.json"),
               "protected-evidence-receipt": (MODELS / "trust-and-evidence/HomelabTrustAndEvidenceContracts.sysml",
                                               HERE / "HomelabProtectedEvidenceReceipt.views.json"),
               "logging-and-telemetry": (MODELS / "HomelabCapabilityArchitecture.sysml",
                                          HERE / "HomelabLoggingAndTelemetry.views.json"),
               "verified-publication-guest-realization": (MODELS / "software-intake/solution/SoftwareIntakeProductArchitecture.sysml",
                   HERE / "SoftwareIntakeProxyPair.views.json"),
               "verified-software-publication": (MODELS / "software-intake/solution/SoftwareIntakeProductArchitecture.sysml",
                                                  HERE / "SoftwareIntakeProxyPair.views.json"),
               "approved-artifact-delivery": (MODELS / "software-delivery/HomelabArtifactSupply.sysml",
                                               HERE / "ApprovedArtifactDelivery.views.json"),
               "registry-publication-retrieval": (MODELS / "software-delivery/HomelabArtifactSupply.sysml",
                   HERE / "ApprovedArtifactDelivery.views.json"),
               "identity-reference-deployment": (MODELS / "control-services/IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "private-kubernetes-api-endpoint": (MODELS / "platform/HomelabPrivateApiEndpoint.sysml",
                   HERE / "HomelabPrivateApiEndpoint.views.json"),
               "private-api-gateway-backing": (MODELS / "platform/HomelabPrivateApiEndpoint.sysml",
                   HERE / "HomelabPrivateApiEndpoint.views.json"),
               "published-service-reference": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "lab-application-access": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "public-certificate-distribution": (MODELS / "service-access/HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "delivery-flux-authority": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-promotion-boundary": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-gitlab-runtime": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "guest-attachment-variants": (MODELS / "platform/PlatformProductArchitecture.sysml",
                   HERE / "CephBacking.views.json"),
               "ceph-osd-physical-backing": (MODELS / "platform/PlatformProductArchitecture.sysml",
                   HERE / "CephBacking.views.json"),
               "protected-infrastructure-runner": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-ci-execution": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-kubernetes-job-image-start": (MODELS / "software-delivery/HomelabDeliveryReferenceBehavior.sysml",
                   HERE / "HomelabDeliveryReferenceBehavior.views.json"),
               "delivery-spinnaker-recovery": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-harbor-runtime": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-boot-image-publication": (MODELS / "software-delivery/HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "observability-signal-paths": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-reader-paths": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "log-and-trace-queries": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-workload-export": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "dedicated-observability-vms": (MODELS / "trust-and-evidence/ObservabilityVmRealization.sysml",
                   HERE / "ObservabilityVmRealization.views.json"),
               "independent-monitoring-placement": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "orca-original-state-custody": (MODELS / "trust/HomelabOfflineCertificateAuthority.sysml",
                   HERE / "HomelabOfflineCertificateAuthority.views.json"),
               "ceremony-environment-reference": (MODELS / "trust/ceremony/CeremonyEnvironmentReference.sysml",
                   HERE / "CeremonyEnvironmentReference.views.json"),
               "dedicated-observability-delivery": (MODELS / "trust-and-evidence/ObservabilityVmRealization.sysml",
                   HERE / "ObservabilityVmRealization.views.json"),
               "foundation-network-commissioning-path": (MODELS / "platform/networking/FoundationNetworkCommissioning.sysml",
                   HERE / "FoundationNetworkCommissioning.views.json"),
               "foundation-network-commissioning-order": (MODELS / "platform/networking/FoundationNetworkCommissioning.sysml",
                   HERE / "FoundationNetworkCommissioning.views.json"),
               "vmid-full-clone-cutover": (MODELS / "change-management/HomelabVmidCutoverReference.sysml",
                   HERE / "HomelabVmidCutoverReference.views.json"),
               "gitlab-standalone-vm": (MODELS / "software-delivery/GitLabStandaloneVmRealization.sysml",
                   HERE / "GitLabStandaloneVmRealization.views.json"),
               "observability-deployment-profiles": (MODELS / "trust-and-evidence/ObservabilityDeploymentProfiles.sysml",
                   HERE / "ObservabilityDeploymentProfiles.views.json"),
               "independent-health-runtime": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-logging-reference-path": (MODELS / "trust-and-evidence/IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "gitlab-data-filesystem-backup": (MODELS / "software-delivery/GitLabDataBackupRealization.sysml",
                   HERE / "GitLabDataBackupRealization.views.json"),
               "keycloak-files-backup": (MODELS / "control-services/ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "offsite-recovery-path": (MODELS / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "keycloak-files-recovery": (MODELS / "control-services/ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "netbox-paired-recovery": (MODELS / "control-services/ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "authorized-recovery-path": (MODELS / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "complete-host-loss-recovery": (MODELS / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "control-basic-platform": (MODELS / "platform/kubernetes/ControlPlatformProductArchitecture.sysml",
                   HERE / "ControlPlatformProductArchitecture.views.json"),
               "control-talos-vm-realization": (MODELS / "platform/kubernetes/ControlKaasTalosReference.sysml",
                   HERE / "ControlKaasTalosReference.views.json"),
               "control-application-reference": (MODELS / "control-services/ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "tier-repository-ownership": (MODELS / "change-management/HomelabTierOwnership.sysml",
                                             HERE / "HomelabTierOwnership.views.json"),
               "foundation-bootstrap-guest-realization": (MODELS / "deployment/HomelabFoundationReference.sysml", HERE / "HomelabFoundationReference.views.json"),
               "general-podman-runner-vm": (MODELS / "software-delivery/PodmanRunnerVmRealization.sysml", HERE / "PodmanRunnerVmRealization.views.json"),
               "logging-certificate-enrollment": (MODELS / "trust/HomelabCertificateEnrollment.sysml", HERE / "HomelabCertificateEnrollment.views.json"),
               "delivery-argocd-scoped-application": (MODELS / "software-delivery/ArgoCdApplicationRealization.sysml", HERE / "ArgoCdApplicationRealization.views.json"),
               "tier-guest-provisioning-inputs": (MODELS / "deployment/GuestProvisioningInputs.sysml", HERE / "GuestProvisioningInputs.views.json"),
               "lab-runtime-profiles": (MODELS / "lab-environments/HomelabLabEnvironmentSpecification.sysml",
                   HERE / "HomelabLabEnvironmentSpecification.views.json"),
               "protected-log-producer-scope": (MODELS / "trust-and-evidence/ProtectedLogProducerRealization.sysml", HERE / "ProtectedLogProducerRealization.views.json"),
               "protected-control-node-collection": (MODELS / "trust-and-evidence/ProtectedLogProducerRealization.sysml", HERE / "ProtectedLogProducerRealization.views.json"),
               "network-hsm-issuer-alternative": (MODELS / "trust/NetworkHsmIssuerRealization.sysml", HERE / "NetworkHsmIssuerRealization.views.json"),
               "cnpg-claim-storage-and-backing": (MODELS / "control-services/ControlServicesProductArchitecture.sysml", HERE / "ControlServicesProductArchitecture.views.json"),
               "cnpg-claim-collection-review": (MODELS / "control-services/ControlServicesProductArchitecture.sysml", HERE / "ControlServicesProductArchitecture.views.json"),
               "services-promotion-network-dependencies": (MODELS / "software-delivery/kubernetes/ServicesWorkloadArchitecture.sysml",
                            HERE / "ServicesWorkloadArchitecture.views.json"),
               "services-promotion-workload-ownership": (MODELS / "software-delivery/kubernetes/ServicesWorkloadArchitecture.sysml",
                            HERE / "ServicesWorkloadArchitecture.views.json"),
               "control-netbox-network-dependencies": (MODELS / "control-services/kubernetes/ControlWorkloadArchitecture.sysml",
                            HERE / "ControlWorkloadArchitecture.views.json"),
               "control-netbox-cache-workload": (MODELS / "control-services/kubernetes/ControlWorkloadArchitecture.sysml",
                            HERE / "ControlWorkloadArchitecture.views.json"),
               "vault-dedicated-vm-runtime": (MODELS / "control-services/VaultServerDeploymentProfiles.sysml", HERE / "VaultServerDeploymentProfiles.views.json"),
               "vault-transit-unseal-alternative": (MODELS / "control-services/VaultTransitUnsealRealization.sysml", HERE / "VaultTransitUnsealRealization.views.json"),
               "windows-identity-compatibility-options": (MODELS / "control-services/WindowsIdentityCompatibilityReference.sysml", HERE / "WindowsIdentityCompatibilityReference.views.json"),
               "published-tls-qualification": (MODELS / "service-access/PublishedTlsQualification.sysml", HERE / "PublishedTlsQualification.views.json"),
               "protected-logging-job-health": (MODELS / "trust-and-evidence/ProtectedLoggingJobHealth.sysml", HERE / "ProtectedLoggingJobHealth.views.json"),
               "observability-kubernetes-diagnostic-export": (MODELS / "trust-and-evidence/KubernetesDiagnosticRealization.sysml", HERE / "KubernetesDiagnosticRealization.views.json"),
               "vmid-allocation-convention": (MODELS / "change-management/HomelabVmidAllocationReference.sysml", HERE / "HomelabVmidAllocationReference.views.json"),
               "software-issuer-key-custody": (MODELS / "trust/SoftwareIssuerKeyRealization.sysml", HERE / "SoftwareIssuerKeyRealization.views.json"),
               "observability-dedicated-vm-initial-placement": (MODELS / "trust-and-evidence/ObservabilityInitialPlacementReference.sysml", HERE / "ObservabilityInitialPlacementReference.views.json"),
               "platform-recovery-cutover": (MODELS / "resilience/PlatformRecoveryCutover.sysml", HERE / "PlatformRecoveryCutover.views.json"),
               "proxmox-host-management-ssh": (MODELS / "deployment/ProxmoxHostManagementReference.sysml", HERE / "ProxmoxHostManagementReference.views.json"),
               "linux-guest-deployment-state": (MODELS / "deployment/GuestProvisioningInputs.sysml", HERE / "GuestProvisioningInputs.views.json"),
               "local-usb-issuer": (MODELS / "trust/LocalUsbIssuerRealization.sysml", HERE / "LocalUsbIssuerRealization.views.json"),
               "independent-openbao-signing": (MODELS / "trust/OpenBaoSigningReference.sysml", HERE / "OpenBaoSigningReference.views.json"),
               "usb-provider-members-and-recovery": (MODELS / "trust/HomelabHsmAccess.sysml", HERE / "HomelabHsmAccess.views.json"),
               "availability-post-rejoin-placement": (MODELS / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "observability-approved-side-paths": (MODELS / "trust-and-evidence/ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json")}

PROJECT_SCOPED_VIEWS = {
    "private-api-gateway-backing",
    "proxmox-direct-ceph-fabric",
    "infrastructure-issuer-routine-public-objects",
    "original-infrastructure-issuer-recovery",
    "delivery-kubernetes-job-image-start",
    "complete-host-loss-recovery",
    "software-intake-use-case-coverage",
    "cluster-ha-maintenance-acceptance",
    "observability-workload-placement",
    "observability-pipeline-placement",
    "availability-running-member-failover",
    "availability-fenced-vm-restart",
    "availability-planned-live-migration",
    "platform-availability-mechanisms",
    "directory-initial-placement",
    "directory-post-fence-placement",
    "control-acknowledged-state-backing",
    "delivery-cross-tier-authority",
    "resource-access-boundaries",
    "availability-post-rejoin-placement",
    "usb-provider-members-and-recovery",
    "local-usb-issuer",
    "independent-openbao-signing",
    "linux-guest-deployment-state",
    "proxmox-host-management-ssh",
    "platform-recovery-cutover",
    "observability-dedicated-vm-initial-placement",
    "software-issuer-key-custody",
    "vmid-allocation-convention",
    "windows-identity-compatibility-options",
    "published-tls-qualification",
    "protected-logging-job-health",
    "observability-kubernetes-diagnostic-export",
    "network-hsm-issuer-alternative",
    "cnpg-claim-storage-and-backing",
    "cnpg-claim-collection-review",
    "services-promotion-network-dependencies",
    "services-promotion-workload-ownership",
    "control-netbox-network-dependencies",
    "control-netbox-cache-workload",
    "vault-dedicated-vm-runtime",
    "vault-transit-unseal-alternative",
    "delivery-argocd-scoped-application",
    "tier-guest-provisioning-inputs",
    "lab-runtime-profiles",
    "protected-log-producer-scope",
    "protected-control-node-collection",
    "foundation-bootstrap-guest-realization",
    "general-podman-runner-vm",
    "logging-certificate-enrollment",
    "foundation-network-commissioning-path",
    "foundation-network-commissioning-order",
    "vmid-full-clone-cutover",
    "gitlab-standalone-vm",
    "observability-deployment-profiles",
    "dedicated-observability-vms",
    "independent-monitoring-placement",
    "orca-original-state-custody",
    "ceremony-environment-reference",
    "dedicated-observability-delivery",
    "gitlab-data-filesystem-backup",
    "keycloak-files-backup",
    "offsite-recovery-path",
    "keycloak-files-recovery",
    "netbox-paired-recovery",
    "guest-attachment-variants",
    "verified-publication-guest-realization",
    "ceph-osd-physical-backing",
    "protected-infrastructure-runner",
    "protected-checkpoint-recovery",
    "protected-logging-routing",
    "protected-logging-receiver",
    "identity-guest-realization",
    "vault-audit-delivery-and-acceptance",
    "secret-access-and-recovery-context",
    "vault-persistence-and-placement",
    "infrastructure-issuer-obligations",
    "software-intake-logical", "boot-integrity-key-protection",
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def normalized(path):
    # Git CRLF conversion must not change semantic-source or export fingerprints.
    return path.read_text(encoding="utf-8-sig").replace("\r\n", "\n").encode("utf-8")


def encoded(value):
    return (json.dumps(value, indent=2, ensure_ascii=False) + "\n").encode("utf-8")


def native_sources():
    return sorted([*MODELS.rglob("*.sysml"), *MODELS.rglob("*.kerml")],
                  key=lambda p: p.relative_to(MODELS).as_posix())


def verify_membership(svg, view):
    tree = ET.fromstring(svg)
    for attribute, entries, key in (
        ("data-model", view["nodes"], "element"),
        ("data-relation", view["edges"], "element"),
        ("data-boundary", view.get("boundaries", []), "id"),
    ):
        selected = {entry[key]: entry.get("parent", "") for entry in entries}
        actual = {element.attrib[attribute]: element.attrib.get("data-parent", "")
                  for element in tree.iter() if attribute in element.attrib}
        if actual.keys() != selected.keys():
            raise RuntimeError(f"SVG {attribute} membership differs from selection for {view['id']}")
        if attribute != "data-relation" and actual != selected:
            raise RuntimeError(f"SVG {attribute} containment differs from selection for {view['id']}")
    if tree.attrib.get("data-view-id") != view["id"]:
        raise RuntimeError("SVG view identity differs from selection")


def verify_dependency_sources():
    record = json.loads(PROVENANCE.read_text(encoding="utf-8"))
    hashes = {PROVENANCE.relative_to(ROOT).as_posix(): sha(normalized(PROVENANCE))}

    def visit(value):
        if isinstance(value, dict):
            if "localPath" in value and "sha256" in value:
                path = (ROOT / value["localPath"]).resolve()
                if not path.is_relative_to(ROOT) or sha(path.read_bytes()) != value["sha256"]:
                    raise RuntimeError(f"Vendored dependency differs from provenance: {value['localPath']}")
                hashes[value["localPath"]] = value["sha256"]
            for child in value.values():
                visit(child)
        elif isinstance(value, list):
            for child in value:
                visit(child)

    visit(record)
    if len(hashes) < 3:
        raise RuntimeError("SYSMOD provenance must pin at least its native source and license")
    return hashes


def invoke(command):
    result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=360)
    if result.returncode:
        raise RuntimeError(result.stdout + result.stderr)
    return result.stdout


def validate(binary, toolchain, lock, source_bytes):
    identity = json.loads(invoke([binary, "version", "-json"]))
    for key in ("revision", "sourceState", "executableSHA256"):
        if identity.get(key) != lock["skyview"][key]:
            raise RuntimeError(f"SkyView {key} differs from toolchain.lock.json")
    options = ["-toolchain", toolchain] if toolchain else []
    standards = json.loads(invoke([binary, "standards-info", *options]))
    if standards.get("state") != "verified":
        raise RuntimeError("Native standards installation is not verified")
    if standards.get("lockSHA256") != lock["standardsLockSHA256"]:
        raise RuntimeError("Native standards lock differs from toolchain.lock.json")
    report = WORK / "native-validation.json"
    # Never reuse an earlier passing report; the checker writes failed attempts too.
    report.unlink(missing_ok=True)
    # Keep temporary validator I/O on Linux storage; source authority stays in this checkout.
    # A WSL-mounted Windows working directory can exhaust the native check's time budget.
    with tempfile.TemporaryDirectory(prefix="homelab-native-validation-") as temporary:
        native_root = Path(temporary)
        for source, data in source_bytes.items():
            target = native_root / source.relative_to(MODELS)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        result = subprocess.run(
            [binary, "lint", "-project-dir", str(native_root), *options, "-timeout", "10m",
             "-report", str(report)], cwd=native_root, capture_output=True, text=True, timeout=660,
        )
    (WORK / "native-validation.log").write_text(result.stdout + result.stderr, encoding="utf-8")
    if result.returncode or not report.exists():
        raise RuntimeError(f"Native validation failed or unavailable; inspect {report}")
    checked = json.loads(report.read_text(encoding="utf-8"))
    if checked.get("status") != "passed":
        raise RuntimeError(f"Native validation status is {checked.get('status')}; inspect {report}")
    return identity, standards, checked


def bundle_inputs(source_bytes):
    # Stream baseline blobs through Git and read only changed tracked files on the
    # working-tree filesystem. Native inputs and rendered outputs have their own gates.
    generated = {(OUTPUT / output).relative_to(ROOT).as_posix()
                 for output in (*NAMES.values(), "manifest.json")}

    def include(relative):
        return Path(relative).suffix.lower() not in {".sysml", ".kerml"} and relative not in generated

    git = os.environ.get("HOMELAB_BUNDLE_GIT", "git")
    baseline = subprocess.check_output([git, "archive", "--format=zip", "HEAD"], cwd=ROOT, timeout=120)
    with ZipFile(BytesIO(baseline)) as snapshot:
        files = {item.filename: snapshot.read(item) for item in snapshot.infolist()
                 if not item.is_dir() and not stat.S_ISLNK(item.external_attr >> 16)
                 and include(item.filename)}

    changed = subprocess.check_output(
        [git, "diff", "--name-only", "--no-renames", "-z", "HEAD", "--"], cwd=ROOT, timeout=120,
    )
    for entry in changed.split(b"\0"):
        if not entry:
            continue
        relative = os.fsdecode(entry)
        if not include(relative):
            continue
        path = ROOT / relative
        if path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(ROOT):
            files[relative] = path.read_bytes()
        else:
            files.pop(relative, None)

    # These project-owned reader assets must also work in a pre-commit review.
    for relative in REVIEW_READER_FILES:
        path = ROOT / relative
        if not path.is_file() or path.is_symlink() or not path.resolve().is_relative_to(ROOT):
            raise RuntimeError(f"Review reader asset is missing or outside the checkout: {relative}")
        files[relative] = path.read_bytes()

    manifest = {"version": 1, "name": "Homelab architecture",
                "origin": {"kind": "upload"},
                "defaultView": {"file": RENDER_SOURCE.relative_to(ROOT).as_posix(), "id": "system-overall"}}
    files[".skyview.project.json"] = encoded(manifest)
    files.update({p.relative_to(ROOT).as_posix(): data for p, data in source_bytes.items()})
    for source, layout in dict(VIEW_INPUTS.values()).items():
        sidecar = source.with_name(f".{source.stem}.views.json")
        selection = normalized(layout)
        files[layout.relative_to(ROOT).as_posix()] = selection
        files[sidecar.relative_to(ROOT).as_posix()] = selection
    return files


def prepare_bundle(files):
    bundle_path = WORK / "Homelab.skyview.zip"
    with ZipFile(bundle_path, "w") as bundle:
        for name, data in sorted(files.items()):
            entry = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            entry.compress_type = ZIP_DEFLATED
            bundle.writestr(entry, data)
    return bundle_path


def assess_native_fixture(args, standards, source_bytes, name, cases, scope):
    fixture = ROOT / "tests/fixtures" / f"{name}.sysml"
    probe = normalized(fixture)
    adapter = Path(args.adapter).resolve()
    if sha(adapter.read_bytes()) != standards["adapterSHA256"]:
        raise RuntimeError(f"{name} evaluator differs from the native adapter pin")
    home = Path(args.toolchain).resolve()
    files = {path.relative_to(MODELS).as_posix(): data.decode("utf-8") for path, data in source_bytes.items()}
    files[fixture.name] = probe.decode("utf-8")
    request = {"files": files, "calculation": {"file": fixture.name,
               "name": f"{name}::Prove", "arguments": []}}
    try:
        result = subprocess.run(["java", "-Xmx1g", "-Dfile.encoding=UTF-8", "-Djdk.serialFilter=!*",
                                 "-cp", str(home / "kernel.jar"), str(adapter), str(home / "sysml.library")],
                                cwd=ROOT, input=json.dumps(request), capture_output=True, text=True, timeout=360)
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(f"Native {name} evaluation exceeded {error.timeout} seconds") from error
    report = WORK / f"{name}.json"
    report.write_text(result.stdout, encoding="utf-8")
    report.with_suffix(".log").write_text(result.stderr, encoding="utf-8")
    if result.returncode:
        raise RuntimeError(f"Native {name} evaluation failed: {report}")
    observed = json.loads(result.stdout)
    expected = (1 << cases) - 1
    if (observed.get("value") != expected or observed.get("diagnostics") or observed.get("evaluationError")
            or observed.get("filesChecked") != len(files) or normalized(fixture) != probe
            or sha(adapter.read_bytes()) != standards["adapterSHA256"]):
        raise RuntimeError(f"One or more {name} fixture checks failed: {report}")
    return {"status": "passed", "fixtureSHA256": sha(probe), "casesChecked": cases, "scope": scope}


def assess_trust_chain(args, standards, source_bytes):
    return assess_native_fixture(args, standards, source_bytes, "InfrastructureTrustChainProbe", 8,
                                 "Native predicate on synthetic public evidence values. Site verification remains planned.")


def assess_boot_protection(args, standards, source_bytes):
    return assess_native_fixture(args, standards, source_bytes, "BootProtectionProbe", 18,
                                 "Native boot, enrolled unlock and original recovery on synthetic identities and findings.")


def assess_ceph_host_media(args, standards, source_bytes):
    return assess_native_fixture(
        args, standards, source_bytes, "CephHostMediaProbe", 4,
        "Synthetic extent and media occurrences test host membership, shared backing and foreign-device refusal.",
    )


def assess_proxmox_ha(args, standards, source_bytes):
    return assess_native_fixture(
        args, standards, source_bytes, "ProxmoxHaBoundaryProbe", 26,
        "Synthetic guest restart, retry exhaustion and maintenance gates. Site HA and write recovery remain unqualified.",
    )


def assess_control_audit_receipt(args, standards, source_bytes):
    return assess_native_fixture(
        args, standards, source_bytes, "ControlAuditReceiptProbe", 9,
        "Synthetic Control acknowledgment predicate with absent, untrusted or mismatched receipt and undurable state cases.",
    )


def assess_vault_transit_startup(args, standards, source_bytes):
    return assess_native_fixture(
        args, standards, source_bytes, "VaultTransitStartupProbe", 12,
        "Synthetic Vault Transit startup admission and matching successful result. Provider commissioning remains planned.",
    )


def assess_vmid_allocation_format(args, standards, source_bytes):
    return assess_native_fixture(
        args, standards, source_bytes, "VmidAllocationFormatProbe", 14,
        "Synthetic guest and template format cases. Site reservation and existing identity are separately reviewed.",
    )


def assess_software_issuer_identity(args, standards, source_bytes):
    return assess_native_fixture(
        args, standards, source_bytes, "SoftwareIssuerIdentityProbe", 7,
        "Synthetic public token identity comparisons. Issuer custody and recovery need separate evidence.",
    )


NETWORK_PLAN = "HL-PRODUCT-NETWORK-PLAN"
NETWORK_ZONES = {f"HL-NET-ZONE-{name}" for name in ("DMZ", "SERVICES", "CONTROL", "FABRIC")}
CACHE_PAIR = "HL-PRODUCT-CACHE-EXAMPLE"
CACHE_GUESTS = {f"HL-PRODUCT-CACHE-{n}": f"HL-CACHE-{n}-OS" for n in (1, 2)}
SDN_PROFILE = "HL-PROXMOX-REFERENCE-SDN-GROUPS"
SDN_ZONES = {f"HL-PROXMOX-REFERENCE-SDN-{name}" for name in ("DMZ", "SERVICES", "CONTROL")}
GATEWAY = "HL-NET-COMMISSIONING-GATEWAY"
PART_OWNERS = {NETWORK_PLAN, *NETWORK_ZONES, CACHE_PAIR, *CACHE_GUESTS, *CACHE_GUESTS.values(),
               SDN_PROFILE, *SDN_ZONES, GATEWAY}


def assess_containment(parts, views):
    """Compare native composition with selected nesting before checking the rendered SVG."""
    def require_owner(child, parent):
        fact = parts.get(child, {})
        if fact.get("owner") != parent or fact.get("composite") is not True:
            raise RuntimeError(f"Expected native composite part {child} directly under {parent}, got {fact}")

    selected = {view["id"]: view for view in views}

    def check_view(name, children):
        nodes = {node["element"]: node.get("parent") for node in selected[name]["nodes"]}
        for child in children:
            parent = parts[child]["owner"]
            if parent not in nodes or nodes.get(child) != parent:
                raise RuntimeError(f"{name} must show {child} inside its native owner {parent}")

    if {key for key, fact in parts.items() if fact["owner"] == NETWORK_PLAN} != NETWORK_ZONES:
        raise RuntimeError("Expected the four native zones directly under the platform network plan")
    for zone in NETWORK_ZONES:
        require_owner(zone, NETWORK_PLAN)
    networks = {key for key, fact in parts.items() if fact["owner"] in NETWORK_ZONES}
    for child in networks:
        require_owner(child, parts[child]["owner"])
    plan = selected["platform-reference-network-plan"]
    if plan["subject"] != NETWORK_PLAN or {n["element"] for n in plan["nodes"]} != networks | NETWORK_ZONES:
        raise RuntimeError("Network plan selection differs from native zones and their direct parts")
    check_view(plan["id"], networks)
    attachments = selected["platform-reference-attachments"]
    check_view(attachments["id"], networks.intersection(node["element"] for node in attachments["nodes"]))

    for zone in SDN_ZONES:
        require_owner(zone, SDN_PROFILE)
    for name in ("EDGE", "SERVICES", "CONTROL", "FABRIC"):
        require_owner(f"HL-GATEWAY-{name}", GATEWAY)
    vnets = {key for key, fact in parts.items() if fact["owner"] in SDN_ZONES and key.endswith("-VNET")}
    for vnet in vnets:
        require_owner(vnet, parts[vnet]["owner"])
    variants = selected["guest-attachment-variants"]
    shown = {n["element"] for n in variants["nodes"] if n.get("parent") in SDN_ZONES}
    if not vnets or vnets != shown:
        raise RuntimeError("SDN view must include the reference profile's native VNets")
    check_view(variants["id"], SDN_ZONES | vnets)

    for n, (guest, system) in enumerate(CACHE_GUESTS.items(), 1):
        require_owner(guest, CACHE_PAIR)
        data, boot, nic = f"{guest}-DISK", f"HL-CACHE-{n}-BOOT-DISK", f"HL-CACHE-{n}-NIC"
        proxy, failover, agent = f"HL-PRODUCT-SQUID-{n}", f"HL-PRODUCT-KEEPALIVED-{n}", f"HL-CACHE-{n}-AGENT"
        for component in (system, data, boot, nic):
            require_owner(component, guest)
        for service in (proxy, failover, agent):
            require_owner(service, system)
        check_view("controlled-proxy-pair", {system, data, proxy, failover})
        if n == 1:
            check_view("cache-guest-realization", {system, data, boot, nic, proxy, failover, agent})
    return {"status": "passed", "cacheGuests": len(CACHE_GUESTS), "networkZones": len(NETWORK_ZONES),
            "networks": len(networks), "sdnZones": len(SDN_ZONES), "vnets": len(vnets),
            "scope": "Reference guest, gateway, network and SDN composition and selected view nesting"}


def publish(args):
    if sys.platform != "linux":
        raise RuntimeError("Run this workflow in Linux (the existing AlmaLinux WSL environment)")
    if not args.skyview:
        raise RuntimeError("Set SKYVIEW_BIN or pass --skyview with the pinned Linux executable")
    WORK.mkdir(parents=True, exist_ok=True)
    lock = json.loads(LOCK.read_text(encoding="utf-8"))
    dependency_hashes = verify_dependency_sources()
    sources = native_sources()
    if not sources or not (MODELS / "HomelabProject.sysml").is_file():
        raise RuntimeError("Expected the native HomelabProject.sysml entry point and project sources")
    source_bytes = {p: normalized(p) for p in sources}
    source_snapshot = {p.relative_to(ROOT).as_posix(): sha(data) for p, data in source_bytes.items()}
    layouts = tuple(dict.fromkeys(layout for _, layout in VIEW_INPUTS.values()))
    presentation_paths = (*layouts, LOCK, Path(__file__),
                          HERE / "check_configurations.py", HERE / "selected_configurations.py",
                          HERE / "InspectConfiguration.java",
                          ROOT / "tests" / "fixtures" / "ControlAuditReceiptProbe.sysml",
                          ROOT / "tests" / "fixtures" / "VaultTransitStartupProbe.sysml",
                          ROOT / "tests" / "fixtures" / "VmidAllocationFormatProbe.sysml",
                          ROOT / "tests" / "fixtures" / "SoftwareIssuerIdentityProbe.sysml")
    presentation_snapshot = {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in presentation_paths}
    identity, standards, checked = validate(args.skyview, args.toolchain, lock, source_bytes)
    current_sources = native_sources()
    if source_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in current_sources}:
        raise RuntimeError("Native sources changed during validation; rerun against the new baseline")
    if dependency_hashes != verify_dependency_sources():
        raise RuntimeError("Dependency provenance changed during validation; rerun")
    if checked.get("filesChecked") != len(sources):
        raise RuntimeError("Native validator source scope differs from the publication source scope")
    # Static validity does not execute selected-value constraints or establish placement.
    # Read the selected native model with the pinned evaluator, independently of literal examples.
    # Share one pinned AST read. Ownership is independent of configuration counts and placements.
    configuration_assessment = assess_selected(args, part_owners=PART_OWNERS)
    if configuration_assessment.get("status") != "passed":
        raise RuntimeError("Selected native configuration assessment failed or was unavailable; inspect .tmp/skyview/selected-configuration.json")
    trust_chain_assessment = assess_trust_chain(args, standards, source_bytes)
    boot_protection_assessment = assess_boot_protection(args, standards, source_bytes)
    ceph_host_media_assessment = assess_ceph_host_media(args, standards, source_bytes)
    proxmox_ha_assessment = assess_proxmox_ha(args, standards, source_bytes)
    control_audit_receipt_assessment = assess_control_audit_receipt(args, standards, source_bytes)
    vault_transit_startup_assessment = assess_vault_transit_startup(args, standards, source_bytes)
    vmid_allocation_format_assessment = assess_vmid_allocation_format(args, standards, source_bytes)
    software_issuer_identity_assessment = assess_software_issuer_identity(args, standards, source_bytes)
    if source_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in native_sources()}:
        raise RuntimeError("Native sources changed during configuration assessment; rerun")
    bundle_files = bundle_inputs(source_bytes)
    # Each saved view selects declarations in its owning source. The placement context
    # binds typed references to existing occurrences; it is not another operational model.
    views = [view for layout in layouts for view in json.loads(layout.read_text(encoding="utf-8"))["views"]]
    if len(views) != len(NAMES) or {v["id"] for v in views} != set(NAMES) or set(NAMES) != set(VIEW_INPUTS):
        raise RuntimeError("Saved view IDs do not match the publication registry")
    containment = assess_containment(configuration_assessment.pop("ownedParts", {}), views)
    outputs = {}
    with tempfile.TemporaryDirectory(prefix="homelab-project-render-") as temporary:
        project = Path(temporary)
        # Multi-file views use only the validated source snapshot, even in a dirty working tree.
        for source, data in source_bytes.items():
            target = project / source.relative_to(ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        for view in views:
            native, config = VIEW_INPUTS[view["id"]]
            destination = WORK / NAMES[view["id"]]
            destination.parent.mkdir(parents=True, exist_ok=True)
            destination.unlink(missing_ok=True)
            command = [args.skyview, "render"]
            if view["id"] in PROJECT_SCOPED_VIEWS:
                native_path = native.relative_to(ROOT)
                config_path = config.relative_to(ROOT)
                target = project / config_path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(normalized(config))
                command.extend(("-project-dir", str(project), "-in", str(native_path), "-views", str(config_path)))
            else:
                command.extend(("-in", str(native), "-views", str(config)))
            invoke([*command, "-view", view["id"], "-out", str(destination)])
            outputs[NAMES[view["id"]]] = destination.read_bytes()
            verify_membership(outputs[NAMES[view["id"]]], view)
    if source_bytes != {p: normalized(p) for p in native_sources()}:
        raise RuntimeError("Native sources changed during rendering; no publication written")
    if presentation_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in presentation_paths}:
        raise RuntimeError("Presentation or tooling changed during publication; no publication written")
    if dependency_hashes != verify_dependency_sources() or bundle_files != bundle_inputs(source_bytes):
        raise RuntimeError("Dependency or bundle input changed during publication; no publication written")
    if json.loads(invoke([args.skyview, "version", "-json"])) != identity:
        raise RuntimeError("Renderer executable changed during publication; no publication written")
    manifest = {
        "version": 1,
        "scope": "Model-derived design-intent views; no implementation or operational verdict",
        "baseline": lock["deploymentBaseline"],
        "sources": source_snapshot,
        "renderInput": {"path": RENDER_SOURCE.relative_to(ROOT).as_posix(),
                        "sha256": source_snapshot[RENDER_SOURCE.relative_to(ROOT).as_posix()]},
        "dependencyProvenance": dependency_hashes,
        "presentation": presentation_snapshot,
        "skyview": {k: identity[k] for k in ("version", "revision", "sourceState", "executableSHA256")},
        "nativeValidation": {
            "status": checked["status"], "filesChecked": checked.get("filesChecked"),
            "sourceSHA256": checked.get("sourceSHA256"),
            "standardsRelease": standards["release"]["release"],
            "lockSHA256": standards["lockSHA256"],
            "adapterSHA256": standards.get("adapterSHA256"),
            "libraryFindings": len(checked.get("libraryDiagnostics", [])),
            "projectFindings": len(checked.get("diagnostics", [])),
            "meaning": "Native static project validation; not standards conformance certification",
        },
        "configurationAssessment": configuration_assessment,
        "containmentAssessment": containment,
        "trustChainAssessment": trust_chain_assessment,
        "bootProtectionAssessment": boot_protection_assessment,
        "cephHostMediaAssessment": ceph_host_media_assessment,
        "proxmoxHaAssessment": proxmox_ha_assessment,
        "controlAuditReceiptAssessment": control_audit_receipt_assessment,
        "vaultTransitStartupAssessment": vault_transit_startup_assessment,
        "vmidAllocationFormatAssessment": vmid_allocation_format_assessment,
        "softwareIssuerIdentityAssessment": software_issuer_identity_assessment,
        "views": [{"id": v["id"], "subject": v["subject"], "output": NAMES[v["id"]],
                   "renderInput": {"path": VIEW_INPUTS[v["id"]][0].relative_to(ROOT).as_posix(),
                                   "sha256": source_snapshot[VIEW_INPUTS[v["id"]][0].relative_to(ROOT).as_posix()]},
                   "selection": VIEW_INPUTS[v["id"]][1].relative_to(ROOT).as_posix(),
                   "sha256": sha(outputs[NAMES[v["id"]]])} for v in views],
    }
    outputs["manifest.json"] = encoded(manifest)
    if args.check:
        stale = [name for name, data in outputs.items()
                 if not (OUTPUT / name).is_file() or (OUTPUT / name).read_bytes() != data]
        if stale:
            raise RuntimeError("Generated outputs are missing or stale: " + ", ".join(stale))
        print("PASS: native project validation and all generated views/manifest are current")
    else:
        for name, data in outputs.items():
            published = OUTPUT / name
            published.parent.mkdir(parents=True, exist_ok=True)
            published.write_bytes(data)
        print(f"Published {len(views)} SkyView SVGs and their source/tool manifest")
    bundle_files.update({(OUTPUT / name).relative_to(ROOT).as_posix(): data
                         for name, data in outputs.items()})
    bundle = prepare_bundle(bundle_files)
    print(f"Importable project ZIP: {bundle}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs="?", choices=["publish"], default="publish")
    parser.add_argument("--skyview", default=os.environ.get("SKYVIEW_BIN"))
    parser.add_argument("--toolchain", default=os.environ.get("SKYVIEW_SYSML_HOME"))
    parser.add_argument("--adapter", default=os.environ.get("SKYVIEW_NATIVE_ADAPTER"),
                        help="Exact pinned native evaluator adapter source")
    parser.add_argument("--check", action="store_true", help="validate and reject stale published output")
    args = parser.parse_args()
    try:
        publish(args)
    except (RuntimeError, subprocess.TimeoutExpired, OSError, ValueError, KeyError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        raise SystemExit(1) from error


if __name__ == "__main__":
    main()
