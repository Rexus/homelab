"""Validate the native project, publish real SkyView SVGs, and prepare a reviewable ZIP."""

import argparse
import hashlib
from io import BytesIO
import json
import os
import re
import stat
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
from selected_configurations import MODEL_ROOT, assess_selected, native_timeout

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
# The native owners below share a single model. Published SVG locations remain stable in NAMES.
APPLICATION_SERVICES_ROOT = MODEL_ROOT / "application-services"
APPLICATIONS_ROOT = APPLICATION_SERVICES_ROOT / "applications"
PUBLIC_EDGE_ROOT = APPLICATION_SERVICES_ROOT / "public-edge"
PLATFORM_SERVICES_ROOT = MODEL_ROOT / "platform-services"
SOFTWARE_SUPPLY_ROOT = PLATFORM_SERVICES_ROOT / "software-supply"
INTAKE_ROOT = SOFTWARE_SUPPLY_ROOT / "software-intake"
DELIVERY_ROOT = SOFTWARE_SUPPLY_ROOT / "software-delivery"
KUBERNETES_ROOT = PLATFORM_SERVICES_ROOT / "workload-execution/kubernetes"
IDENTITY_ROOT = PLATFORM_SERVICES_ROOT / "identity"
TRUST_ROOT = PLATFORM_SERVICES_ROOT / "trust"
INFRASTRUCTURE_ROOT = MODEL_ROOT / "cloud-infrastructure"
SHARED_PLATFORM_ROOT = INFRASTRUCTURE_ROOT / "shared-platform"
HARDWARE_NETWORKING_ROOT = INFRASTRUCTURE_ROOT / "hardware/networking"
MANAGEMENT_ROOT = MODEL_ROOT / "cloud-service-management"
OPERATIONS_ROOT = MANAGEMENT_ROOT / "operations"
CHANGE_MANAGEMENT_ROOT = MANAGEMENT_ROOT / "change-management"
PROVISIONING_ROOT = MANAGEMENT_ROOT / "provisioning"
SECURITY_ROOT = MODEL_ROOT / "security-and-privacy"
SERVICE_ACCESS_ROOT = SECURITY_ROOT / "service-access"
EVIDENCE_ROOT = SECURITY_ROOT / "trust-and-evidence"

RENDER_SOURCE = MODEL_ROOT / "HomelabLogicalArchitecture.sysml"
PLACEMENT_SOURCE = MODEL_ROOT / "views/HomelabPlacementViews.sysml"
CONFIGURATION_SOURCE = SHARED_PLATFORM_ROOT / "hosting/PlatformConfiguration.sysml"
OUTPUT = ROOT / "architecture/generated"
WORK = ROOT / ".tmp/skyview"
CONFIG = HERE / "Homelab.views.json"
PLACEMENT_CONFIG = HERE / "HomelabPlacement.views.json"
CONFIGURATION_CONFIG = HERE / "HomelabConfiguration.views.json"
INTAKE_SOURCE = INTAKE_ROOT / "SoftwareIntakeProductArchitecture.sysml"
INTAKE_CONFIG = HERE / "SoftwareIntakeProxyPair.views.json"
LOCK = HERE / "toolchain.lock.json"
PROVENANCE = ROOT / "third-party/sysmod/source.json"
REVIEW_READER_FILES = (
    "shared/ansible/roles/log_forwarder/tasks/streams.yml",
    "docs/engineering/engineering-plan.svg",
    "docs/engineering/connected-architecture.md",
    "docs/engineering/software-intake-readback.md",
    "docs/engineering/protected-capacity.md",
    "docs/engineering/guest-handoff.md",
    "docs/engineering/delegated-capacity.md",
    "docs/engineering/shared-platform-review.md",
    "tier-0/scripts/delegated-capacity.py",
    "tier-0/scripts/lib/template_baseline.py",
    "tests/test_tier_template_baseline.py",
    "tests/test_delegated_capacity.py",
    "shared/scripts/check_guest_handoff.py",
    "shared/scripts/guest_plan.py",
    "shared/scripts/guest_targets.py",
    "tests/test_guest_handoff.py",
    "tests/test_guest_plan.py",
    "tests/test_guest_targets.py",
    "shared/scripts/check_capacity.py",
    "shared/scripts/check_workload.py",
    "shared/scripts/check_inventory.py",
    "shared/scripts/host_inventory.py",
    "shared/scripts/cluster_inventory.py",
    "shared/scripts/storage_qualification.py",
    "shared/scripts/ceph_placement.py",
    "shared/scripts/pve_storage.py",
    "shared/scripts/osd_media.py",
    "tests/test_storage_qualification.py",
    "tests/test_ceph_placement.py",
    "tests/test_pve_storage.py",
    "tests/test_osd_media.py",
    "tests/test_check_inventory.py",
    "tests/test_host_inventory.py",
    "tests/test_cluster_inventory.py",
    "shared/scripts/ceph_capacity.py",
    "shared/scripts/guest_sizes.py",
    "shared/scripts/hardware_sizing.py",
    "shared/scripts/quorum.py",
    "scripts/skyview/check_sizing.py",
    "scripts/skyview/check_foundation.py",
    "scripts/skyview/check_operations.py",
    "scripts/skyview/check_issuer.py",
    "scripts/skyview/check_privileged_access.py",
    "docs/engineering/privileged-access-checks.md",
    "docs/reference/capabilities/09-identity/02-passwordless-access.md",
    "docs/development/passwordless-ssh.md",
    "tests/test_privileged_access.py",
    "tests/test_tier_human_ssh.py",
    "shared/ansible/playbooks/render-human-ssh.yml",
    "shared/ansible/roles/human_ssh/defaults/main.yml",
    "shared/ansible/roles/human_ssh/tasks/main.yml",
    "shared/ansible/roles/human_ssh/tasks/listener.yml",
    "shared/ansible/roles/human_ssh/templates/sshd_config.j2",
    "shared/ansible/playbooks/workstation-fido2.yml",
    "shared/ansible/roles/workstation_fido2/tasks/main.yml",
    "shared/ansible/roles/workstation_fido2/templates/auth.j2",
    "shared/ansible/roles/workstation_fido2/templates/enroll.py.j2",
    "tier-0/ansible/group_vars/identity_passwordless.yml.example",
    "tier-0/ansible/playbooks/deployment/identity-passwordless.yml",
    "tier-0/ansible/roles/keycloak_passwordless/defaults/main.yml",
    "tier-0/ansible/roles/keycloak_passwordless/tasks/main.yml",
    "tier-0/ansible/roles/keycloak_passwordless/tasks/flow.yml",
    "tier-0/ansible/roles/keycloak_passwordless/tasks/client.yml",
    "tier-0/ansible/roles/keycloak_passwordless/tasks/enrollment.yml",
    "tests/test_tier_workstation_fido2.py",
    "tests/test_tier_keycloak_passwordless.py",
    "docs/deployment/stage-05-identity/procedures/workstation-fido2.md",
    "docs/deployment/stage-05-identity/procedures/keycloak-passwordless.md",
    "shared/ansible/playbooks/workstation-ssh.yml",
    "shared/ansible/roles/workstation_ssh/tasks/main.yml",
    "shared/ansible/roles/workstation_ssh/files/workstation-ssh-proof.py",
    "tier-0/ansible/playbooks/deployment/ssh-issuer.yml",
    "tier-0/ansible/group_vars/ssh_issuer.yml.example",
    "tier-0/ansible/roles/ssh_issuer/tasks/main.yml",
    "tier-0/ansible/roles/ssh_issuer/files/ssh_crypto.py",
    "tier-0/ansible/roles/ssh_issuer/files/ssh_issuer.py",
    "tests/test_tier_workstation_ssh.py",
    "tests/test_ssh_crypto.py",
    "tests/test_ssh_issuer.py",
    "docs/deployment/stage-05-identity/procedures/workstation-ssh.md",
    "docs/deployment/stage-05-identity/procedures/ssh-issuer.md",
    "docs/deployment/stage-05-identity/procedures/administrator-elevation.md",
    "shared/ansible/playbooks/host-elevation.yml",
    "tier-0/ansible/playbooks/deployment/admin-approval.yml",
    "shared/ansible/roles/host_elevation/tasks/main.yml",
    "shared/ansible/roles/host_elevation/tasks/contracts.yml",
    "shared/ansible/roles/host_elevation/templates/paired-su.pam.j2",
    "shared/ansible/roles/host_elevation/templates/audit.json.j2",
    "shared/ansible/roles/host_elevation/templates/diagnostics.sudoers.j2",
    "shared/ansible/roles/host_elevation/files/linux_elevation.py",
    "shared/ansible/roles/host_elevation/files/elevation_state.py",
    "shared/ansible/roles/host_elevation/files/target_receipt.py",
    "tests/test_target_receipt.py",
    "tests/test_target_authorization.py",
    "shared/ansible/roles/host_elevation/files/elevation_commands.py",
    "tier-0/ansible/roles/admin_approval/tasks/main.yml",
    "tier-0/ansible/roles/admin_approval/files/admin_approval.py",
    "tier-0/ansible/roles/admin_approval/files/admin_webauthn.py",
    "tier-0/ansible/roles/admin_approval/files/requirements.txt",
    "tests/test_admin_webauthn.py",
    "tests/test_linux_elevation.py",
    "tests/test_elevation.py",
    "shared/scripts/check_identity_withdrawal.py",
    "tier-0/ansible/playbooks/deployment/identity-withdrawal.yml",
    "tier-0/ansible/roles/identity_withdrawal/tasks/main.yml",
    "tier-0/ansible/roles/identity_withdrawal/files/keycloak_withdrawal.py",
    "tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.sql",
    "tier-0/ansible/roles/identity_withdrawal/files/realm_receipt.py",
    "shared/ansible/roles/workstation_fido2/files/mapping_receipt.py",
    "tests/test_workstation_receipt.py",
    "tests/test_realm_receipt.py",
    "tests/test_realm_receipt_database.py",
    "shared/ansible/roles/host_elevation/files/terminate_session.py",
    "shared/ansible/roles/workstation_fido2/files/withdraw_mapping.py",
    "tests/test_identity_withdrawal.py",
    "tests/test_terminate_session.py",
    "tests/test_keycloak_withdrawal.py",
    "tests/test_withdraw_mapping.py",
    "docs/operations/identity-withdrawal.md",
    "shared/ansible/playbooks/identity-event.yml",
    "shared/ansible/roles/identity_event/files/identity_event.py",
    "shared/ansible/roles/identity_event/tasks/main.yml",
    "tests/test_identity_event.py",
    "tier-0/ansible/playbooks/deployment/audit-receipt.yml",
    "tier-0/ansible/roles/audit_receipt/tasks/main.yml",
    "tier-0/ansible/roles/audit_receipt/files/audit_receipt.py",
    "tier-0/ansible/roles/audit_receipt/files/authority/go.mod",
    "tier-0/ansible/roles/audit_receipt/files/authority/main.go",
    "tier-0/ansible/roles/audit_receipt/files/authority/etcd.go",
    "tier-0/ansible/roles/audit_receipt/files/authority/main_test.go",
    "tier-0/ansible/roles/audit_receipt/files/authority/etcd_test.go",
    "tests/test_audit_receipt_role.py",
    "tests/test_audit_receipt.py",
    "tests/test_sensitive_operations.py",
    "tests/test_receipt_authority_matrix.py",
    "tests/test_access_receipt_chain.py",
    "tests/test_owner_receipt_chain.py",
    "tests/test_audit_continuity.py",
    "scripts/skyview/check_audit_continuity.py",
    "tier-0/ansible/roles/openxpki/files/Receipt.pm",
    "tier-0/ansible/roles/openxpki/files/issuer_receipt.py",
    "tier-0/ansible/roles/openxpki/files/issuer_receipt.sql",
    "tier-0/ansible/roles/openxpki/files/install_receipt.py",
    "tier-0/ansible/roles/openxpki_bundle/tasks/receipts.yml",
    "tier-0/ansible/roles/openxpki/tasks/receipts.yml",
    "tier-0/ansible/roles/openxpki/tasks/receipt-marker.yml",
    "tier-0/ansible/roles/openxpki/tasks/receipt-verify.yml",
    "tier-0/ansible/roles/openxpki/templates/issuer-receipt.socket.j2",
    "tier-0/ansible/roles/openxpki/templates/issuer-receipt@.service.j2",
    "tests/test_openxpki_receipt_database.py",
    "tests/test_openxpki_workflow_receipt.py",
    "tests/test_openxpki_receipt_install.py",
    "tests/test_issuer_receipt.py",
    "scripts/skyview/check_sensitive_operations.py",
    "tests/fixtures/receipt_interop_test.go",
    "docs/engineering/audit-receipts.md",
    "scripts/skyview/check_workload_execution.py",
    "tests/test_workload_execution.py",
    "docs/engineering/workload-execution.md",
    "scripts/skyview/check_service_continuity.py",
    "tests/test_service_continuity.py",
    "docs/engineering/service-continuity.md",
    "tests/test_foundation_handoff.py",
    "tests/test_operations_evidence.py",
    "tests/test_issuer_binding.py",
    "docs/engineering/foundation-handoff.md",
    "docs/engineering/operations-evidence.md",
    "scripts/skyview/topology_comparison.py",
    "tests/test_topology_comparison.py",
    "tests/test_ceph_capacity.py",
    "tests/test_guest_sizes.py",
    "tests/test_hardware_sizing.py",
    "tests/test_requalification.py",
    "tests/test_manager_recovery.py",
    "shared/scripts/workload_capacity.py",
    "shared/scripts/outage_analysis.py",
    "tests/test_outage_analysis.py",
    "tests/test_protected_topology.py",
    "shared/scripts/workload_plan.py",
    "tests/test_workload_plan.py",
    "tests/test_workload_capacity.py",
    "tests/test_workload_pool.py",
    "shared/scripts/proxmox_capacity.py",
    "shared/scripts/check_restoration.py",
    "scripts/skyview/capacity_projection.py",
    "scripts/skyview/check_vm_pairs.py",
    "tests/test_vm_pairs.py",
    "tier-0/ansible/roles/proxmox_ha/tasks/validate-protection.yml",
    "tier-0/ansible/roles/proxmox_ha/tasks/verify-placement.yml",
    "tests/capacity_fixture.py",
    "tests/test_capacity.py",
    "tests/test_restoration.py",
    "tests/test_capacity_projection.py",
    "scripts/skyview/cache_plan.jq",
    "scripts/skyview/check_cache_readback.py",
    "scripts/skyview/check_proxmox_separation.py",
    "tests/test_cache_readback.py",
    "tests/test_proxmox_separation.py",
    "tests/test_tier_cache_compute.py",
    "tests/test_tier_intake_recovery.py",
    "docs/reference/diagrams/legacy-model/SoftwareIntakeLogicalDesign.svg",
)
NAMES = {"system-context": "HomelabSystemContext.svg", "system-overall": "HomelabSystemOverall.svg",
         "private-cloud-boundary": "HomelabPrivateCloudBoundary.svg",
         "intake-commissioning": "deployment/SoftwareIntakeCommissioning.svg",
         "intake-continuity": "software-intake/SoftwareIntakeContinuity.svg",
         "infrastructure-issuer-obligations": "trust/HomelabIssuerObligations.svg",
         "proxmox-dual-network-underlay": "platform/networking/ProxmoxSwitchedHostNetworking.svg",
         "proxmox-direct-ceph-fabric": "platform/networking/ProxmoxDirectCephFabric.svg",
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
         "cryptographic-trust-solution": "trust/CryptographicTrustSolution.svg",
         "certificate-lifecycle": "trust/CertificateLifecycle.svg",
         "issuer-receipt": "trust/IssuerReceipt.svg",
         "protected-logging-solution": "trust-and-evidence/ProtectedLoggingSolution.svg",
         "protected-logging-sensitive": "trust-and-evidence/SensitiveOperationCoverage.svg",
         "protected-logging-producer": "trust-and-evidence/ProtectedLoggingProducer.svg",
         "observability-solution": "trust-and-evidence/ObservabilitySolution.svg",
         "trust-issuer-handoff": "trust/CryptographicTrustHandoff.svg",
         "infrastructure-issuer-realization": "trust/HomelabIssuerProductArchitecture.svg",
         "infrastructure-issuer-routine-public-objects": "trust/InfrastructureIssuerRoutinePublicObjects.svg",
         "original-infrastructure-issuer-recovery": "trust/OriginalIssuerRecovery.svg",
         "infrastructure-trust-chain": "trust/HomelabInfrastructureTrustChain.svg",
         "software-intake-obligations": "software-intake/SoftwareIntakeObligations.svg",
         "cache-guest-realization": "software-intake/SoftwareIntakeCacheGuestRealization.svg",
         "platform-reference-attachments": "platform/networking/PlatformReferenceNetworkAttachments.svg",
         "platform-reference-network-plan": "platform/networking/PlatformReferenceNetworkPlan.svg",
         "configuration-design": "HomelabConfigurationDesign.svg",
         "deployment-reference-order": "deployment/HomelabDeploymentOrder.svg",
         "foundation-bootstrap-reference": "foundation/HomelabFoundationReference.svg",
         "cache-full-clones": "software-intake/SoftwareIntakeCacheFullClones.svg",
         "cache-host-placement": "software-intake/SoftwareIntakeCacheHostPlacement.svg",
         "platform-baseline-lifecycle": "platform/hosting/PlatformBaselineLifecycle.svg",
         "managed-linux-template": "platform/hosting/ManagedLinuxTemplate.svg",
         "cache-service": "software-intake/SoftwareIntakeCacheService.svg",
         "controlled-proxy-pair": "software-intake/SoftwareIntakeControlledProxyPair.svg",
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
         "platform-use-case-coverage": "platform/PlatformUseCaseCoverage.svg",
         "platform-obligations": "platform/PlatformObligations.svg",
         "platform-guest-provisioning": "platform/PlatformGuestProvisioning.svg",
         "platform-protected-capacity": "platform/PlatformProtectedCapacity.svg",
         "platform-degradation": "resilience/PlatformDegradation.svg",
         "service-protection-restoration": "resilience/ServiceAndProtectionRestoration.svg",
         "platform-guest-examples": "platform/PlatformGuestExamples.svg",
         "shared-platform-solution": "platform/SharedPlatformSolution.svg",
         "surviving-hardware": "platform/hosting/SurvivingHardware.svg",
         "ceph-host-deployment": "platform/hosting/CephHostDeployment.svg",
         "combined-workload-capacity": "platform/hosting/CombinedWorkloadCapacity.svg",
         "host-maintenance-window": "platform/hosting/HostMaintenanceWindow.svg",
         "delegated-provisioning": "platform/DelegatedProvisioning.svg",
         "control-write-coverage": "resilience/HomelabControlWriteCoverage.svg",
         "protected-evidence-receipt": "trust-and-evidence/HomelabProtectedEvidenceReceipt.svg",
         "logging-and-telemetry": "trust-and-evidence/HomelabLoggingAndTelemetry.svg",
         "verified-software-publication": "software-intake/VerifiedSoftwarePublication.svg",
         "verified-publication-guest-realization": "software-intake/VerifiedPublicationGuestRealization.svg",
         "approved-artifact-delivery": "software-delivery/ApprovedArtifactDelivery.svg",
         "registry-publication-retrieval": "software-delivery/ArtifactRegistryAuthority.svg",
         "identity-reference-deployment": "control-services/IdentityReferenceDeployment.svg",
         "identity-passwordless-access": "control-services/PasswordlessAccess.svg",
         "identity-host-administration": "control-services/HostAdministration.svg",
         "identity-human-enrollment": "control-services/HumanEnrollment.svg",
         "identity-workstation-issuance": "control-services/WorkstationIssuance.svg",
         "identity-administrator-elevation": "control-services/AdministratorElevation.svg",
         "identity-withdrawal": "control-services/IdentityWithdrawal.svg",
         "withdrawal-receipts": "control-services/WithdrawalReceipts.svg",
         "target-receipts": "control-services/TargetReceipts.svg",
         "identity-protected-evidence": "control-services/IdentityProtectedEvidence.svg",
         "identity-audited-retirement": "trust-and-evidence/IndependentRetirementReceipt.svg",
         "private-kubernetes-api-endpoint": "platform/kubernetes/HomelabPrivateApiEndpoint.svg",
         "private-api-gateway-backing": "platform/kubernetes/PrivateApiGatewayBacking.svg",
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
         "foundation-network-commissioning-path": "platform/networking/FoundationNetworkCommissioning.svg",
         "foundation-network-commissioning-order": "platform/networking/FoundationNetworkCommissioningOrder.svg",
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
         "kubernetes-cluster-provisioning": "platform/kubernetes/KubernetesClusterProvisioning.svg",
         "control-basic-platform": "platform/kubernetes/ControlBasicPlatform.svg",
         "control-talos-vm-realization": "platform/kubernetes/ControlKaasTalosVmRealization.svg",
         "control-application-reference": "control-services/ControlApplicationReference.svg",
         "tier-repository-ownership": "change-management/HomelabTierOwnership.svg",
         "foundation-bootstrap-guest-realization": "foundation/HomelabBootstrapExecutionRealization.svg",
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
         "protected-source-response": "trust-and-evidence/ProtectedSourceResponse.svg",
         "lab-workload-runtime": "lab-environments/LabWorkloadRuntime.svg",
         "lab-workload-handoff": "lab-environments/LabWorkloadHandoff.svg",
         "service-continuity-review": "resilience/ServiceContinuityReview.svg",
         "observability-kubernetes-diagnostic-export": "trust-and-evidence/KubernetesDiagnosticRealization.svg",
         "vmid-allocation-convention": "change-management/HomelabVmidAllocationReference.svg",
         "software-issuer-key-custody": "trust/SoftwareIssuerKeyRealization.svg",
         "observability-dedicated-vm-initial-placement": "trust-and-evidence/ObservabilityInitialPlacementReference.svg",
         "platform-recovery-cutover": "resilience/PlatformRecoveryCutover.svg",
         "proxmox-host-management-ssh": "platform/hosting/ProxmoxHostManagementReference.svg",
         "linux-guest-deployment-state": "deployment/LinuxGuestDeploymentState.svg",
         "local-usb-issuer": "trust/LocalUsbIssuerRealization.svg",
         "independent-openbao-signing": "trust/OpenBaoSigningReference.svg",
         "usb-provider-members-and-recovery": "trust/HomelabHsmRecovery.svg",
         "availability-post-rejoin-placement": "resilience/PlatformPostRejoinPlacement.svg",
         "observability-approved-side-paths": "trust-and-evidence/ObservabilityApprovedSidePaths.svg"}
VIEW_INPUTS = {"system-context": (RENDER_SOURCE, CONFIG), "system-overall": (RENDER_SOURCE, CONFIG),
               "private-cloud-boundary": (RENDER_SOURCE, CONFIG),
               "intake-commissioning": (MODEL_ROOT / "deployment/HomelabDeploymentLifecycle.sysml",
                                         HERE / "HomelabDeploymentLifecycle.views.json"),
               "infrastructure-issuer-obligations": (MODEL_ROOT / "HomelabLogicalArchitecture.sysml",
                   HERE / "Homelab.views.json"),
               "proxmox-dual-network-underlay": (HARDWARE_NETWORKING_ROOT / "ProxmoxHostNetworkRealization.sysml",
                   HERE / "ProxmoxHostNetworkRealization.views.json"),
               "proxmox-direct-ceph-fabric": (HARDWARE_NETWORKING_ROOT / "ProxmoxHostNetworkRealization.sysml",
                   HERE / "ProxmoxHostNetworkRealization.views.json"),
               "vault-persistence-and-placement": (APPLICATIONS_ROOT / "ControlServicesProductArchitecture.sysml",
                   HERE / "ControlServicesProductArchitecture.views.json"),
               "vault-audit-delivery-and-acceptance": (APPLICATIONS_ROOT / "ControlServicesProductArchitecture.sysml",
                   HERE / "ControlServicesProductArchitecture.views.json"),
               "public-edge-guest-realization": (PUBLIC_EDGE_ROOT / "HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "identity-guest-realization": (MODEL_ROOT / "HomelabLogicalArchitecture.sysml",
                   HERE / "Homelab.views.json"),
               "protected-logging-receiver": (OPERATIONS_ROOT / "IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-logging-routing": (OPERATIONS_ROOT / "IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-checkpoint-recovery": (OPERATIONS_ROOT / "IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "public-edge-template-contents": (PUBLIC_EDGE_ROOT / "HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "public-edge-clone-provenance": (PUBLIC_EDGE_ROOT / "HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "boot-integrity-key-protection": (RENDER_SOURCE, CONFIG),
               "secret-access-and-recovery-context": (TRUST_ROOT / "HomelabSecretAccess.sysml",
                   HERE / "HomelabSecretAccess.views.json"),
               "three-host-placement": (PLACEMENT_SOURCE, PLACEMENT_CONFIG),
               "cryptographic-trust-solution": (TRUST_ROOT / "CryptographicTrustProductArchitecture.sysml", HERE / "CryptographicTrustProductArchitecture.views.json"),
               "certificate-lifecycle": (TRUST_ROOT / "CryptographicTrustProductArchitecture.sysml", HERE / "CryptographicTrustProductArchitecture.views.json"),
               "issuer-receipt": (TRUST_ROOT / "HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "protected-logging-solution": (OPERATIONS_ROOT / "ProtectedLoggingProductArchitecture.sysml", HERE / "ProtectedLoggingProductArchitecture.views.json"),
               "protected-logging-sensitive": (OPERATIONS_ROOT / "ProtectedLoggingProductArchitecture.sysml", HERE / "ProtectedLoggingProductArchitecture.views.json"),
               "protected-logging-producer": (OPERATIONS_ROOT / "ProtectedLoggingProductArchitecture.sysml", HERE / "ProtectedLoggingProductArchitecture.views.json"),
               "observability-solution": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml", HERE / "ObservabilityProductArchitecture.views.json"),
               "trust-issuer-handoff": (TRUST_ROOT / "CryptographicTrustVerificationCases.sysml", HERE / "CryptographicTrustVerificationCases.views.json"),
               "infrastructure-issuer-realization": (TRUST_ROOT / "HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "infrastructure-issuer-routine-public-objects": (TRUST_ROOT / "HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "original-infrastructure-issuer-recovery": (TRUST_ROOT / "HomelabIssuerProductArchitecture.sysml", HERE / "HomelabIssuerProductArchitecture.views.json"),
               "infrastructure-trust-chain": (TRUST_ROOT / "HomelabInfrastructureTrustChain.sysml", HERE / "HomelabInfrastructureTrustChain.views.json"),
               "software-intake-obligations": (INTAKE_ROOT / "SoftwareIntakeRequirements.sysml", HERE / "SoftwareIntakeRequirements.views.json"),
               "intake-continuity": (INTAKE_ROOT / "SoftwareIntakeFunctionalArchitecture.sysml",
                                     HERE / "SoftwareIntakeFunctionalArchitecture.views.json"),
               "cache-guest-realization": (INTAKE_SOURCE, INTAKE_CONFIG),
               "platform-reference-attachments": (SHARED_PLATFORM_ROOT / "networking/PlatformNetworkArchitecture.sysml", HERE / "PlatformNetworkArchitecture.views.json"),
               "platform-reference-network-plan": (SHARED_PLATFORM_ROOT / "networking/PlatformNetworkArchitecture.sysml", HERE / "PlatformNetworkArchitecture.views.json"),
               "configuration-design": (CONFIGURATION_SOURCE, CONFIGURATION_CONFIG),
               "surviving-hardware": (CONFIGURATION_SOURCE, CONFIGURATION_CONFIG),
               "ceph-host-deployment": (MODEL_ROOT / "views/CephPlacementViews.sysml", HERE / "CephPlacementViews.views.json"),
               "combined-workload-capacity": (CONFIGURATION_SOURCE, CONFIGURATION_CONFIG),
               "deployment-reference-order": (MODEL_ROOT / "deployment/HomelabDeploymentLifecycle.sysml",
                                              HERE / "HomelabDeploymentLifecycle.views.json"),
               "foundation-bootstrap-reference": (MANAGEMENT_ROOT / "foundation/FoundationProductArchitecture.sysml",
                                                HERE / "HomelabFoundationReference.views.json"),
               "cache-full-clones": (INTAKE_SOURCE, INTAKE_CONFIG),
               "cache-host-placement": (INTAKE_SOURCE, INTAKE_CONFIG),
               "platform-baseline-lifecycle": (SHARED_PLATFORM_ROOT / "hosting/PlatformGuestTemplates.sysml", HERE / "PlatformGuestTemplates.views.json"),
               "managed-linux-template": (SHARED_PLATFORM_ROOT / "hosting/PlatformGuestTemplates.sysml", HERE / "PlatformGuestTemplates.views.json"),
               "cache-service": (INTAKE_SOURCE, INTAKE_CONFIG),
               "controlled-proxy-pair": (INTAKE_SOURCE, INTAKE_CONFIG),
               "software-intake-logical": (RENDER_SOURCE, CONFIG),
               "hsm-client-path": (TRUST_ROOT / "HomelabHsmAccess.sysml", HERE / "HomelabHsmAccess.views.json"),
               "usb-hsm-internals": (TRUST_ROOT / "HomelabUsbHsm.sysml", HERE / "HomelabUsbHsm.views.json"),
               "offline-ca-ceremony": (TRUST_ROOT / "HomelabOfflineCertificateAuthority.sysml",
                                       HERE / "HomelabOfflineCertificateAuthority.views.json"),
               "resource-access-boundaries": (SERVICE_ACCESS_ROOT / "HomelabServiceAccess.sysml",
                                              HERE / "HomelabServiceAccess.views.json"),
               "delivery-cross-tier-authority": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml", HERE / "DeliveryReferenceConfigurations.views.json"),
               "control-acknowledged-state-backing": (MODEL_ROOT / "resilience/HomelabControlWriteCoverage.sysml", HERE / "HomelabControlWriteCoverage.views.json"),
               "directory-initial-placement": (SHARED_PLATFORM_ROOT / "hosting/ProxmoxHaBehavior.sysml", HERE / "ProxmoxHaBehavior.views.json"),
               "directory-post-fence-placement": (SHARED_PLATFORM_ROOT / "hosting/ProxmoxHaBehavior.sysml", HERE / "ProxmoxHaBehavior.views.json"),
               "platform-availability-mechanisms": (MODEL_ROOT / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "availability-planned-live-migration": (MODEL_ROOT / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "availability-fenced-vm-restart": (MODEL_ROOT / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "availability-running-member-failover": (MODEL_ROOT / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "observability-pipeline-placement": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml", HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-workload-placement": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml", HERE / "ObservabilityProductArchitecture.views.json"),
               "cluster-ha-maintenance-acceptance": (SHARED_PLATFORM_ROOT / "hosting/ProxmoxHaBehavior.sysml", HERE / "ProxmoxHaBehavior.views.json"),
               "software-intake-use-case-coverage": (INTAKE_ROOT / "SoftwareIntakeUseCases.sysml", HERE / "SoftwareIntakeUseCases.views.json"),
               "runtime-service-trust": (SERVICE_ACCESS_ROOT / "HomelabRuntimeTrust.sysml",
                                         HERE / "HomelabRuntimeTrust.views.json"),
               "shared-platform-providers": (SHARED_PLATFORM_ROOT / "PlatformLogicalArchitecture.sysml",
                                              HERE / "PlatformProviderViews.views.json"),
               "platform-use-case-coverage": (SHARED_PLATFORM_ROOT / "PlatformUseCases.sysml",
                                              HERE / "PlatformUseCases.views.json"),
               "platform-obligations": (SHARED_PLATFORM_ROOT / "PlatformRequirements.sysml",
                                        HERE / "PlatformRequirements.views.json"),
               "platform-guest-provisioning": (SHARED_PLATFORM_ROOT / "PlatformFunctionalArchitecture.sysml",
                                               HERE / "PlatformFunctionalArchitecture.views.json"),
               "platform-protected-capacity": (SHARED_PLATFORM_ROOT / "PlatformFunctionalArchitecture.sysml",
                                                HERE / "PlatformFunctionalArchitecture.views.json"),
               "platform-degradation": (MODEL_ROOT / "resilience/PlatformAvailabilityScenarios.sysml",
                                         HERE / "PlatformAvailabilityScenarios.views.json"),
               "service-protection-restoration": (MODEL_ROOT / "resilience/HomelabRecoveryRequirements.sysml",
                                                   HERE / "HomelabRecoveryRequirements.views.json"),
               "platform-guest-examples": (INTAKE_SOURCE, INTAKE_CONFIG),
               "shared-platform-solution": (SHARED_PLATFORM_ROOT / "PlatformProductArchitecture.sysml",
                                             HERE / "PlatformProductArchitecture.views.json"),
               "host-maintenance-window": (MODEL_ROOT / "configurations/FourHostMaintenance.sysml",
                                           HERE / "FourHostMaintenance.views.json"),
               "delegated-provisioning": (SHARED_PLATFORM_ROOT / "PlatformLogicalArchitecture.sysml",
                                           HERE / "PlatformProviderViews.views.json"),
               "control-write-coverage": (MODEL_ROOT / "resilience/HomelabControlWriteCoverage.sysml",
                                           HERE / "HomelabControlWriteCoverage.views.json"),
               "protected-evidence-receipt": (EVIDENCE_ROOT / "HomelabTrustAndEvidenceContracts.sysml",
                                               HERE / "HomelabProtectedEvidenceReceipt.views.json"),
               "logging-and-telemetry": (MODEL_ROOT / "HomelabCapabilityArchitecture.sysml",
                                          HERE / "HomelabLoggingAndTelemetry.views.json"),
               "verified-publication-guest-realization": (INTAKE_SOURCE, INTAKE_CONFIG),
               "verified-software-publication": (INTAKE_SOURCE, INTAKE_CONFIG),
               "approved-artifact-delivery": (DELIVERY_ROOT / "HomelabArtifactSupply.sysml",
                                               HERE / "ApprovedArtifactDelivery.views.json"),
               "registry-publication-retrieval": (DELIVERY_ROOT / "HomelabArtifactSupply.sysml",
                   HERE / "ApprovedArtifactDelivery.views.json"),
               "identity-reference-deployment": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-passwordless-access": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-host-administration": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-human-enrollment": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-workstation-issuance": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-administrator-elevation": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-withdrawal": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "withdrawal-receipts": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "target-receipts": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-protected-evidence": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "identity-audited-retirement": (IDENTITY_ROOT / "IdentityProductArchitecture.sysml",
                   HERE / "IdentityProductArchitecture.views.json"),
               "private-kubernetes-api-endpoint": (KUBERNETES_ROOT / "HomelabPrivateApiEndpoint.sysml",
                   HERE / "HomelabPrivateApiEndpoint.views.json"),
               "private-api-gateway-backing": (KUBERNETES_ROOT / "HomelabPrivateApiEndpoint.sysml",
                   HERE / "HomelabPrivateApiEndpoint.views.json"),
               "published-service-reference": (PUBLIC_EDGE_ROOT / "HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "lab-application-access": (PUBLIC_EDGE_ROOT / "HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "public-certificate-distribution": (PUBLIC_EDGE_ROOT / "HomelabAccessProductArchitecture.sysml",
                   HERE / "HomelabAccessProductArchitecture.views.json"),
               "delivery-flux-authority": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-promotion-boundary": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-gitlab-runtime": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "guest-attachment-variants": (SHARED_PLATFORM_ROOT / "PlatformProductArchitecture.sysml",
                   HERE / "PlatformProductArchitecture.views.json"),
               "ceph-osd-physical-backing": (SHARED_PLATFORM_ROOT / "PlatformProductArchitecture.sysml",
                   HERE / "PlatformProductArchitecture.views.json"),
               "protected-infrastructure-runner": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-ci-execution": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-kubernetes-job-image-start": (DELIVERY_ROOT / "HomelabDeliveryReferenceBehavior.sysml",
                   HERE / "HomelabDeliveryReferenceBehavior.views.json"),
               "delivery-spinnaker-recovery": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-harbor-runtime": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "delivery-boot-image-publication": (DELIVERY_ROOT / "HomelabDeliveryReferenceConfigurations.sysml",
                   HERE / "DeliveryReferenceConfigurations.views.json"),
               "observability-signal-paths": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-reader-paths": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "log-and-trace-queries": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "observability-workload-export": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json"),
               "dedicated-observability-vms": (OPERATIONS_ROOT / "ObservabilityVmRealization.sysml",
                   HERE / "ObservabilityVmRealization.views.json"),
               "independent-monitoring-placement": (OPERATIONS_ROOT / "IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "orca-original-state-custody": (TRUST_ROOT / "HomelabOfflineCertificateAuthority.sysml",
                   HERE / "HomelabOfflineCertificateAuthority.views.json"),
               "ceremony-environment-reference": (TRUST_ROOT / "ceremony/CeremonyEnvironmentReference.sysml",
                   HERE / "CeremonyEnvironmentReference.views.json"),
               "dedicated-observability-delivery": (OPERATIONS_ROOT / "ObservabilityVmRealization.sysml",
                   HERE / "ObservabilityVmRealization.views.json"),
               "foundation-network-commissioning-path": (SHARED_PLATFORM_ROOT / "networking/FoundationNetworkCommissioning.sysml",
                   HERE / "FoundationNetworkCommissioning.views.json"),
               "foundation-network-commissioning-order": (SHARED_PLATFORM_ROOT / "networking/FoundationNetworkCommissioning.sysml",
                   HERE / "FoundationNetworkCommissioning.views.json"),
               "vmid-full-clone-cutover": (CHANGE_MANAGEMENT_ROOT / "HomelabVmidCutoverReference.sysml",
                   HERE / "HomelabVmidCutoverReference.views.json"),
               "gitlab-standalone-vm": (DELIVERY_ROOT / "GitLabStandaloneVmRealization.sysml",
                   HERE / "GitLabStandaloneVmRealization.views.json"),
               "observability-deployment-profiles": (OPERATIONS_ROOT / "ObservabilityDeploymentProfiles.sysml",
                   HERE / "ObservabilityDeploymentProfiles.views.json"),
               "independent-health-runtime": (OPERATIONS_ROOT / "IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "protected-logging-reference-path": (OPERATIONS_ROOT / "IndependentOperationsProductArchitecture.sysml",
                   HERE / "IndependentOperationsProductArchitecture.views.json"),
               "gitlab-data-filesystem-backup": (DELIVERY_ROOT / "GitLabDataBackupRealization.sysml",
                   HERE / "GitLabDataBackupRealization.views.json"),
               "keycloak-files-backup": (APPLICATIONS_ROOT / "ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "offsite-recovery-path": (MODEL_ROOT / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "keycloak-files-recovery": (APPLICATIONS_ROOT / "ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "netbox-paired-recovery": (APPLICATIONS_ROOT / "ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "authorized-recovery-path": (MODEL_ROOT / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "complete-host-loss-recovery": (MODEL_ROOT / "resilience/RecoveryAccessArchitecture.sysml",
                   HERE / "RecoveryAccessArchitecture.views.json"),
               "kubernetes-cluster-provisioning": (KUBERNETES_ROOT / "KubernetesProductArchitecture.sysml",
                   HERE / "KubernetesProductArchitecture.views.json"),
               "control-basic-platform": (KUBERNETES_ROOT / "ControlPlatformProductArchitecture.sysml",
                   HERE / "ControlPlatformProductArchitecture.views.json"),
               "control-talos-vm-realization": (KUBERNETES_ROOT / "ControlKaasTalosReference.sysml",
                   HERE / "ControlKaasTalosReference.views.json"),
               "control-application-reference": (APPLICATIONS_ROOT / "ControlApplicationsReference.sysml",
                   HERE / "ControlApplicationsReference.views.json"),
               "tier-repository-ownership": (CHANGE_MANAGEMENT_ROOT / "HomelabTierOwnership.sysml",
                                             HERE / "HomelabTierOwnership.views.json"),
               "foundation-bootstrap-guest-realization": (
                   MANAGEMENT_ROOT / "bootstrap/BootstrapProductArchitecture.sysml",
                   HERE / "BootstrapProductArchitecture.views.json"),
               "general-podman-runner-vm": (DELIVERY_ROOT / "PodmanRunnerVmRealization.sysml", HERE / "PodmanRunnerVmRealization.views.json"),
               "logging-certificate-enrollment": (TRUST_ROOT / "HomelabCertificateEnrollment.sysml", HERE / "HomelabCertificateEnrollment.views.json"),
               "delivery-argocd-scoped-application": (DELIVERY_ROOT / "ArgoCdApplicationRealization.sysml", HERE / "ArgoCdApplicationRealization.views.json"),
               "tier-guest-provisioning-inputs": (PROVISIONING_ROOT / "GuestProvisioningInputs.sysml", HERE / "GuestProvisioningInputs.views.json"),
               "lab-runtime-profiles": (APPLICATION_SERVICES_ROOT / "lab-environments/HomelabLabEnvironmentSpecification.sysml",
                   HERE / "HomelabLabEnvironmentSpecification.views.json"),
               "protected-log-producer-scope": (EVIDENCE_ROOT / "ProtectedLogProducerRealization.sysml", HERE / "ProtectedLogProducerRealization.views.json"),
               "protected-control-node-collection": (EVIDENCE_ROOT / "ProtectedLogProducerRealization.sysml", HERE / "ProtectedLogProducerRealization.views.json"),
               "network-hsm-issuer-alternative": (TRUST_ROOT / "NetworkHsmIssuerRealization.sysml", HERE / "NetworkHsmIssuerRealization.views.json"),
               "cnpg-claim-storage-and-backing": (APPLICATIONS_ROOT / "ControlServicesProductArchitecture.sysml", HERE / "ControlServicesProductArchitecture.views.json"),
               "cnpg-claim-collection-review": (APPLICATIONS_ROOT / "ControlServicesProductArchitecture.sysml", HERE / "ControlServicesProductArchitecture.views.json"),
               "services-promotion-network-dependencies": (DELIVERY_ROOT / "kubernetes/ServicesWorkloadArchitecture.sysml",
                            HERE / "ServicesWorkloadArchitecture.views.json"),
               "services-promotion-workload-ownership": (DELIVERY_ROOT / "kubernetes/ServicesWorkloadArchitecture.sysml",
                            HERE / "ServicesWorkloadArchitecture.views.json"),
               "control-netbox-network-dependencies": (APPLICATIONS_ROOT / "kubernetes/ControlWorkloadArchitecture.sysml",
                            HERE / "ControlWorkloadArchitecture.views.json"),
               "control-netbox-cache-workload": (APPLICATIONS_ROOT / "kubernetes/ControlWorkloadArchitecture.sysml",
                            HERE / "ControlWorkloadArchitecture.views.json"),
               "vault-dedicated-vm-runtime": (TRUST_ROOT / "VaultServerDeploymentProfiles.sysml", HERE / "VaultServerDeploymentProfiles.views.json"),
               "vault-transit-unseal-alternative": (TRUST_ROOT / "VaultTransitUnsealRealization.sysml", HERE / "VaultTransitUnsealRealization.views.json"),
               "windows-identity-compatibility-options": (IDENTITY_ROOT / "WindowsIdentityCompatibilityReference.sysml", HERE / "WindowsIdentityCompatibilityReference.views.json"),
               "published-tls-qualification": (SERVICE_ACCESS_ROOT / "PublishedTlsQualification.sysml", HERE / "PublishedTlsQualification.views.json"),
               "protected-logging-job-health": (OPERATIONS_ROOT / "ProtectedLoggingJobHealth.sysml", HERE / "ProtectedLoggingJobHealth.views.json"),
               **{name: (APPLICATION_SERVICES_ROOT / "lab-environments/LabWorkloadProductArchitecture.sysml",
                         HERE / "LabWorkloadProductArchitecture.views.json")
                  for name in ("lab-workload-runtime", "lab-workload-handoff")},
               "service-continuity-review": (MODEL_ROOT / "resilience/HomelabVerificationCases.sysml",
                                             HERE / "HomelabVerificationCases.views.json"),
               "protected-source-response": (OPERATIONS_ROOT / "OperationsVisibilityVerificationCases.sysml",
                                             HERE / "OperationsVisibilityVerificationCases.views.json"),
               "observability-kubernetes-diagnostic-export": (OPERATIONS_ROOT / "KubernetesDiagnosticRealization.sysml", HERE / "KubernetesDiagnosticRealization.views.json"),
               "vmid-allocation-convention": (CHANGE_MANAGEMENT_ROOT / "HomelabVmidAllocationReference.sysml", HERE / "HomelabVmidAllocationReference.views.json"),
               "software-issuer-key-custody": (TRUST_ROOT / "SoftwareIssuerKeyRealization.sysml", HERE / "SoftwareIssuerKeyRealization.views.json"),
               "observability-dedicated-vm-initial-placement": (OPERATIONS_ROOT / "ObservabilityInitialPlacementReference.sysml", HERE / "ObservabilityInitialPlacementReference.views.json"),
               "platform-recovery-cutover": (MODEL_ROOT / "resilience/PlatformRecoveryCutover.sysml", HERE / "PlatformRecoveryCutover.views.json"),
               "proxmox-host-management-ssh": (SHARED_PLATFORM_ROOT / "hosting/ProxmoxHostManagementReference.sysml", HERE / "ProxmoxHostManagementReference.views.json"),
               "linux-guest-deployment-state": (PROVISIONING_ROOT / "GuestProvisioningInputs.sysml", HERE / "GuestProvisioningInputs.views.json"),
               "local-usb-issuer": (TRUST_ROOT / "LocalUsbIssuerRealization.sysml", HERE / "LocalUsbIssuerRealization.views.json"),
               "independent-openbao-signing": (TRUST_ROOT / "OpenBaoSigningReference.sysml", HERE / "OpenBaoSigningReference.views.json"),
               "usb-provider-members-and-recovery": (TRUST_ROOT / "HomelabHsmAccess.sysml", HERE / "HomelabHsmAccess.views.json"),
               "availability-post-rejoin-placement": (MODEL_ROOT / "resilience/PlatformAvailabilityScenarios.sysml", HERE / "PlatformAvailabilityScenarios.views.json"),
               "observability-approved-side-paths": (OPERATIONS_ROOT / "ObservabilityProductArchitecture.sysml",
                   HERE / "ObservabilityProductArchitecture.views.json")}

PROJECT_SCOPED_VIEWS = {
    "system-overall",
    "shared-platform-solution",
    "host-maintenance-window",
    "combined-workload-capacity",
    "surviving-hardware",
    "ceph-host-deployment",
    "platform-reference-attachments",
    "platform-protected-capacity", "platform-degradation", "service-protection-restoration",
    "platform-use-case-coverage", "platform-obligations", "platform-guest-provisioning", "platform-guest-examples",
    "platform-baseline-lifecycle", "managed-linux-template", "controlled-proxy-pair", "cache-full-clones", "cache-guest-realization", "cache-host-placement",
    "private-api-gateway-backing",
    "proxmox-direct-ceph-fabric",
    "cryptographic-trust-solution", "trust-issuer-handoff", "infrastructure-issuer-realization",
    "certificate-lifecycle", "issuer-receipt", "protected-logging-solution", "observability-solution",
    "infrastructure-issuer-routine-public-objects",
    "original-infrastructure-issuer-recovery",
    "delivery-kubernetes-job-image-start",
    "complete-host-loss-recovery",
    "software-intake-use-case-coverage",
    "intake-continuity",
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
    "protected-source-response",
    "lab-workload-runtime",
    "lab-workload-handoff",
    "service-continuity-review",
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
    "protected-logging-producer",
    "protected-logging-sensitive",
    "identity-guest-realization",
    "identity-passwordless-access",
    "identity-host-administration",
    "identity-human-enrollment",
    "identity-workstation-issuance",
    "identity-administrator-elevation",
    "identity-withdrawal",
    "withdrawal-receipts",
    "target-receipts",
    "identity-protected-evidence",
    "identity-audited-retirement",
    "vault-audit-delivery-and-acceptance",
    "secret-access-and-recovery-context",
    "vault-persistence-and-placement",
    "infrastructure-issuer-obligations",
    "software-intake-logical", "boot-integrity-key-protection", "cache-service",
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def normalized(path):
    # Git CRLF conversion must not change semantic-source or export fingerprints.
    return path.read_text(encoding="utf-8-sig").replace("\r\n", "\n").encode("utf-8")


def encoded(value):
    return (json.dumps(value, indent=2, ensure_ascii=False) + "\n").encode("utf-8")


def native_sources():
    return sorted([*MODEL_ROOT.rglob("*.sysml"), *MODEL_ROOT.rglob("*.kerml")],
                  key=lambda p: p.relative_to(MODEL_ROOT).as_posix())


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
            target = native_root / source.relative_to(MODEL_ROOT)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
        seconds = native_timeout(600)
        result = subprocess.run(
            [binary, "lint", "-project-dir", str(native_root), *options, "-timeout", f"{seconds // 60}m",
             "-report", str(report)], cwd=native_root, capture_output=True, text=True, timeout=seconds + 60,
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
            # A working-tree move is reported as a deletion until it is staged.
            # Include only the exact successor of a tracked guide or asset.
            successor = re.sub(r"^docs/[0-9]{2}-", "docs/", relative)
            if successor != relative:
                moved = ROOT / successor
                if (moved.is_file() and not moved.is_symlink()
                        and moved.resolve().is_relative_to(ROOT / "docs")):
                    files[successor] = moved.read_bytes()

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


# Each fixture owns its scenarios and returns a bit mask. Evaluate the exact masks in
# one model load. One bit per suite in the outer result keeps failures attributable.
NATIVE_PROBES = {
    "auditContinuityAssessment": (
        "AuditContinuityProbe", 27,
        "Required route refusals, voter loss, recovery and bypass checks. No independent site evidence.",
    ),
    "targetReceiptAssessment": (
        "TargetReceiptProbe", 20,
        "One-use target release and observed session closure. No PAM, command execution or live termination verdict.",
    ),
    "withdrawalReceiptAssessment": (
        "WithdrawalReceiptProbe", 23,
        "Realm and workstation originals, continued denial and proof. No deployed withdrawal verdict.",
    ),
    "issuerReceiptAssessment": (
        "IssuerReceiptProbe", 28,
        "Issuer commit, independent receipt, release and continuing revocation. No deployed CA verdict.",
    ),
    "sensitiveOperationAssessment": (
        "SensitiveOperationProbe", 31,
        "Trust and Identity operation selections, complete owner routes and receipt decisions. No vendor or site qualification.",
    ),
    "independentReceiptAssessment": (
        "IndependentReceiptProbe", 31,
        "Synthetic quorum, durable intake, replay, independent state evidence and response gates. Site qualification remains open.",
    ),
    "protectedEventAssessment": (
        "ProtectedEventProbe", 20,
        "Synthetic owner outcomes, event coverage and protected originals. No live journal, issuer or receiver was exercised.",
    ),
    "trustChainAssessment": (
        "InfrastructureTrustChainProbe", 29,
        "Synthetic activation, public chain, replacement, expiry and revocation checks. No issuer or site was exercised.",
    ),
    "bootProtectionAssessment": (
        "BootProtectionProbe", 18,
        "Native boot, enrolled unlock and original recovery on synthetic identities and findings.",
    ),
    "cephHostMediaAssessment": (
        "CephHostMediaProbe", 4,
        "Synthetic extent and media occurrences test host membership, shared backing and foreign-device refusal.",
    ),
    "proxmoxHaAssessment": (
        "ProxmoxHaBoundaryProbe", 26,
        "Synthetic guest restart, retry exhaustion and maintenance gates. Site HA and write recovery remain unqualified.",
    ),
    "controlAuditReceiptAssessment": (
        "ControlAuditReceiptProbe", 9,
        "Synthetic Control acknowledgment predicate with absent, untrusted or mismatched receipt and undurable state cases.",
    ),
    "vaultTransitStartupAssessment": (
        "VaultTransitStartupProbe", 12,
        "Synthetic Vault Transit startup admission and matching successful result. Provider commissioning remains planned.",
    ),
    "vmidAllocationFormatAssessment": (
        "VmidAllocationFormatProbe", 14,
        "Synthetic guest and template format cases. Site reservation and existing identity are separately reviewed.",
    ),
    "softwareIssuerIdentityAssessment": (
        "SoftwareIssuerIdentityProbe", 7,
        "Synthetic public token identity comparisons. Issuer custody and recovery need separate evidence.",
    ),
    "intakeContinuityAssessment": (
        "IntakeContinuityProbe", 16,
        "Synthetic lower-tier dependency and retained software checks. Site operation and restoration remain open.",
    ),
    "availabilityAssessment": (
        "AvailabilityProbe", 31,
        "VM group separation, independent quorum, cache populations, single-loss margins and synthetic SLA outcomes. Site protection remains unverified.",
    ),
    "storageQualificationAssessment": (
        "StorageQualificationProbe", 27,
        "Space, immediate replica floors, manager placement and rebuild at first return or while down. No site verdict.",
    ),
    "hardwareInventoryAssessment": (
        "HardwareInventoryProbe", 23,
        "Host CPU, RAM, bond members, MTU, management route and Corosync single-bond loss criteria. Site evidence remains open.",
    ),
    "hardwareSizingAssessment": (
        "HardwareSizingProbe", 30,
        "VM totals, surviving hosts, RAM floor, peak and capped CPU sharing, Ceph copies, manager placement and renewal evidence. No site verdict.",
    ),
    "combinedCapacityAssessment": (
        "CombinedCapacityProbe", 26,
        "Topology, per-case drain and loss counts, net budgets, voting and admission. Site capacity requires complete plan and inventory evidence.",
    ),
    "hostMaintenanceAssessment": (
        "HostMaintenanceProbe", 20,
        "Four-host minimum, interrupted drain, recovered membership and renewed authority. Site quorum and admission remain open.",
    ),
    "vmPairSpreadAssessment": (
        "VmPairSpreadProbe", 10,
        "Synthetic equal-slot load and peer separation. Joint restart feasibility requires the placement check.",
    ),
    "protectedCapacityAssessment": (
        "ProtectedCapacityProbe", 31,
        "Selected loss scopes, admission, safe repair and fresh qualification. No site health inferred.",
    ),
    "restorationMilestoneAssessment": (
        "RestorationMilestoneProbe", 31,
        "Independent synthetic deadlines, incomplete evidence and retained misses. Site SLA targets remain open.",
    ),
    "foundationHandoffAssessment": (
        "FoundationHandoffProbe", 31,
        "Both execution hosts and routes, current approval, guest restore and new or retained state custody. No site verdict.",
    ),
    "trustLoggingAssessment": (
        "TrustLoggingProbe", 30,
        "Enrollment, classified completion, producer identity, early evidence continuity and release decisions. No site evidence.",
    ),
    "logProducerAssessment": (
        "ProtectedLogProducerProbe", 16,
        "Selected streams, source coverage, interruption and recovery using synthetic findings. No site verdict.",
    ),
    "operationsVisibilityAssessment": (
        "OperationsVisibilityProbe", 26,
        "Source and detector silence, independent notification, scoped workload visibility and observability paths. No site verdict.",
    ),
    "identityAccessAssessment": (
        "IdentityAccessProbe", 31,
        "Scoped human access, passwordless proof, withdrawal and independent recovery. No site entitlement observed.",
    ),
    "hostAdministrationAssessment": (
        "HostAdministrationProbe", 31,
        "Entry, administrator pairing, privilege, commissioning and credential recovery predicates. No host exercised.",
    ),
    "administratorElevationAssessment": (
        "AdministratorElevationProbe", 24,
        "Paired account, one-use approval, protected session and exact diagnostic arguments. No live elevation.",
    ),
    "identityWithdrawalAssessment": (
        "IdentityWithdrawalProbe", 30,
        "Owner coverage, selective withdrawal, active session closure and separate restoration clocks. No site verdict.",
    ),
    "workstationIssuanceAssessment": (
        "WorkstationIssuanceProbe", 30,
        "Supervised workstation binding, current user and device proof, route, one-use and certificate bounds. No site evidence.",
    ),
    "humanEnrollmentAssessment": (
        "HumanEnrollmentProbe", 22,
        "Local and browser registration, primary and spare qualification, identity correlation and refusal. No real key used.",
    ),
    "secretLifecycleAssessment": (
        "SecretLifecycleProbe", 16,
        "Consumer scope, replacement, retirement and recovery decisions. No secret values or live changes.",
    ),
    "workloadExecutionAssessment": (
        "WorkloadExecutionProbe", 12,
        "Converged Deployment, owner chain, node and Service target evidence. No live cluster inspected.",
    ),
    "deliveryHandoffAssessment": (
        "DeliveryHandoffProbe", 16,
        "Selected revision, writer, target, private application and recovery. No site release authorized.",
    ),
    "serviceRouteAssessment": (
        "ServiceRouteProbe", 16,
        "Client resolution, policy, peer and backend outcomes. Actual routes remain unverified.",
    ),
    "persistenceRecoveryAssessment": (
        "PersistenceRecoveryProbe", 16,
        "File endpoint or WAL coverage, data age, identity, compatibility and independent access. No restore executed.",
    ),
    "applicationServiceAssessment": (
        "ApplicationServiceProbe", 16,
        "Service-specific behavior and refusal. No installed application qualified.",
    ),
    "serviceLifecycleAssessment": (
        "ServiceLifecycleProbe", 16,
        "Lower-tier dependency and continuity review. No installation or SLA acceptance.",
    ),
    "platformLifecycleAssessment": (
        "PlatformLifecycleProbe", 24,
        "Synthetic publication, supersession, delegated scope and apply checks. No site authority or runtime findings.",
    ),
    "platformGuestHandoffAssessment": (
        "PlatformGuestHandoffProbe", 21,
        "Creation, evidence scope and release decisions for template guests. Actual readback and enforcement remain open.",
    ),
}


def assess_native_probes(args, standards, source_bytes):
    adapter = Path(args.adapter).resolve()
    if sha(adapter.read_bytes()) != standards["adapterSHA256"]:
        raise RuntimeError("Probe evaluator differs from the native adapter pin")
    home = Path(args.toolchain).resolve()
    files = {path.relative_to(MODEL_ROOT).as_posix(): data.decode("utf-8") for path, data in source_bytes.items()}
    terms, assessments = [], {}
    for key, (name, cases, scope) in NATIVE_PROBES.items():
        fixture = ROOT / "tests/fixtures" / f"{name}.sysml"
        probe = normalized(fixture)
        if fixture.name in files:
            raise RuntimeError(f"Native fixture shadows a model file: {fixture.name}")
        files[fixture.name] = probe.decode("utf-8")
        if not 1 <= cases <= 31:
            raise RuntimeError(f"Native fixture {name} needs a positive case mask within 31 bits")
        terms.append(f"{name}::Prove() == {(1 << cases) - 1}")
        assessments[key] = {"status": "passed", "fixtureSHA256": sha(probe), "casesChecked": cases, "scope": scope}
    suite = "PublicationProbes"
    if f"{suite}.sysml" in files:
        raise RuntimeError("Reserved native probe package name")
    # The pinned pilot accepts signed 32-bit integer literals. Keep each fixture's
    # exact case mask but report the first failing suite without a second bit mask.
    result_expression = "0"
    for ordinal, match in reversed(list(enumerate(terms, start=1))):
        result_expression = f"(if {match} ? {result_expression} else {ordinal})"
    files[f"{suite}.sysml"] = (f"package {suite} {{ calc def Prove {{ return firstFailure : ScalarValues::Integer = "
                               + result_expression + "; } }")
    request = {"files": files, "calculation": {"file": f"{suite}.sysml",
               "name": f"{suite}::Prove", "arguments": []}}
    try:
        result = subprocess.run(["java", "-Xmx1g", "-Dfile.encoding=UTF-8", "-Djdk.serialFilter=!*",
                                 "-cp", str(home / "kernel.jar"), str(adapter), str(home / "sysml.library")],
                                cwd=ROOT, input=json.dumps(request), capture_output=True, text=True,
                                timeout=native_timeout(600))
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(f"Native probes exceeded {error.timeout} seconds") from error
    report = WORK / f"{suite}.json"
    report.write_text(result.stdout, encoding="utf-8")
    report.with_suffix(".log").write_text(result.stderr, encoding="utf-8")
    if result.returncode:
        raise RuntimeError(f"Native probe evaluation failed: {report}")
    observed = json.loads(result.stdout)
    value = observed.get("value")
    if (type(value) is not int or observed.get("diagnostics") or observed.get("evaluationError")
            or observed.get("filesChecked") != len(files) or sha(adapter.read_bytes()) != standards["adapterSHA256"]):
        raise RuntimeError(f"Native probe evaluation incomplete: {report}")
    if not 0 <= value <= len(terms):
        raise RuntimeError(f"Invalid native probe result {value}: {report}")
    if value:
        failed = list(NATIVE_PROBES.values())[value - 1][0]
        raise RuntimeError(f"First failed native probe {failed}: {report}")
    return assessments


NETWORK_PLAN = "HL-PRODUCT-NETWORK-PLAN"
NETWORK_ZONES = {f"HL-NET-ZONE-{name}" for name in ("DMZ", "SERVICES", "CONTROL", "FABRIC")}
CACHE_PAIR = "HL-PRODUCT-CACHE-EXAMPLE"
CACHE_SERVICE = "HL-CACHE-SERVICE"
CACHE_GUESTS = {f"HL-PRODUCT-CACHE-{n}" for n in (1, 2)}
CACHE_DEFINITION = "HL-CACHE-GUEST"
CACHE_OS = "HL-CACHE-OS"
CACHE_NETWORK = "HL-CACHE-EXTERNAL-EDGE"
CACHE_VIP = "HL-PRODUCT-CACHE-LISTENER"
SDN_PROFILE = "HL-PROXMOX-REFERENCE-SDN-GROUPS"
SDN_ZONES = {f"HL-PROXMOX-REFERENCE-SDN-{name}" for name in ("DMZ", "SERVICES", "CONTROL")}
GATEWAY = "HL-NET-COMMISSIONING-GATEWAY"
SWITCHED_HOST = "HL-UNDERLAY-SWITCHED-DUAL-TYPE"
HOST_LINKS = {
    "BOND0": ("FABRIC-NICS", "BOND0-SETTINGS"),
    "BOND1": ("STORAGE-NICS", "BOND1-SETTINGS"),
    "BRIDGE0": ("BRIDGE0-SETTINGS", "MGMT-VLAN", "QUORUM-VLAN"),
    "BRIDGE1": ("BRIDGE1-SETTINGS", "COROSYNC-SECONDARY", "CEPH-PUBLIC-VLAN", "CEPH-CLUSTER-VLAN"),
}
LAB_CLUSTER = "HL-LAB-WORKLOAD-CLUSTER"
LAB_NAMESPACE = "HL-LAB-WORKLOAD-NAMESPACE"
ISSUER_CHILDREN = {
    "VM": ("OS", "NIC", "CHANNEL", "INIT", "BOOT-DISK", "DATA-DISK", "VTPM", "TPM-STATE"),
    "OS": ("QEMU-AGENT", "OPENXPKI", "DATABASE", "PUBLICATION", "MOUNT", "DB-MOUNT"),
}
ISSUER_PREFIX = "HL-ISSUER-PRODUCT-"
ISSUER_RECEIPT_CHILDREN = {
    ISSUER_PREFIX + "OS": (ISSUER_PREFIX + "OPENXPKI", ISSUER_PREFIX + "DATABASE", "HL-CA-SERVICE"),
    ISSUER_PREFIX + "OPENXPKI": ("HL-CA-WRITER", "HL-CA-GATE"),
    ISSUER_PREFIX + "DATABASE": ("HL-CA-OWNER", "HL-CA-OUTBOX", "HL-CA-ESCROW"),
}
PRODUCER_CHILDREN = {
    ISSUER_PREFIX + "VM": ("OS",),
    ISSUER_PREFIX + "OS": ("OPENXPKI", "JOURNAL", "SENDER"),
    ISSUER_PREFIX + "OPENXPKI": ("AUDIT",),
    ISSUER_PREFIX + "SENDER": ("OS-STREAM", "AUDIT-STREAM"),
    "HL-OPS-LOG-VM": ("OS", "RECORDS-DISK"),
    "HL-OPS-LOG-OS": ("SYSLOG-NG",),
}
RECEIPT_CHILDREN = {
    "HL-PW-APPROVAL": ("RETIRE",),
    "HL-RC-RETIRE": ("REGISTRY", "CLIENT", "RESULT"),
    "HL-RC-REGISTRY": ("STATE", "OUTBOX"),
    "HL-RC-CLIENT": ("TRUST",),
    "HL-RC-AUTHORITY": ("NODE-1", "NODE-2", "NODE-3"),
    "HL-RC-NODE-1": ("OS", "DISK"),
    "HL-RC-OS": ("GATEWAY", "VOTER"),
}
ACCESS_REFERENCES = {"HL-PW-ISSUE-CAPTURE", "HL-PW-ADMIN-CAPTURE", "HL-PW-REVIEW-CAPTURE"}
ACCESS_CHILDREN = {
    "target-receipts": {
        "T0": ("OS",),
        "OS": ("SU", "SUDO", "GATE", "SESSION", "CLOSURE", "LOGIND", "TARGET-CLIENT"),
        "SESSION": ("TARGET-OUTBOX",),
    },
    "withdrawal-receipts": {
        "DESKTOP": ("PAM", "MAP-CLIENT"),
        "PAM": ("MAP",),
        "MAP": ("MAP-STATE",),
        "WITHDRAW": ("REALM-CHECK", "REALM-CLIENT"),
        "IDP": ("IDP-CLOSE",),
    },
    "identity-protected-evidence": {
        "CLIENT": ("DESKTOP",),
        "DESKTOP": ("PAM", "LOCAL-CAPTURE"),
        "BROKER": ("ISSUE", "APPROVAL", "ISSUE-CAPTURE", "ADMIN-CAPTURE"),
        "WITHDRAW": ("REALM-CHECK", "REVIEW-CAPTURE"),
        "T0": ("OS",),
        "OS": ("GATE", "LOGIND", "TARGET-CAPTURE"),
        "IDP": ("WEB-FLOW", "IDP-CLOSE", "REALM-EVENTS"),
    },
    "identity-withdrawal": {
        "CLIENT": ("DESKTOP",),
        "DESKTOP": ("PAM",),
        "PAM": ("MAP",),
        "WITHDRAW": ("PLAN", "EVIDENCE"),
        "T0": ("OS",),
        "OS": ("LOGIND", "SESSION"),
        "BROKER": ("ISSUE", "APPROVAL"),
        "IDP": ("IDP-CLOSE",),
    },
    "identity-administrator-elevation": {
        "T0": ("OS",),
        "OS": ("SSHD", "SU", "SUDO", "SHELL", "GATE", "SESSION"),
        "BROKER": ("APPROVAL", "GRANT"),
        "KEY": ("ADMIN",),
    },
    "identity-workstation-issuance": {
        "CLIENT": ("DEVICE", "DESKTOP", "TPM"),
        "DESKTOP": ("REQUESTER", "AGENT", "SSH"),
        "BROKER": ("ISSUE", "CERT", "GRANT"),
        "CERT": ("SIGN",),
        "GRANT": ("STATE",),
    },
    "identity-human-enrollment": {
        "KEY": ("LOCAL", "USER"),
        "SPARE": ("SPARE-LOCAL", "SPARE-USER"),
        "CLIENT": ("DESKTOP",),
        "DESKTOP": ("PAM",),
        "PAM": ("MAP", "AUTH", "LOGIN-STACK", "UNLOCK-STACK"),
        "IDP": ("WEB-REG", "WEB-FLOW", "WEB-CLIENT", "WEB-POLICY"),
    },
    "identity-passwordless-access": {
        "KEY": ("LOCAL", "USER", "ADMIN"),
        "CLIENT": ("DEVICE", "DESKTOP"),
        "DESKTOP": ("PAM", "BROWSER", "SSH"),
        "DIRECTORY": ("ACCOUNTS",),
        "ACCOUNTS": ("UID", "ADM"),
        "BROKER": ("CERT", "APPROVAL", "GRANT"),
    },
    "identity-host-administration": {
        "T0": ("OS",),
        "OS": ("SSHD", "SU", "SUDO", "SHELL"),
    },
}
PART_OWNERS = {LAB_CLUSTER, LAB_NAMESPACE, NETWORK_PLAN, *NETWORK_ZONES, CACHE_SERVICE, CACHE_PAIR, CACHE_DEFINITION, CACHE_OS,
               *PRODUCER_CHILDREN, *RECEIPT_CHILDREN, *ISSUER_RECEIPT_CHILDREN,
               "HL-OP-ACCESS", "HL-OP-ISSUER",
               "HL-IDENTITY-REFERENCE-DB",
               *("HL-PW-" + key for group in ACCESS_CHILDREN.values() for key in group),
               ISSUER_PREFIX + "REFERENCE", *(ISSUER_PREFIX + key for key in ISSUER_CHILDREN),
               "HL-MAINT-RUNTIMES", "HL-MAINT-SERVERS", "HL-MAINT-STORAGE",
               "HL-PROXMOX-RUNTIME-TYPE", "HL-CEPH-HOST-SERVICES-TYPE",
               CACHE_NETWORK, "HL-CACHE-EDGE-VNET",
               "HL-MANAGED-LINUX-TEMPLATE", "HL-MANAGED-LINUX-OS", "HL-MANAGED-LINUX-VM",
               SDN_PROFILE, *SDN_ZONES, GATEWAY, SWITCHED_HOST, *("HL-UNDERLAY-" + k for k in HOST_LINKS)}


def assess_containment(parts, views, placement):
    """Compare native composition with selected nesting before checking the rendered SVG."""
    def require_owner(child, parent, *, composite=True):
        fact = parts.get(child, {})
        if fact.get("owner") != parent or fact.get("composite") is not composite:
            kind = "composite part" if composite else "part reference"
            raise RuntimeError(f"Expected native {kind} {child} directly under {parent}, got {fact}")

    selected = {view["id"]: view for view in views}

    def check_view(name, children):
        nodes = {node["element"]: node.get("parent") for node in selected[name]["nodes"]}
        for child in children:
            parent = parts[child]["owner"]
            if parent not in nodes or nodes.get(child) != parent:
                raise RuntimeError(f"{name} must show {child} inside its native owner {parent}")

    require_owner(ISSUER_PREFIX + "VM", ISSUER_PREFIX + "REFERENCE")
    for owner, children in ISSUER_CHILDREN.items():
        nested = {ISSUER_PREFIX + child for child in children}
        for child in nested:
            require_owner(child, ISSUER_PREFIX + owner)
        check_view("infrastructure-issuer-realization", nested)

    for owner, children in ISSUER_RECEIPT_CHILDREN.items():
        for child in children:
            require_owner(child, owner)
        check_view("issuer-receipt", children)
    require_owner("HL-CA-RECEIVER", ISSUER_PREFIX + "REFERENCE", composite=False)
    require_owner("HL-WD-REALM-OUTBOX", "HL-IDENTITY-REFERENCE-DB")
    check_view("withdrawal-receipts", {"HL-WD-REALM-OUTBOX"})
    # All Identity clients must consume the same independent authority.
    for name, clients in (("withdrawal-receipts", {"HL-PW-REALM-CLIENT", "HL-PW-MAP-CLIENT"}),
                          ("target-receipts", {"HL-PW-TARGET-CLIENT"}),
                          ("identity-audited-retirement", {"HL-RC-CLIENT"})):
        if {edge["from"] for edge in selected[name]["edges"] if edge["to"] == "HL-RC-AUTHORITY"} != clients:
            raise RuntimeError(f"{name} must use the shared receipt authority for each selected client")

    for owner, children in PRODUCER_CHILDREN.items():
        prefix = ISSUER_PREFIX if owner.startswith(ISSUER_PREFIX) else "HL-OPS-LOG-"
        nested = {prefix + child for child in children}
        for child in nested:
            require_owner(child, owner)
        check_view("protected-logging-producer", nested)

    for owner, children in RECEIPT_CHILDREN.items():
        nested = {"HL-RC-" + child for child in children}
        for child in nested:
            require_owner(child, owner)
        check_view("identity-audited-retirement", nested)

    for view, group in ACCESS_CHILDREN.items():
        for owner, children in group.items():
            nested = {"HL-PW-" + child for child in children}
            for child in nested:
                require_owner(child, "HL-PW-" + owner, composite=child not in ACCESS_REFERENCES)
            check_view(view, nested)

    for link, children in HOST_LINKS.items():
        parent = "HL-UNDERLAY-" + link
        require_owner(parent, SWITCHED_HOST)
        nested = {"HL-UNDERLAY-" + child for child in children}
        for child in nested:
            require_owner(child, parent)
        check_view("proxmox-dual-network-underlay", nested)

    require_owner(LAB_NAMESPACE, LAB_CLUSTER)
    lab_objects = {f"HL-LAB-WORKLOAD-{role}" for role in (
        "ACCOUNT", "READER", "ROLE", "TLS", "INGRESS", "SERVICE", "DEPLOYMENT", "REVISIONS", "PODS")}
    for child in lab_objects:
        require_owner(child, LAB_NAMESPACE)
    check_view("lab-workload-runtime", lab_objects | {LAB_NAMESPACE})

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

    require_owner("HL-CACHE-MEMBERS", CACHE_SERVICE)
    # Each deployment refers to a network, and each service refers to its endpoint.
    for role, owner in (("HL-CACHE-SHARED-VIP", CACHE_SERVICE), (CACHE_NETWORK, CACHE_PAIR),
                        ("HL-CACHE-VNET", "HL-CACHE-EDGE-VNET")):
        fact = parts.get(role, {})
        if fact.get("owner") != owner or fact.get("composite") is not False:
            raise RuntimeError(f"Expected native reference {role} under {owner}, got {fact}")
    check_view("cache-service", {"HL-CACHE-MEMBERS", "HL-CACHE-SHARED-VIP"})
    require_owner(CACHE_VIP, CACHE_NETWORK)
    check_view("controlled-proxy-pair", {CACHE_VIP})
    devices = {CACHE_OS, "HL-CACHE-NIC", "HL-CACHE-BOOT-DISK", "HL-CACHE-DATA-DISK",
               "HL-CACHE-INIT", "HL-CACHE-TPM", "HL-CACHE-TPM-STATE"}
    services = {"HL-CACHE-SQUID", "HL-CACHE-KEEPALIVED"}
    for device in devices:
        require_owner(device, CACHE_DEFINITION)
    for service in services:
        require_owner(service, CACHE_OS)
    managed = {
        "HL-MANAGED-LINUX-SOURCE-DISK": "HL-MANAGED-LINUX-TEMPLATE",
        "HL-MANAGED-LINUX-AGENT": "HL-MANAGED-LINUX-OS",
        "HL-MANAGED-LINUX-GUEST-OS": "HL-MANAGED-LINUX-VM",
        "HL-MANAGED-LINUX-CHANNEL": "HL-MANAGED-LINUX-VM",
    }
    for child, parent in managed.items():
        require_owner(child, parent)
    check_view("managed-linux-template", managed)
    check_view("cache-guest-realization", devices | services | {"HL-MANAGED-LINUX-SOURCE-DISK"})

    # The AST inspection checks that each selected VM inherits the very same features.
    # SkyView paths identify their distinct occurrences, including the OS inside each VM.
    def check_occurrences(name, anchor, *paths):
        nodes = {item["element"]: item.get("parent") for item in selected[name]["nodes"]}
        for path in paths:
            key = f"occurrence:{anchor}#{path}"
            parent = key.rsplit("/", 1)[0] if "/" in path else anchor
            if parent not in nodes or nodes.get(key) != parent:
                raise RuntimeError(f"{name} must show {key} inside its native owner {parent}")

    # Read the selected runtime names and physical allocations from the inspected
    # model. Site names are supplied separately and never inferred from the view.
    solution = "shared-platform-solution"
    check_occurrences(solution, "HL-SYSTEM", "Shared%20platform/Control", "Shared%20platform/Hosting",
                      "Shared%20platform/Guest%20network", "Shared%20platform/Guest%20storage",
                      "Shared%20platform/Guest%20storage/local", "Shared%20platform/Guest%20storage/replicated",
                      "Hardware/Storage%20devices", "Hardware/Network%20equipment")
    check_occurrences(solution, "HL-MAINT-RUNTIMES", "protectedGroups", "Guest%20attachment",
                      "Local%20guest%20disks")
    storage = placement["vmDiskBacking"]
    for view, key, label in (
            (solution, "HL-PROXMOX-SHARED-STORE", f'Default VM class · {storage["className"]}'),
            (solution, "HL-PROXMOX-SHARED-STORE", f'Proxmox ID · {storage["datastoreId"]}'),
            (solution, "occurrence:HL-MAINT-RUNTIMES#Local%20guest%20disks", f'Local ID · {storage["localDatastoreId"]}'),
            ("control-talos-vm-realization", "HL-TALOS-VM-DATASTORE", f'Proxmox ID · {storage["datastoreId"]}'),
            ("managed-linux-template", "HL-TEMPLATE-IMAGE-STORE", f'{storage["importDatastoreId"]}:import/<file>')):
        if not any(row["text"] == label for node in selected[view]["nodes"]
                   if node["element"] == key for row in node.get("labels", ())):
            raise RuntimeError(f"{view} differs from the selected VM disk backing")
    require_owner("HL-PROXMOX-CEPH", "HL-PROXMOX-RUNTIME-TYPE")
    for role in ("MON", "MGR", "OSD-COLLECTION", "DATA-TIER"):
        require_owner("HL-CEPH-HOST-" + role, "HL-CEPH-HOST-SERVICES-TYPE")

    deployment = "ceph-host-deployment"
    diagram = {node["element"]: node for node in selected[deployment]["nodes"]}
    expected = set()
    for node, server in placement["maintenanceRuntimePhysicalHosts"].items():
        name = node.rsplit("::", 1)[-1]
        source = "HL-MAINT-RUNTIME-" + name.removeprefix("pve")
        target = "HL-MAINT-SERVER-" + server.rsplit("::", 1)[-1].removeprefix("server")
        require_owner(source, "HL-MAINT-RUNTIMES")
        require_owner(target, "HL-MAINT-SERVERS")
        for view in (solution, "host-maintenance-window"):
            check_view(view, (source, target))
        expected.add((source, target))
        role = placement["productCephHosts"][name]
        anchor = role["anchor"]
        check_occurrences(deployment, anchor, "ceph", "ceph/monitors", "ceph/objectStorageDaemons",
                          "ceph/dataTier", *(["ceph/managers"] if role["managerEnabled"] else []))
        key = f"occurrence:{anchor}#ceph"
        if (key + "/managers" in diagram) != role["managerEnabled"]:
            raise RuntimeError(f"Incorrect Ceph manager selection on {name}")
        for suffix, label in (("", "managerEnabled = " + str(role["managerEnabled"]).lower()),
                              ("/monitors", f'{role["monitors"]} MON'),
                              ("/objectStorageDaemons", f'{role["osds"]} OSDs')):
            if not any(label in row["text"] for row in diagram[key + suffix].get("labels", ())):
                raise RuntimeError(f"Stale Ceph deployment count or manager state on {name}")
    for view in (solution, "host-maintenance-window"):
        shown = {(edge["from"], edge["to"]) for edge in selected[view]["edges"]
                 if edge["element"].startswith("HL-MAINT-PLACE-")}
        if not expected or shown != expected:
            raise RuntimeError(f"{view} differs from the native runtime-to-server allocations")

    image = "Approved%20boot%20image"
    content = image + "/Linux%20OS%20contents"
    check_occurrences("cache-full-clones", "HL-CACHE-TEMPLATE", image, content,
                      content + "/QEMU%20guest-agent%20package", "Template%20scsi0",
                      "Initial%20NIC%20and%20CloudInit%20defaults")
    check_occurrences("cache-guest-realization", CACHE_OS, "QEMU%20guest%20agent")
    check_occurrences("verified-publication-guest-realization", "HL-VERIFIED-PUBLICATION-LINUX",
                      "QEMU%20guest%20agent")
    check_occurrences("verified-publication-guest-realization", "HL-VERIFIED-PUBLICATION-TEMPLATE",
                      "Template%20scsi0")
    for guest in CACHE_GUESTS:
        require_owner(guest, CACHE_PAIR)
        check_occurrences("controlled-proxy-pair", guest, "Linux%20guest%20OS", "Linux%20guest%20OS/Squid",
                          "Linux%20guest%20OS/keepalived", "VirtIO%20NIC", "scsi1", "scsi1/Cached%20content")
        check_occurrences("cache-full-clones", guest, "scsi0%20%C2%B7%20OS%20disk", "scsi1", "VirtIO%20NIC",
                          "CloudInit%20drive", "Fresh%20vTPM%202.0", "vTPM%20state")
    return {"status": "passed", "cacheGuests": len(CACHE_GUESTS), "networkZones": len(NETWORK_ZONES),
            "networks": len(networks), "sdnZones": len(SDN_ZONES), "vnets": len(vnets),
            "scope": "Template, guest, gateway, network, SDN, switched bonds and bridges, issuer VM devices and OS services, log sources, senders and receiver, passwordless credentials, accounts, client, broker and target controls, plus selected platform and guest view nesting"}


def publish(args):
    if sys.platform != "linux":
        raise RuntimeError("Run this workflow in Linux (the existing AlmaLinux WSL environment)")
    if not args.skyview:
        raise RuntimeError("Set SKYVIEW_BIN or pass --skyview with the pinned Linux executable")
    WORK.mkdir(parents=True, exist_ok=True)
    lock = json.loads(LOCK.read_text(encoding="utf-8"))
    dependency_hashes = verify_dependency_sources()
    sources = native_sources()
    if not sources or not (MODEL_ROOT / "HomelabProject.sysml").is_file():
        raise RuntimeError("Expected the native HomelabProject.sysml entry point and project sources")
    source_bytes = {p: normalized(p) for p in sources}
    source_snapshot = {p.relative_to(ROOT).as_posix(): sha(data) for p, data in source_bytes.items()}
    layouts = tuple(dict.fromkeys(layout for _, layout in VIEW_INPUTS.values()))
    presentation_paths = (*layouts, LOCK, Path(__file__),
                          HERE / "check_configurations.py", HERE / "selected_configurations.py",
                          HERE / "InspectConfiguration.java",
                          *(ROOT / "tests/fixtures" / f"{name}.sysml"
                            for name, _, _ in NATIVE_PROBES.values()))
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
    if configuration_assessment["placementConsistency"]["cacheMemberIds"] != sorted(CACHE_GUESTS):
        raise RuntimeError("Selected cache membership differs from the named deployment view")
    probe_assessments = assess_native_probes(args, standards, source_bytes)
    if source_snapshot != {p.relative_to(ROOT).as_posix(): sha(normalized(p)) for p in native_sources()}:
        raise RuntimeError("Native sources changed during configuration assessment; rerun")
    bundle_files = bundle_inputs(source_bytes)
    # Each saved view selects declarations in its owning source. The placement context
    # binds typed references to existing occurrences; it is not another operational model.
    views = [view for layout in layouts for view in json.loads(layout.read_text(encoding="utf-8"))["views"]]
    if len(views) != len(NAMES) or {v["id"] for v in views} != set(NAMES) or set(NAMES) != set(VIEW_INPUTS):
        raise RuntimeError("Saved view IDs do not match the publication registry")
    containment = assess_containment(configuration_assessment.pop("ownedParts", {}), views,
                                     configuration_assessment["placementConsistency"])
    operations = configuration_assessment.pop("sensitiveOperations")
    coverage = next(v for v in views if v["id"] == "protected-logging-sensitive")
    shown = {n["element"]: n.get("parent") for n in coverage["nodes"]
             if n.get("parent") in ("HL-OP-ACCESS", "HL-OP-ISSUER")}
    if (shown != {key: op["owner"] for key, op in operations.items()}
            or len({op["kind"] for op in operations.values()}) != len(operations)):
        raise RuntimeError("Sensitive operation selection, owner or unique kind differs from the native review")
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
        "sensitiveOperations": operations,
        "containmentAssessment": containment,
        **probe_assessments,
        "views": [{"id": v["id"], "subject": v["subject"], "output": NAMES[v["id"]],
                   "renderInput": {"path": VIEW_INPUTS[v["id"]][0].relative_to(ROOT).as_posix(),
                                   "sha256": source_snapshot[VIEW_INPUTS[v["id"]][0].relative_to(ROOT).as_posix()]},
                   "selection": VIEW_INPUTS[v["id"]][1].relative_to(ROOT).as_posix(),
                   "sha256": sha(outputs[NAMES[v["id"]]])} for v in views],
    }
    outputs["manifest.json"] = encoded(manifest)
    stale = [name for name, data in outputs.items()
             if not (OUTPUT / name).is_file() or (OUTPUT / name).read_bytes() != data]
    if args.check:
        if stale:
            raise RuntimeError("Generated outputs are missing or stale: " + ", ".join(stale))
        print("PASS: native project validation and all generated views/manifest are current")
    else:
        # Leave identical files untouched, including diagrams open in a reader.
        for name in stale:
            published = OUTPUT / name
            published.parent.mkdir(parents=True, exist_ok=True)
            published.write_bytes(outputs[name])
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
