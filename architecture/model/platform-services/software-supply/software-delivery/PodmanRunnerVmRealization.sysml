package PodmanRunnerVmRealization {
    private import HomelabArtifactSupply::ArtifactPublicationInput;
    private import HomelabArtifactSupply::ArtifactPublicationRequest;
    private import HomelabArtifactSupply::ArtifactRegistry;
    private import HomelabCapabilityArchitecture::BuildService;
    private import HomelabCapabilityArchitecture::SourceReview;
    private import PlatformBootIntegrity::VirtualTpm;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::TaggedBridgeGuestAttachment;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    item def AuthorizedJobExchange;
    port def JobServiceEndpoint { inout item exchange : AuthorizedJobExchange; }
    port def CandidatePublicationOutput { out item request : ArtifactPublicationRequest; }

    item def ScopedRunnerRegistration {
        doc /* Checked-in Ansible defaults and the example disable registration.
            When enabled, identify the chosen GitLab project/group runner and use its
            private modern runner authentication token over accepted HTTPS. Read the
            existing native runner records before registering. Preserve existing
            configured runners and refuse unreadable configuration. GitLab owns the
            allowed projects, tags, protection and untagged-job policy. */
    }
    part def GeneralGitLabRunner specializes BuildService {
        port jobs : JobServiceEndpoint;
        item enrollment[0..1] : ScopedRunnerRegistration;
        doc /* Selected Shell executor runs assigned trusted jobs under the runner
            account on this host. Local package/service installation alone does not
            enroll a runner. Accept job identity, permissions and cleanup before use.
            Shell execution does not supply an untrusted-workload sandbox. */
    }
    part def PodmanBuildTools {
        port candidates : CandidatePublicationOutput;
        doc /* Podman, Buildah and Skopeo support the project-owned rootless build recipe.
            The starter configures subordinate IDs for the runner user when present.
            Image and registry credentials are job-scoped. The host can run its
            normal approved Linux template while building bootc candidate images. */
    }
    part def PodmanRunnerLinuxOs specializes LinuxGuestOperatingSystem {
        part runner : GeneralGitLabRunner;
        part toolchain : PodmanBuildTools;
        doc /* Shared prepares the guest. The Tier 1 role installs the build tools and
            GitLab Runner on an approved Red Hat-family host. The approved client CA
            may be installed here. Services, repository identity and job execution
            remain to be accepted separately. */
    }
    part def GeneralPodmanRunnerVm specializes TemplateDerivedLinuxGuest {
        part virtualTpm[0..1] : VirtualTpm;
    }
    part def GeneralPodmanRunnerReference;

    part <'HL-BUILD-PODMAN-REFERENCE'> 'General Podman runner reference' : GeneralPodmanRunnerReference {
        ref part <'HL-BUILD-PODMAN-OPTION'> 'General Podman build option' : BuildService =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'runner-1 / Podman option';
        ref part <'HL-BUILD-PODMAN-SOURCE'> 'GitLab job source' : SourceReview =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'GitLab CE' {
            port assignedJobs : JobServiceEndpoint;
            doc /* The authorized source can use the accepted Services KaaS or
                standalone GitLab deployment. This runner does not select either one. */
        }
        ref part <'HL-BUILD-PODMAN-REGISTRY'> 'Approved OCI registry' : ArtifactRegistry =
            HomelabDeliveryReferenceConfigurations::'Build execution boundaries'.'Artifact registry' {
            port publication : ArtifactPublicationInput :>> ArtifactRegistry::publication;
            doc /* Candidate push is scoped to the approved repository. The chosen registry
                can be independent or separately commissioned with GitLab. A successful
                push does not advance release, target deployment or Tier 0 template authority. */
        }
        ref part <'HL-BUILD-PODMAN-DELIVERY-NETWORK'> 'Delivery edge network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Edge / DMZ'.'Delivery edge' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        ref part <'HL-BUILD-PODMAN-APP-NETWORK'> 'Application services network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services' {
            doc /* The documented reference places allowed source and registry listeners
                here. The exact deployed listener, route and firewall evidence are site facts. */
        }
        ref part <'HL-BUILD-PODMAN-TAGGED'> 'Tagged Proxmox bridge attachment' : TaggedBridgeGuestAttachment =
            PlatformProductArchitecture::guestAttachmentProfile.'Tagged bridge';
        ref part <'HL-BUILD-PODMAN-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-BUILD-PODMAN-DISK-PROVIDER'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        item <'HL-BUILD-PODMAN-TEMPLATE'> 'Approved Red Hat-family clone source' : LinuxScsiTemplate;

        part <'HL-BUILD-PODMAN-VM'> 'runner-1' : GeneralPodmanRunnerVm {
            ref item :>> sourceTemplate = 'General Podman runner reference'.'Approved Red Hat-family clone source';
            part <'HL-BUILD-PODMAN-OS'> 'Linux guest OS' : PodmanRunnerLinuxOs :>> LinuxVirtualGuest::linux {
                part <'HL-BUILD-PODMAN-RUNNER'> 'GitLab Runner' : GeneralGitLabRunner :>> PodmanRunnerLinuxOs::runner {
                    port jobs : JobServiceEndpoint :>> GeneralGitLabRunner::jobs;
                    item <'HL-BUILD-PODMAN-ENROLLMENT'> 'Registration · disabled in starter'[0..1]
                        : ScopedRunnerRegistration :>> GeneralGitLabRunner::enrollment;
                }
                part <'HL-BUILD-PODMAN-TOOLS'> 'Podman build tools' : PodmanBuildTools :>> PodmanRunnerLinuxOs::toolchain {
                    port candidates : CandidatePublicationOutput :>> PodmanBuildTools::candidates;
                }
            }
            part <'HL-BUILD-PODMAN-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-BUILD-PODMAN-OS-DISK'> 'scsi0 · OS and build storage' : VirtualGuestDisk
                :>> LinuxVirtualGuest::bootDisk;
            part <'HL-BUILD-PODMAN-TPM'> 'Fresh guest vTPM for new VM' : VirtualTpm
                :>> GeneralPodmanRunnerVm::virtualTpm {
                doc /* The Terraform starter selects a new TPM device for the clone.
                    This provides no Secure Boot or encrypted-disk qualification. */
            }
        }
        allocation <'HL-BUILD-PODMAN-REALIZATION'> 'Runs approved general CI jobs' allocate
            'General Podman build option' to 'runner-1'.'Linux guest OS'.'GitLab Runner';
        dependency <'HL-BUILD-PODMAN-APP-SOURCE'> 'Reference private GitLab listener'
            from 'GitLab job source' to 'Application services network';
        dependency <'HL-BUILD-PODMAN-APP-REGISTRY'> 'Reference private registry listener'
            from 'Approved OCI registry' to 'Application services network';
        dependency <'HL-BUILD-PODMAN-EXECUTES'> 'Invokes approved build commands'
            from 'runner-1'::'Linux guest OS'::'GitLab Runner' to 'runner-1'::'Linux guest OS'::'Podman build tools';
        connection <'HL-BUILD-PODMAN-JOB-POLL'> 'Scoped HTTPS job polling'
            connect 'runner-1'.'Linux guest OS'.'GitLab Runner'.jobs to 'GitLab job source'.assignedJobs;
        flow <'HL-BUILD-PODMAN-PUBLISH'> 'Scoped candidate publication over HTTPS'
            from 'runner-1'.'Linux guest OS'.'Podman build tools'.candidates.request
            to 'Approved OCI registry'.publication.requests;
        connection <'HL-BUILD-PODMAN-NIC-ATTACHMENT'> 'Attached to delivery edge'
            connect 'runner-1'.'VirtIO NIC'.attachment to 'Delivery edge network'.guests;
        dependency <'HL-BUILD-PODMAN-TAGGED-ROUTE'> 'Uses the configured tagged bridge'
            from 'Delivery edge network' to 'Tagged Proxmox bridge attachment';
        dependency <'HL-BUILD-PODMAN-VM-HOST'> 'Runs on Proxmox'
            from 'runner-1' to 'Proxmox virtual execution';
        dependency <'HL-BUILD-PODMAN-DISK-BACKING'> 'Backed by local block storage'
            from 'runner-1'::'scsi0 · OS and build storage' to 'Proxmox local guest disks';
        dependency <'HL-BUILD-PODMAN-CLONE'> 'Cloned from the approved Linux source'
            from 'runner-1'::'Linux guest OS' to 'Approved Red Hat-family clone source';
        doc Binding /* Tier 1 terraform/deployments/podman-runner selects the reference VM.
            Tier 1 network inputs own the bridge/tag for delivery_edge. Size, address,
            datastore ID and actual host are implementation selections. The selected recipe
            is ansible/playbooks/deployment/podman-runner.yml and roles/podman_runner.
            This optional Tier 1 build VM is separate from Tier 2 public access and Tier 0
            privileged CI. Admission and firewall policy restrict it to approved GitLab,
            registry and software/base-image sources. No Tier 0 credentials or runtime
            performance, availability or deployed registration are asserted. */
    }

    verification def <'HL-VC-PODMAN-GENERAL-RUNNER'> assessGeneralPodmanRunner {
        subject reference : GeneralPodmanRunnerReference = 'General Podman runner reference';
        objective { doc /* Check the selected VM and network binding, explicit scoped
            registration, allowed job/registry access and privilege refusal. */ }
        doc Method /* tests/test_tier_podman_runner.py exercises the actual registration tasks
            with a local CLI fixture. Stage 09 Step 14b qualifies the actual authorized
            profile. Inspect the selected plan, check trusted TLS and signed package source,
            verify empty/existing/unreadable config behaviors, and exercise an allowed
            bounded job plus denied project, route and publication cases in authorized
            isolation. Confirm no privileged executor credentials and verify fit/cleanup.
            Record site outcomes separately. No passing site result is implied. */
    }
    dependency <'HL-BUILD-PODMAN-ARTIFACT-CHECK'> 'Separately checks artifact publication authority'
        from assessGeneralPodmanRunner to HomelabArtifactSupply::assessArtifactAuthority;
}
