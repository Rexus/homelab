package ControlPlatformProductArchitecture {
    private import HomelabLogicalArchitecture::KubernetesService;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;

    doc /* Stage 4 basic Control platform reference assembly. Source: Tier 0
        ansible/group_vars/cluster_platform.yml.example, Shared cluster_platform role and
        docs/03-deployment/stage-04-kubernetes/procedures/basic-platform.md and flux-sops.md.
        This Tier 0 recipe owns its add-on Helm releases through Ansible. Installing Flux
        for the selected Git path does not transfer Ansible release lifecycle ownership. */

    part def ControlPlatformAddon;
    part def BlockCsiProfile;
    part def QualifiedBlockStorageClass {
        ref part csiProfile : BlockCsiProfile;
        doc /* One selected, qualified live block StorageClass. Its site class name,
            provisioner instance, pool and acceptance evidence are not inferred. */
    }
    part def ExistingBlockCsiProfile specializes BlockCsiProfile {
        doc /* The default example asks to accept a named, independently owned registered CSI
            class. Its class, driver and persistence evidence remain open. No driver is applied. */
    }
    part def CephRbdCsiProfile specializes BlockCsiProfile {
        attribute provisioner : ScalarValues::String = "rbd.csi.ceph.com";
        doc /* An alternate install of ceph-csi-rbd and a non-default retained StorageClass.
            It needs approved driver images, compatible Talos nodes and an existing initialized
            RBD pool. The installer does not create that pool or qualify host-loss durability. */
    }
    part def ExistingRbdPool;
    part def IndependentGitSource;
    item def PinnedGitRepository;
    item def SopsKustomization;

    part <'HL-CONTROL-PLATFORM-REFERENCE'> 'Basic Control platform reference' {
        ref part <'HL-CONTROL-PLATFORM-KAAS'> 'Control KaaS' : KubernetesService =
            HomelabLogicalArchitecture::context.homelab.'Control KaaS';
        ref part <'HL-CONTROL-PLATFORM-NETWORK'> 'Control cluster network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Control cluster' {
            doc /* Reference to the network already bound by the Control node attachment in
                PlatformNetworkArchitecture. This scope introduces no second NIC or attachment. */
        }
        ref part <'HL-CONTROL-PLATFORM-GIT'> 'Approved bootstrap Git source' : IndependentGitSource {
            doc /* Independently recoverable Tier 0 prerequisite with a separately accepted source,
                full commit and path. This role is not bound to a later Tier 1 GitLab instance. */
        }
        ref part <'HL-CONTROL-PLATFORM-RBD-POOL'> 'Existing Ceph RBD pool'[0..1] : ExistingRbdPool {
            doc /* Required by the optional cluster-owned RBD CSI driver branch. The pool identity,
                monitors, scoped credentials, provisioned power/failure domains and acceptance are
                site inputs. PlatformProductArchitecture retains the separate to-be Ceph design. */
        }

        part <'HL-CONTROL-PLATFORM-ADDONS'> 'Control platform add-ons' {
            part <'HL-CONTROL-PLATFORM-CILIUM'> 'Cilium' : ControlPlatformAddon {
                doc /* Pod networking. Talos has CNI none, kube-proxy disabled, and KubePrism
                    enabled before installation. Node readiness and CoreDNS are checked after it. */
            }
            part <'HL-CONTROL-PLATFORM-BLOCK-CLASS'> 'Selected block StorageClass' : QualifiedBlockStorageClass {
                doc /* An accepted registered CSI class backs selected live database or Vault
                    claims. The consuming setup supplies its named class. NFS backup/file claims
                    and guest disk storage have separate contracts. */
            }
            part <'HL-CONTROL-PLATFORM-CERT'> 'cert-manager' : ControlPlatformAddon {
                doc /* Controller, webhook and CA injector. Installing these supplies no issuer,
                    ACME adapter, credentials, or certificates for an application by default. */
            }
            part <'HL-CONTROL-PLATFORM-INGRESS'> 'Traefik private NodePorts' : ControlPlatformAddon {
                attribute referenceHttpNodePort : ScalarValues::Integer = 30080;
                attribute referenceHttpsNodePort : ScalarValues::Integer = 30443;
                doc /* Explicit non-default ingress class and private NodePort reference.
                    DNS, routing, firewall admission and a trusted certificate are separate. */
            }
            part <'HL-CONTROL-PLATFORM-CNPG'> 'CloudNativePG operator' : ControlPlatformAddon {
                doc /* PostgreSQL operator and CRDs. The optional Stage 4 example database is
                    disabled by default; named Control application databases have their own owner. */
            }
            part <'HL-CONTROL-PLATFORM-FLUX'> 'Flux controllers' : ControlPlatformAddon;
            item <'HL-CONTROL-PLATFORM-GIT-RESOURCE'> 'GitRepository / approved commit' : PinnedGitRepository {
                doc /* Source revision is pinned by full commit with read-only source access. */
            }
            item <'HL-CONTROL-PLATFORM-KUSTOMIZATION'> 'Kustomization / SOPS' : SopsKustomization {
                doc /* Reconciles the approved path with SOPS decryption via its age Secret.
                    The private identity remains recoverable outside the cluster. Acceptance checks
                    the observed revision and decrypted canary digest. No key material is modeled. */
            }
        }

        part <'HL-CONTROL-PLATFORM-BLOCK-OPTIONS'> 'Block CSI ownership choice' {
            variation part selectedProfile[1] : BlockCsiProfile {
                variant part acceptExisting : ExistingBlockCsiProfile;
                variant part installRbd : CephRbdCsiProfile;
            }
            ref part <'HL-CONTROL-PLATFORM-EXTERNAL-CSI'> 'Accept external block CSI'[0..1]
                : ExistingBlockCsiProfile subsets selectedProfile;
            ref part <'HL-CONTROL-PLATFORM-RBD-CSI'> 'Install Ceph RBD CSI'[0..1]
                : CephRbdCsiProfile subsets selectedProfile;
            doc /* The typed references expose the existing alternatives in focused views.
                They do not add another driver or select both profiles. */
        }
        doc FileStorage /* NFS CSI is a separately selected backup/shared-file class using an existing
            export, never a substitute for the live database block class. Barman Cloud is a separate
            optional object/WAL backup plugin. Neither belongs to the primary assembly. */

        allocation <'HL-CONTROL-PLATFORM-HOSTING'> allocate 'Control platform add-ons' to 'Control KaaS';
        bind 'Control platform add-ons'.'Selected block StorageClass'.csiProfile =
            'Block CSI ownership choice'.selectedProfile;
        dependency <'HL-CONTROL-PLATFORM-STORAGE-OWNER'> 'Uses one qualified ownership profile'
            from 'Control platform add-ons'::'Selected block StorageClass' to 'Block CSI ownership choice';
        dependency <'HL-CONTROL-PLATFORM-RBD-BACKING'> 'Optional driver uses existing pool'
            from 'Block CSI ownership choice'::'Install Ceph RBD CSI' to 'Existing Ceph RBD pool';
        dependency <'HL-CONTROL-PLATFORM-FLUX-SOURCE'> 'Observes the pinned source'
            from 'Control platform add-ons'::'Flux controllers' to 'Control platform add-ons'::'GitRepository / approved commit';
        dependency <'HL-CONTROL-PLATFORM-GIT-SOURCE'> 'Reads the approved Git source'
            from 'Control platform add-ons'::'GitRepository / approved commit' to 'Approved bootstrap Git source';
        dependency <'HL-CONTROL-PLATFORM-FLUX-APPLY'> 'Reconciles the selected path'
            from 'Control platform add-ons'::'Flux controllers' to 'Control platform add-ons'::'Kustomization / SOPS';
        dependency <'HL-CONTROL-PLATFORM-KUSTOMIZATION-SOURCE'> 'Uses selected revision'
            from 'Control platform add-ons'::'Kustomization / SOPS' to 'Control platform add-ons'::'GitRepository / approved commit';
    }

    dependency <'HL-CONTROL-APPS-BLOCK-PROFILE'> 'Control database claims use the selected block class'
        from ControlApplicationsReference::'Control application reference placement'
        to 'Basic Control platform reference'::'Control platform add-ons'::'Selected block StorageClass';
    dependency <'HL-VAULT-CLAIMS-CLASS'> 'Both claims use the same qualified class'
        from ControlServicesProductArchitecture::secretService
        to 'Basic Control platform reference'::'Control platform add-ons'::'Selected block StorageClass';
}
