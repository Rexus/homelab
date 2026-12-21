package HomelabIssuerProductArchitecture {
    private import ProtectedLogProducerRealization::PersistentJournal;
    private import ProtectedLogProducerRealization::LogFile;
    private import ProtectedLogProducerRealization::LinuxLogForwarder;
    private import ProtectedLogProducerRealization::JournalStream;
    private import ProtectedLogProducerRealization::FileStream;
    private import PlatformProductArchitecture::ProxmoxQemuAgentChannel;
    private import PlatformVerificationCases::assessIndependentTemplateClone;
    private import HomelabCapabilityArchitecture::CertificateIssuance;
    private import HomelabTrustAndEvidenceContracts::DedicatedAuthorityVmExecution;
    private import HomelabTrustAndEvidenceContracts::PublicTrustObjectOutput;
    private import HomelabTrustAndEvidenceContracts::PublicCaCertificate;
    private import HomelabTrustAndEvidenceContracts::SignedCertificateRevocationList;
    private import PlatformGuestTemplates::ManagedLinuxTemplate;
    private import PlatformGuestTemplates::ManagedLinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformProductArchitecture::ProxmoxSdnVNet;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::QemuGuestAgent;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformNetworkArchitecture::GuestIpv4Subnet;
    private import PlatformNetworkArchitecture::StaticGuestIpv4;

    part def OpenXPKIIssuer {
        ref part receiptClient[0..1] : HomelabTrustAndEvidenceContracts::EvidenceProducerContract {
            doc /* Required for the audited workflow selection. Bind the writer's
                transaction to the original event, independent evidence and release
                decision. An enrollment client cannot supply this role. */
        }
        doc /* Implements the infrastructure issuing authority, including admission, workflow
            state and leaf issuance. The accepted existing issuer key and published objects
            remain scoped separately from this installed service and from guest boot trust. */
    }
    part def IssuerDatabase;
    part def IssuerReceiptService specializes HomelabTrustAndEvidenceContracts::EvidenceProducerContract {
        doc /* The OS isolates this client from the application writer. Only the live
            workflow gate can request release. Offline reconciliation preserves the
            original event without granting delivery or invoking the signer. */
    }
    part def IssuerPublicWebEndpoint {
        doc /* The selected Apache configuration serves the configured public directory under
            its download path, subject to the configured publication-network rules. The source
            folder is separate from the key, original issuer and database folders. Effective host,
            path, access and reader checks remain site evidence. The role selects one colocated
            host for this reference. */
    }
    part def IssuerGuestOperatingSystem specializes ManagedLinuxGuestOperatingSystem {
        part openxpki : OpenXPKIIssuer;
        part database : IssuerDatabase;
        part publication : IssuerPublicWebEndpoint;
    }
    part def IssuerGuestDisk specializes VirtualGuestDisk {
        attribute requestedSizeGiB : ScalarValues::Integer;
        ref item storageClass : PlatformProductArchitecture::VmDiskStorageClass;
    }
    part def IssuerVirtualTpmState specializes PlatformBootIntegrity::VirtualTpm {
        doc /* Per-VM state for the fresh reference. This is separate from the host hardware TPM
            and from optional USB or other issuer signing providers. Absence of independent
            enforcement or volume enrollment evidence cannot be treated as a successful boot. */
    }
    item def IssuerGuestBootBoundary specializes PlatformBootIntegrity::GuestBootBoundary {
        ref part guest : LinuxVirtualGuest;
        ref part guestTpm[0..1] : IssuerVirtualTpmState;
    }

    item def ProtectedIssuerArchive specializes HomelabTrustAndEvidenceContracts::RecoveryMaterial {
        doc /* One quiesced, encrypted logical OpenXPKI recovery archive. It retains the
            MariaDB dump and current issuance, revocation and workflow history, immutable
            installed configuration and original package/configuration/schema binding,
            backed-up DataVault configuration, original public identity, signer metadata,
            and software/CLI key files where included by the accepted backend. It does not
            contain a device-internal private key or the SoftHSM2 native token directory. */
    }
    item def OriginalIssuerRecoverySet specializes HomelabTrustAndEvidenceContracts::CompatibleRecoverySet {
        item encryptedApplicationArchive : ProtectedIssuerArchive subsets material;
        item independentControllerAndCustodyInputs : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material {
            doc /* Independently accepted archive digest, expected issuer identity, compatible
                package artifacts, original controller credentials, portal TLS and recovery
                decryption authorization. A recovery set can span independently held inputs.
                Do not copy their payloads into the model, public record or guide. */
        }
        item originalProviderAccess : HomelabTrustAndEvidenceContracts::RecoveryMaterial subsets material {
            doc /* Require the binding to the same usable signing identity. For a hardware
                path, validate the original accepted device/URI and public-key match without
                exporting the private key. A replacement provider follows the independently
                qualified migration path. A software file key is verified against the same
                issuer identity. Native SoftHSM2 recovery uses the separate stopped full-VM
                path with every data disk. */
        }
    }
    port def ProtectedIssuerArchiveOutput { out item archive[0..1] : ProtectedIssuerArchive; }
    port def ProtectedIssuerArchiveInput { in item archive[0..1] : ProtectedIssuerArchive; }

    part <'HL-ISSUER-PRODUCT-REFERENCE'> 'Infrastructure issuer reference' {
        ref part <'HL-CA-RECEIVER'> 'Independent receipt authority' : ProtectedLoggingProductArchitecture::ReceiptCluster =
            ProtectedLoggingProductArchitecture::'Independent receipt authority';
        ref part <'HL-ISSUER-PRODUCT-AUTHORITY'> 'Infrastructure issuing authority' : CertificateIssuance =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance';
        ref part <'HL-ISSUER-PRODUCT-EXECUTION'> 'Dedicated issuer execution role' : DedicatedAuthorityVmExecution =
            HomelabLogicalArchitecture::context.homelab.Trust.'Certificate issuance'.execution;
        ref item <'HL-ISSUER-PRODUCT-SIZE'> 'VM size profile' : PlatformConfiguration::GuestSize {
            attribute :>> key = "small";
            doc /* The starter selects shared/config/guest-sizes.json vm[small] without CPU
                or memory overrides. Reconcile any override against the effective plan. */
        }
        part <'HL-ISSUER-PRODUCT-VM'> 'ca-1' : TemplateDerivedLinuxGuest {
            ref item :>> sourceTemplate = 'Infrastructure issuer reference'.'Approved Debian 12 amd64 clone source';
            item <'HL-ISSUER-PRODUCT-COMMITMENT'> 'Guest commitment'[1] : PlatformConfiguration::GuestCommitment
                :>> PlatformProductArchitecture::ProxmoxVm::commitment {
                ref item :>> profile = 'Infrastructure issuer reference'.'VM size profile';
                attribute :>> coresPerSocket = 'Infrastructure issuer reference'.'VM size profile'.cores;
                attribute :>> memoryMiB = 'Infrastructure issuer reference'.'VM size profile'.memoryMiB;
                doc /* Count this deployed guest once. Resolve sockets in the VM module,
                    bootGiB from disk_size_gb and dataGiB from the scsi1 extra disk.
                    Exclude the stopped template from running guest demand. */
            }
            part <'HL-ISSUER-PRODUCT-OS'> 'Debian guest OS' : IssuerGuestOperatingSystem
                :>> PlatformProductArchitecture::LinuxVirtualGuest::linux {
                ref item <'HL-ISSUER-PRODUCT-STATIC-IP'> 'Static IPv4' : StaticGuestIpv4;
                part <'HL-ISSUER-PRODUCT-QEMU-AGENT'> 'QEMU guest agent'[1] : QemuGuestAgent
                    :>> ManagedLinuxGuestOperatingSystem::'QEMU guest agent' {
                    doc /* Stage 2 ca-1 selects the approved Debian derivative with the package
                        added during image preparation. Guest-agent operation needs clone
                        qualification. */
                }
                part <'HL-ISSUER-PRODUCT-OPENXPKI'> 'OpenXPKI' : OpenXPKIIssuer
                    :>> IssuerGuestOperatingSystem::openxpki {
                    ref part :>> receiptClient = 'Debian guest OS'::'Receipt service';
                    part <'HL-CA-WRITER'> 'Issue or revoke' {
                        doc /* Local NICE backend. Retain the native workflow association
                            under the same owner transaction. CRL generation can finish
                            even when the receipt authority is unreachable. */
                    }
                    part <'HL-CA-GATE'> 'Workflow release check' {
                        doc /* Resume only this activity after a lost response. Require
                            the original workflow and a live confirmation before
                            notification, publication of a new leaf or success. */
                    }
                    part <'HL-ISSUER-PRODUCT-AUDIT'> 'Audit appender file' : LogFile {
                        doc /* Read the effective audit appender in /etc/openxpki/log.conf.
                            Retain local history from first use, including before Stage 3. */
                    }
                    port issuerCertificateSupply : PublicTrustObjectOutput {
                        out item objects[0..*] : PublicCaCertificate :>> PublicTrustObjectOutput::objects;
                        doc /* The native CA publication workflow supplies the existing approved
                            issuer certificate. That public certificate was signed by the offline
                            root during a separate ceremony. */
                    }
                    port issuerCrlSupply : PublicTrustObjectOutput {
                        out item objects[0..*] : SignedCertificateRevocationList :>> PublicTrustObjectOutput::objects;
                        doc /* The native CRL workflow supplies the signed issuer CRL for the
                            approved infrastructure issuance identity and its revoked leaves. */
                    }
                }
                part <'HL-ISSUER-PRODUCT-JOURNAL'> 'OS journal' : PersistentJournal;
                part <'HL-ISSUER-PRODUCT-SENDER'> 'Log forwarder'[0..1] : LinuxLogForwarder {
                    attribute :>> streamCount = 2;
                    part :>> stream = ('ca-1-os', 'ca-1-audit');
                    part <'HL-ISSUER-PRODUCT-OS-STREAM'> 'ca-1-os' : JournalStream subsets stream {
                        ref part :>> journal = 'Debian guest OS'::'OS journal';
                        item :>> enrollment { attribute :>> streamName = "ca-1-os"; }
                    }
                    part <'HL-ISSUER-PRODUCT-AUDIT-STREAM'> 'ca-1-audit' : FileStream subsets stream {
                        ref part :>> files = 'Debian guest OS'::'OpenXPKI'.'Audit appender file';
                        item :>> enrollment { attribute :>> streamName = "ca-1-audit"; }
                    }
                    doc /* Selected two-stream design when ca-1 is enrolled. The issuer starts
                        independently, with both local sources. The starter catalog only
                        enables log-1. Confirm the application path before selecting ca-1. */
                }
                part <'HL-ISSUER-PRODUCT-DATABASE'> 'MariaDB' : IssuerDatabase
                    :>> IssuerGuestOperatingSystem::database {
                    part <'HL-CA-OWNER'> 'Certificate and workflow state';
                    part <'HL-CA-OUTBOX'> 'Durable event outbox' {
                        doc /* InnoDB retains the exact issuer, serial, leaf digest,
                            workflow, decision and retry identities. Bind the independent
                            proof to this commit and the pinned authority profile. */
                    }
                    part <'HL-CA-ESCROW'> 'Withheld leaf' {
                        doc /* Keep pending certificate bytes outside ordinary lookup,
                            separate from the event. Never release a revoked, changed
                            or expired certificate on receipt recovery. */
                    }
                    dependency <'HL-CA-ATOMIC'> 'Same transaction' from 'Certificate and workflow state' to 'Durable event outbox';
                    dependency <'HL-CA-HOLD'> 'Seal on insert' from 'Certificate and workflow state' to 'Withheld leaf';
                }
                part <'HL-CA-SERVICE'> 'Receipt service' : IssuerReceiptService {
                    doc /* Selected audited configuration. Separate local account, private
                        receiver trust and witness key pin, Unix socket for the workflow.
                        Initial issuer commissioning needs independent receipt credentials.
                        The ordinary bootstrap profile cannot meet this obligation. */
                }
                dependency <'HL-CA-WRITE'> 'Commit' from 'OpenXPKI'::'Issue or revoke' to 'MariaDB'::'Certificate and workflow state';
                dependency <'HL-CA-CALL'> 'Local socket' from 'OpenXPKI'::'Workflow release check' to 'Receipt service';
                dependency <'HL-CA-ORIGINAL'> 'Check original' from 'Receipt service' to 'MariaDB'::'Durable event outbox';
                dependency <'HL-CA-RELEASE'> 'Release if current' from 'Receipt service' to 'MariaDB'::'Withheld leaf';
                dependency <'HL-PL-READ-JOURNAL'> 'Read journal'
                    from 'Log forwarder'::'ca-1-os' to 'OS journal';
                dependency <'HL-PL-READ-AUDIT'> 'Follow file'
                    from 'Log forwarder'::'ca-1-audit' to 'OpenXPKI'::'Audit appender file';
                part <'HL-ISSUER-PRODUCT-PUBLICATION'> 'Apache public-object endpoint' : IssuerPublicWebEndpoint
                    :>> IssuerGuestOperatingSystem::publication;
                part <'HL-ISSUER-PRODUCT-MOUNT'> 'Issuer volume · /srv/openxpki' {
                    doc /* The role checks the stable device, filesystem identity and UUID.
                        Refuse an unqualified volume before installing or starting writers. */
                }
                part <'HL-ISSUER-PRODUCT-DB-MOUNT'> 'Bind mount · /var/lib/mysql' {
                    doc /* Require the mysql directory on the same verified filesystem.
                        Refuse a nested mount or ambiguous existing database state. */
                }
                dependency <'HL-ISSUER-PRODUCT-MYSQL-DIRECTORY'> 'Binds mysql directory'
                    from 'Bind mount · /var/lib/mysql' to 'Issuer volume · /srv/openxpki';
                dependency <'HL-ISSUER-PRODUCT-MYSQL-MOUNT'> 'Uses verified bind mount'
                    from 'MariaDB' to 'Bind mount · /var/lib/mysql';
                dependency <'HL-ISSUER-PRODUCT-APPLICATION-MOUNT'> 'Uses verified volume'
                    from 'OpenXPKI' to 'Issuer volume · /srv/openxpki';
            }
            part <'HL-ISSUER-PRODUCT-CHANNEL'> 'Proxmox QEMU channel'
                : ProxmoxQemuAgentChannel {
                attribute :>> enabled = true;
            }
            part <'HL-ISSUER-PRODUCT-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic
                :>> PlatformProductArchitecture::LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink
                    :>> PlatformProductArchitecture::ProxmoxVirtualNic::attachment;
            }
            ref part <'HL-ISSUER-PRODUCT-VNET'> 'Prepared crypto VNet' : ProxmoxSdnVNet =
                'Infrastructure issuer reference'.'Proxmox virtual execution'.guestSdn.Control.'Cryptographic services VNet' {
                ref port crypto : GuestNetworkLink :>> ProxmoxSdnVNet::guestAttachment;
            }
            connection <'HL-ISSUER-PRODUCT-SDN-LINK'> 'No guest tag'
                connect 'VirtIO NIC'.attachment to 'Prepared crypto VNet'.crypto;
            bind 'Debian guest OS'.'Static IPv4'.guestLink = 'VirtIO NIC'.attachment;
            dependency <'HL-ISSUER-PRODUCT-OS-INTERFACE'> 'On this interface'
                from 'Debian guest OS'::'Static IPv4' to 'VirtIO NIC';
            part <'HL-ISSUER-PRODUCT-INIT'> 'CloudInit drive' : VirtualGuestDisk;
            part <'HL-ISSUER-PRODUCT-BOOT-DISK'> 'scsi0 · OS disk' : IssuerGuestDisk
                :>> PlatformProductArchitecture::LinuxVirtualGuest::bootDisk;
            part <'HL-ISSUER-PRODUCT-DATA-DISK'> 'scsi1 · Issuer data disk' : IssuerGuestDisk {
                doc /* Terraform attaches a separate volume. Its original history cannot be
                    reconstructed from the template. Verify the existing disk before reuse. */
            }
            bind 'Guest commitment'.bootGiB = 'scsi0 · OS disk'.requestedSizeGiB;
            bind 'Guest commitment'.dataGiB = 'scsi1 · Issuer data disk'.requestedSizeGiB;
            part <'HL-ISSUER-PRODUCT-VTPM'> 'Guest vTPM state' : IssuerVirtualTpmState {
                ref item :>> machine = 'Infrastructure issuer reference'::'Boot boundary for ca-1';
            }
            part <'HL-ISSUER-PRODUCT-TPM-STATE'> 'vTPM state disk' : VirtualGuestDisk;
            dependency <'HL-ISSUER-PRODUCT-TPM-DEVICE'> 'Fresh TPM 2.0 state'
                from 'Guest vTPM state' to 'vTPM state disk';
            dependency <'HL-ISSUER-PRODUCT-BOOT'> 'Boots from' from 'Debian guest OS' to 'scsi0 · OS disk';
            dependency <'HL-ISSUER-PRODUCT-OS-INIT'> 'Initializes from' from 'Debian guest OS' to 'CloudInit drive';
            dependency <'HL-ISSUER-PRODUCT-STATIC-INIT'> 'Address and route'
                from 'Debian guest OS'::'Static IPv4' to 'CloudInit drive';
            dependency <'HL-ISSUER-PRODUCT-MOUNT-DISK'> 'Checks device and UUID'
                from 'Debian guest OS'::'Issuer volume · /srv/openxpki' to 'scsi1 · Issuer data disk';
            dependency <'HL-ISSUER-PRODUCT-CHANNEL-USE'> 'Needs enabled channel'
                from 'Debian guest OS'::'QEMU guest agent' to 'Proxmox QEMU channel';
        }
        item <'HL-ISSUER-PRODUCT-TEMPLATE'> 'Approved Debian 12 amd64 clone source' : ManagedLinuxTemplate {
            doc /* Select the separately qualified Debian build of the shared managed Linux
                profile. Resolve template_vm_id against the applied catalog and verify
                image, source host, guest-agent package and absence of populated TPM state.
                A catalog example alone does not establish approval. */
        }
        item <'HL-ISSUER-PRODUCT-BOOT-BOUNDARY'> 'Boot boundary for ca-1' : IssuerGuestBootBoundary {
            ref part :>> guest = 'Infrastructure issuer reference'::'ca-1';
            ref part :>> guestTpm = 'Infrastructure issuer reference'::'ca-1'.'Guest vTPM state';
            ref part :>> execution = HomelabLogicalArchitecture::context.homelab.'Shared platform'.Hosting;
            doc /* Fresh reference supplies a guest TPM. Secure Boot enforcement and machine-bound
                enrollment remain selected/observed as separate deployment acceptance evidence. */
        }
        ref part <'HL-ISSUER-PRODUCT-ENROLLED-VOLUME'> 'TPM-enrolled issuer volume'[0..1]
            : PlatformBootIntegrity::EnrolledEncryptedVolume {
            ref item :>> machine = 'Infrastructure issuer reference'::'Boot boundary for ca-1';
            ref part :>> enrolledTpm = 'Infrastructure issuer reference'::'ca-1'.'Guest vTPM state';
            doc /* Present only after the site selects and enrolls a volume for machine-bound
                unlock. The fresh VM recipe provides the vTPM but leaves this selection open. */
        }
        item <'HL-ISSUER-PRODUCT-BOOT-ATTEMPT'> 'Signed boot attempt for ca-1' : PlatformBootIntegrity::SignedBootAttempt {
            ref item :>> boundary = 'Infrastructure issuer reference'::'Boot boundary for ca-1';
        }
        ref part <'HL-ISSUER-PRODUCT-NETWORK'> 'Cryptographic services' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Cryptographic services' {
            port guests : GuestNetworkLink :>> PlatformNetworkArchitecture::GuestNetworkSegment::guests;
            item <'HL-ISSUER-PRODUCT-SUBNET'> 'IPv4 subnet and DNS' : GuestIpv4Subnet subsets subnet {
                doc /* Resolve prefix and gateway from network_zones.cryptography or its
                    applied SDN subnet. Verify resolver selection separately. The Terraform
                    VM initialization supplies address and gateway only. */
            }
            item <'HL-ISSUER-PRODUCT-IP'> 'ca-1 address' : StaticGuestIpv4 subsets staticAddresses {
                ref item :>> settings = 'IPv4 subnet and DNS';
                doc /* tier-0/ansible/group_vars/foundation.yml supplies platform_host_ips[ca-1].
                    Portal and public-object DNS names have separate publication checks. */
            }
        }
        ref part <'HL-ISSUER-PRODUCT-HOSTING'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            FourHostMaintenance::runtimes;
        ref part <'HL-ISSUER-PRODUCT-HOST'> 'Selected Proxmox host'[1] : ProxmoxHostRuntime
            subsets 'Proxmox virtual execution'.hosts {
            doc /* Resolve proxmox_node_name or the platform default before provisioning.
                Verify the runtime, local volumes and any direct USB mapping together.
                The template node does not select this host. */
        }
        ref part <'HL-ISSUER-PRODUCT-STORAGE'> 'Proxmox local guest disks' : LocalGuestDiskService =
            'Proxmox virtual execution'.'Local guest disks';
        item <'HL-ISSUER-PRODUCT-DISK-CLASS'> 'Issuer disk class' : PlatformProductArchitecture::VmDiskStorageClass {
            attribute :>> className = "local";
            doc /* Both disks explicitly select local in the Tier 0 starter. Resolve
                proxmox_storage_classes.local.vm_disk in shared/config/platform.tfvars.
                CloudInit and TPM state inherit that datastore here. Check any override
                separately. Available hosts alone cannot restore these local volumes. */
        }
        bind 'Issuer disk class'.datastore = 'Proxmox local guest disks';
        bind 'ca-1'.'scsi0 · OS disk'.storageClass = 'Issuer disk class';
        bind 'ca-1'.'scsi1 · Issuer data disk'.storageClass = 'Issuer disk class';
        ref part <'HL-ISSUER-PRODUCT-KEYS'> 'Accepted issuer key provider' : HomelabCapabilityArchitecture::KeyProtection =
            HomelabLogicalArchitecture::context.homelab.Trust.'Key protection';
        ref part <'HL-ISSUER-PRODUCT-PUBLIC-ROLE'> 'Public-object publication role'
            : HomelabTrustAndEvidenceContracts::PublicTrustObjectPublication =
                HomelabLogicalArchitecture::context.homelab.Trust.'Trust-object publication';

        connection <'HL-ISSUER-PRODUCT-NETWORK-ATTACHMENT'> 'Attached to cryptographic services network'
            connect 'ca-1'.'VirtIO NIC'.attachment to 'Cryptographic services'.guests;
        bind 'Attached to cryptographic services network' = 'ca-1'.'No guest tag';
        bind 'ca-1'.'Debian guest OS'.'Static IPv4' = 'Cryptographic services'.'ca-1 address';
        dependency <'HL-ISSUER-PRODUCT-VNET-REALIZATION'> 'Presents network'
            from 'ca-1'::'Prepared crypto VNet' to 'Cryptographic services';
        dependency <'HL-ISSUER-PRODUCT-IP-SETTINGS'> 'Prefix, gateway, DNS'
            from 'ca-1'::'Debian guest OS'::'Static IPv4' to 'Cryptographic services'::'IPv4 subnet and DNS';
        dependency <'HL-ISSUER-PRODUCT-FULL-CLONE'> 'Independent full clone'
            from 'ca-1' to 'Approved Debian 12 amd64 clone source';
        dependency <'HL-ISSUER-PRODUCT-CLONE'> 'Derived from selected template'
            from 'ca-1'::'Debian guest OS' to 'Approved Debian 12 amd64 clone source';
        dependency <'HL-ISSUER-PRODUCT-DISK-COPY'> 'Full boot disk copy'
            from 'ca-1'::'scsi0 · OS disk' to 'Approved Debian 12 amd64 clone source'::'Template scsi0';
        dependency <'HL-ISSUER-PRODUCT-NIC-DEFAULT'> 'Initial NIC'
            from 'ca-1'::'VirtIO NIC' to 'Approved Debian 12 amd64 clone source'::'Initial NIC and CloudInit defaults';
        dependency <'HL-ISSUER-PRODUCT-INIT-DEFAULT'> 'Initial device'
            from 'ca-1'::'CloudInit drive' to 'Approved Debian 12 amd64 clone source'::'Initial NIC and CloudInit defaults';
        dependency <'HL-ISSUER-PRODUCT-AGENT-IMAGE'> 'Requires agent in approved Debian image'
            from 'ca-1'::'Debian guest OS'::'QEMU guest agent' to 'Approved Debian 12 amd64 clone source';
        dependency <'HL-ISSUER-PRODUCT-AGENT-CHANNEL'> 'Provided by Proxmox'
            from 'ca-1'::'Proxmox QEMU channel' to 'Proxmox virtual execution';
        dependency <'HL-ISSUER-PRODUCT-VIRTUAL-EXECUTION'> 'Uses virtual execution'
            from 'ca-1' to 'Proxmox virtual execution';
        allocation <'HL-ISSUER-PRODUCT-PLACEMENT'> 'Initial placement'
            allocate 'ca-1' to 'Selected Proxmox host';
        dependency <'HL-ISSUER-PRODUCT-OS-BACKING'> 'OS disk backing'
            from 'ca-1'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        dependency <'HL-ISSUER-PRODUCT-DATA-BACKING'> 'Issuer data disk backing'
            from 'ca-1'::'scsi1 · Issuer data disk' to 'Proxmox local guest disks';
        dependency <'HL-ISSUER-PRODUCT-INIT-BACKING'> 'Initialization storage'
            from 'ca-1'::'CloudInit drive' to 'Proxmox local guest disks';
        dependency <'HL-ISSUER-PRODUCT-TPM-BACKING'> 'TPM state storage'
            from 'ca-1'::'vTPM state disk' to 'Proxmox local guest disks';
        dependency <'HL-CA-LIVE'> 'Live receipt' from 'ca-1'::'Debian guest OS'::'Receipt service' to 'Independent receipt authority';
        dependency <'HL-ISSUER-PRODUCT-ORIGINAL-STATE'> 'Retains original issuer and database state'
            from 'ca-1'::'Debian guest OS'::'OpenXPKI' to 'ca-1'::'scsi1 · Issuer data disk';
        dependency <'HL-ISSUER-PRODUCT-DATABASE-STATE'> 'Database uses bound data directory'
            from 'ca-1'::'Debian guest OS'::'MariaDB' to 'ca-1'::'scsi1 · Issuer data disk';
        dependency <'HL-ISSUER-PRODUCT-USES-DATABASE'> 'Workflow history'
            from 'ca-1'::'Debian guest OS'::'OpenXPKI' to 'ca-1'::'Debian guest OS'::'MariaDB';
        dependency <'HL-ISSUER-PRODUCT-SIGNING-KEY'> 'Uses original issuer signing identity'
            from 'ca-1'::'Debian guest OS'::'OpenXPKI' to 'Accepted issuer key provider';
        allocation <'HL-ISSUER-PRODUCT-EXECUTION-ALLOCATION'> allocate 'Dedicated issuer execution role' to 'ca-1';
        allocation <'HL-ISSUER-PRODUCT-AUTHORITY-ALLOCATION'> allocate 'Infrastructure issuing authority'
            to 'ca-1'.'Debian guest OS'.'OpenXPKI';
        allocation <'HL-ISSUER-PRODUCT-PUBLICATION-ALLOCATION'> allocate 'Public-object publication role'
            to 'ca-1'.'Debian guest OS'.'Apache public-object endpoint';
        flow <'HL-ISSUER-ROUTINE-CA-PUBLICATION'> 'Approved infrastructure issuer certificate' of PublicCaCertificate
            from 'ca-1'.'Debian guest OS'.'OpenXPKI'.issuerCertificateSupply.objects
            to 'Public-object publication role'.submission.objects;
        flow <'HL-ISSUER-ROUTINE-CRL-PUBLICATION'> 'Signed infrastructure issuer CRL' of SignedCertificateRevocationList
            from 'ca-1'.'Debian guest OS'.'OpenXPKI'.issuerCrlSupply.objects
            to 'Public-object publication role'.submission.objects;
        doc RoutinePublicSupply /* Selected OpenXPKI bundle workflows supply public issuer material
            to the existing signed trust-object intake. The current reference uses the configured
            shared public directory. Apache reads that directory under the download route. An
            authorized operator requests CA and CRL publication. The timer requests only the CRL
            workflow after explicit issuer activation. Actual workflow completion, the expected
            source and effective reader policy require inspection. A request to enqueue work does
            not establish publication or freshness. The two transfers contain only public objects.
            Signing keys, HSM or software-provider custody, database state, manual root imports and
            per-request leaf certificate results remain with their existing owners and interfaces. */
        allocation <'HL-ISSUER-PRODUCT-ENROLLMENT-POLICY'>
            allocate HomelabCertificateEnrollment::certificateEnrollment.assess
            to 'ca-1'.'Debian guest OS'.'OpenXPKI';
        allocation <'HL-ISSUER-PRODUCT-ENROLLMENT-STATE'>
            allocate HomelabCertificateEnrollment::certificateEnrollment.commit
            to 'ca-1'.'Debian guest OS'.'OpenXPKI';
        dependency <'HL-ISSUER-PRODUCT-ENROLLMENT-OBLIGATION'> 'Issuer assembly qualification'
            from 'Infrastructure issuer reference' to HomelabCertificateEnrollment::certificateEnrollmentBoundary;
        dependency <'HL-ISSUER-PRODUCT-BOOT-OBLIGATION'> 'Applicable boot integrity obligation'
            from 'ca-1' to PlatformBootIntegrity::bootIntegrity;
        dependency <'HL-ISSUER-PRODUCT-BOOT-ASSESSMENT'> 'Planned issuer guest boot assessment'
            from PlatformBootIntegrity::assessBootIntegrity to 'Boot boundary for ca-1';
        action <'HL-ISSUER-PRODUCT-BOOT-QUALIFICATION'> assessIssuerBoot : PlatformBootIntegrity::AssessSignedBoot {
            in item :>> attempt = 'Infrastructure issuer reference'::'Signed boot attempt for ca-1';
        }
        doc Sources /* Follow vm_instances[ca-1] in tier-0/terraform/deployments/foundation/terraform.tfvars.example
            through modules/environment_guests and modules/vm. Compare the plan with the qualified
            Debian build in tier-0/templates/proxmox.yml, effective network and storage inputs and
            selected runtime. tier-0/ansible/roles/openxpki/tasks/storage.yml qualifies the volume
            and database mount before installation. This single issuer provides the native
            public-object path. Host identity, signing provider, boot enforcement, service
            availability and recovery remain separate checks. */
    }

    action <'HL-ISSUER-CREATE'> provisionIssuer : PlatformFunctionalArchitecture::TemplateGuestProvisioning {
        ref action :>> request = HomelabChangeFunctionalArchitecture::changeCapacity;
        in part :>> guest = 'Infrastructure issuer reference'.'ca-1';
        in attribute :>> guestKey = "ca-1";
        doc /* The Tier 0 writer reviews the foundation root and original state. Keep the
            approved birth revision with the full copy. Require the scoped guest release
            before configuration. Activation under the original identity is a later decision. */
    }
    dependency <'HL-ISSUER-PROVENANCE'> 'Origin of ca-1'
        from 'Infrastructure issuer reference'::'ca-1' to provisionIssuer;
    dependency <'HL-ISSUER-PROVISIONING-APPROVAL'> 'Tier 0 capacity approval'
        from provisionIssuer to HomelabChangeFunctionalArchitecture::changeCapacity;
    satisfy PlatformRequirements::independentTemplateClone by 'Infrastructure issuer reference'.'ca-1';
    verification <'HL-VC-ISSUER-CLONE'> checkIssuerClone : assessIndependentTemplateClone {
        subject guest : TemplateDerivedLinuxGuest = 'Infrastructure issuer reference'.'ca-1';
    }

    part <'HL-ISSUER-RECOVERY-REFERENCE'> 'Original infrastructure issuer recovery' {
        ref part <'HL-ISSUER-REC-SOURCE'> 'Original OpenXPKI writer' : OpenXPKIIssuer =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI';
        ref part <'HL-ISSUER-REC-DATABASE'> 'Original MariaDB history' : IssuerDatabase =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'MariaDB';
        ref part <'HL-ISSUER-REC-DISK'> 'Original scsi1 issuer data disk' : VirtualGuestDisk =
            'Infrastructure issuer reference'.'ca-1'.'scsi1 · Issuer data disk';
        ref part <'HL-ISSUER-REC-KEY'> 'Original issuer signing provider' : HomelabCapabilityArchitecture::KeyProtection =
            'Infrastructure issuer reference'.'Accepted issuer key provider';
        ref part <'HL-ISSUER-REC-CUSTODY'> 'Independent recovery custody' : HomelabLogicalArchitecture::RecoveryCustody =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Offline custody';
        ref part <'HL-ISSUER-REC-OFFHOST'> 'Independently accepted recovery copy' : HomelabCapabilityArchitecture::BackupRecovery =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Independent retained copy' {
            port encryptedCapture : ProtectedIssuerArchiveInput;
            port selectedArchive : ProtectedIssuerArchiveOutput;
        }
        ref part <'HL-ISSUER-REC-WRITER'> 'Approved Tier 0 issuer writer' : Parts::Part =
            RecoveryAccessArchitecture::'Authorized recovery path'.'Approved tier writer';

        item <'HL-ISSUER-REC-COMPATIBLE-SET'> 'Compatible original issuer recovery inputs' : OriginalIssuerRecoverySet;
        part <'HL-ISSUER-REC-CAPTURE'> 'Quiesced issuer capture' {
            port encryptedResult : ProtectedIssuerArchiveOutput;
            doc /* Verify the original installation binding and usable signing identity. Pause
                issuer, portal and CRL writers; take a consistent logical MariaDB dump plus
                the application files. Encrypt for the independently accepted age recipient,
                clear plaintext staging and resume only the unchanged source writer. If
                capture fails, preserve the last accepted off-host copy and quarantine partial
                output. Copy and verify off-host before accepting this candidate. */
        }
        part <'HL-ISSUER-REC-ISOLATED'> 'Isolated clean issuer target' {
            port retainedArchive : ProtectedIssuerArchiveInput;
            doc /* The protected controller validates the expected manifest before transferring
                the verified decrypted set. Refuse a mismatched binding, original certificate or
                signing identity, existing issuer history, and a repeated target attempt. Persist
                the attempt receipt before import and keep all target writers stopped. On failed
                import retain the receipt and use another clean target. */
        }
        action <'HL-ISSUER-REC-ACCEPT'> 'Accept recovered issuer before activation' {
            doc /* Independently compare original fingerprint and token aliases, latest issued
                and revoked serials, public objects and DataVault readability. Confirm the former
                writer is fenced and the approved Tier 0 writer is authorized for the exact accepted
                target. A separate explicit activation can follow. An older copy is eligible only
                if no later authoritative history would be lost. */
        }
        dependency <'HL-ISSUER-REC-CAPTURE-WRITER'> 'Requires writer quiescence'
            from 'Quiesced issuer capture' to 'Original OpenXPKI writer';
        dependency <'HL-ISSUER-REC-CAPTURE-HISTORY'> 'Reads consistent logical history'
            from 'Quiesced issuer capture' to 'Original MariaDB history';
        dependency <'HL-ISSUER-REC-CAPTURE-STATE'> 'Reads bound issuer state'
            from 'Quiesced issuer capture' to 'Original scsi1 issuer data disk';
        flow <'HL-ISSUER-REC-RETAIN'> 'Retain encrypted issuer recovery archive'
            from 'Quiesced issuer capture'.encryptedResult.archive to 'Independently accepted recovery copy'.encryptedCapture.archive;
        flow <'HL-ISSUER-REC-RESTORE-ARCHIVE'> 'Select archive for isolated restore'
            from 'Independently accepted recovery copy'.selectedArchive.archive to 'Isolated clean issuer target'.retainedArchive.archive;
        dependency <'HL-ISSUER-REC-NEEDS-CUSTODY'> 'Requires independent recovery authority'
            from 'Isolated clean issuer target' to 'Independent recovery custody';
        dependency <'HL-ISSUER-REC-NEEDS-KEY'> 'Verifies original provider identity'
            from 'Isolated clean issuer target' to 'Original issuer signing provider';
        dependency <'HL-ISSUER-REC-COMPATIBILITY'> 'Requires the same accepted input set'
            from 'Isolated clean issuer target' to 'Compatible original issuer recovery inputs';
        dependency <'HL-ISSUER-REC-READBACK'> 'Checks recovered inactive target'
            from 'Accept recovered issuer before activation' to 'Isolated clean issuer target';
        dependency <'HL-ISSUER-REC-APPROVED-WRITER'> 'Requires separate acceptance before activation'
            from 'Approved Tier 0 issuer writer' to 'Accept recovered issuer before activation';
        doc Provenance /* Tier 0 openxpki backup, restore-stage, restore, recovery-key and
            activation tasks. The issuer-recovery guide retains the independent backup/custody,
            old-writer fencing and acceptance boundary. Copy, restore and activation are
            different phases. Public CA/CRL distribution and offline ORCA archive remain
            independent. Neither provider migration nor recovery performance is implied. */
    }

    dependency <'HL-ISSUER-REC-PRODUCT-ROUTE'> 'Requires original-state recovery'
        from 'Infrastructure issuer reference' to 'Original infrastructure issuer recovery';
    verification def <'HL-VC-ISSUER-ORIGINAL-RECOVERY'> assessOriginalIssuerRecovery {
        subject recovery : Parts::Part = 'Original infrastructure issuer recovery';
        objective { doc /* Check the same original online issuer, history and accepted writer. */ }
        doc Method /* Planned. Follow the isolated capture and clean restore procedure with
            the selected original provider. Exercise wrong manifest, mismatched binding and
            signing identity, existing history and partial import. Check no import on early
            refusal and preserve the attempt receipt after import starts. Independently
            inspect recovered issuance, revocation, state and DataVault, and permission to
            resume exactly one writer. Keep applicable recovery bounds and live acceptance
            separate from workflow fixtures. No backup or restoration result is claimed. */
    }
    dependency <'HL-ISSUER-REC-COMPATIBLE-CASE'> 'Refines compatible recovery set checks'
        from assessOriginalIssuerRecovery to HomelabTrustAndEvidenceVerification::assessCompatibleRecoverySets;
    dependency <'HL-ISSUER-REC-TIER0-CASE'> 'Feeds the affected Tier 0 recovery assessment'
        from HomelabRecoveryVerificationCases::assessTier0Recovery to assessOriginalIssuerRecovery;

    verification def <'HL-VC-ISSUER-PORTAL-VERIFIER-INPUTS'> assessReferencePortalVerifierInputs {
        subject issuer : OpenXPKIIssuer =
            'Infrastructure issuer reference'.'ca-1'.'Debian guest OS'.'OpenXPKI';
        objective { doc /* Assess the reference issuer's approved local requester and approver
            configuration without retaining any password or encoded password verifier. */ }
        doc Method /* Planned. Inspect the no-log account gate in the selected OpenXPKI bundle
            builder and the effective issuer configuration. With disposable inputs, assess
            separate approved requester/approver identities and refusal of a digest without the
            required Argon2id encoding marker before immutable bundle creation. The existing
            native bundle fixture demonstrates an accepted encoded input with its own disposable
            parameters, which does not establish a deployed parameter profile or independence. */
        doc Acceptance /* Record sanitized results only. Distinguish the existing prefix check
            from successful parsing and effective portal verification under the independently
            accepted account policy. Determine actual salts and work factors only in the approved
            private verification context, without introducing model constants or claiming they
            have been checked. No credentials, hash values or results are recorded. */
    }
    dependency <'HL-ISSUER-PORTAL-VERIFIER-COMPONENT'> 'Checks reference OpenXPKI portal inputs'
        from assessReferencePortalVerifierInputs to 'Infrastructure issuer reference'::'ca-1'::'Debian guest OS'::'OpenXPKI';
}
