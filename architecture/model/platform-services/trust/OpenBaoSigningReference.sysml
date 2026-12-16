package OpenBaoSigningReference {
    private import HomelabLogicalArchitecture::RecoveryCustody;
    private import HomelabUsbHsm::SigningApiOutcome;
    private import HomelabUsbHsm::SigningApiRequest;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxGuestOperatingSystem;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::VirtualGuestDisk;
    private import ScalarValues::Boolean;
    private import ScalarValues::Integer;

    doc /* Stage 6 step 11b reference deployment for an optional independent signing API.
        This Tier 0 service has its own lifecycle, Raft state, seal inputs and snapshots.
        The existing HashiCorp Vault authority retains its own original state and custody. */

    port def OpenBaoApiExchange {
        inout item request : SigningApiRequest;
        inout item outcome : SigningApiOutcome;
        doc /* The private TLS endpoint serves approved clients. The selected ingress must
            preserve the source identity used by the bounded client rule. Certificate login,
            key/version and operation authorization remain with the API. */
    }
    part def OpenBaoSigningClient { port api : OpenBaoApiExchange; }
    part def PrivateSigningEndpoint {
        port clients : OpenBaoApiExchange;
        port selectedMember : OpenBaoApiExchange;
        doc /* Existing independently qualified endpoint. The installer does not create
            a load balancer or select fallback routing. Confirm the trusted proxy/source
            path and actual member reachability during site acceptance. */
    }

    part def OpenBaoExternalKeyDomain {
        ref part acceptedProviders[1..*] : HomelabUsbHsm::'Pinned provider member';
        doc /* Use the qualified YubiHSM 2 or PicoHSM profile and pinned original key
            identities. One selected backend may be used. Multiple backends require
            their own same-key and provider failover acceptance. Raft does not copy keys. */
    }
    part def OpenBaoPkcs11Client;
    part def NativeOpenBaoProviderClient specializes OpenBaoPkcs11Client {
        doc /* The installer qualifies the approved native library under the OpenBao
            service identity. A chosen local USB mapping is a separate Terraform input. */
    }
    part def PinnedOpenBaoRemotingClient specializes OpenBaoPkcs11Client {
        doc /* Each observed member uses the accepted restricted remoting route with
            scoped client credentials and a pinned provider. Follow HomelabHsmAccess
            for the separately qualified provider host and physical USB token. */
    }
    dependency <'HL-OPENBAO-PINNED-REMOTE-PROFILE'> 'Reuses the restricted PKCS#11 client contract'
        from PinnedOpenBaoRemotingClient to HomelabHsmAccess::P11KitApplication;

    item def OpenBaoRaftState;
    part def LocalOpenBaoRaftFilesystem {
        item originalState : OpenBaoRaftState;
        ref part selectedGuestDisk : VirtualGuestDisk;
        ref part diskProvider : LocalGuestDiskService;
        doc /* One local filesystem per member. The member root filesystem or an explicitly
            selected extra data disk can provide it. Read back the actual backing and refuse
            a NAS live-data path. NAS is an independent snapshot destination. */
    }
    part def OpenBaoServer {
        port api : OpenBaoApiExchange;
        ref part keyDomain : OpenBaoExternalKeyDomain;
        ref item originalRaftState : OpenBaoRaftState;
        variation part pkcs11Client[1] : OpenBaoPkcs11Client {
            variant part nativeProvider : NativeOpenBaoProviderClient;
            variant part pinnedRemoting : PinnedOpenBaoRemotingClient;
        }
        doc /* Install accepted OpenBao and its PKCS#11 KMS plugin as a native systemd service.
            The installer leaves the first-use instance sealed. Authorized operators perform
            the independent Shamir ceremony. The API role uses the plugin only for an
            approved provider/key and scoped operation. Member inputs select the profile
            through openbao_hsm_client_mode and qualify actual access before activation. */
    }
    part def OpenBaoGuestOS specializes LinuxGuestOperatingSystem {
        part openBao : OpenBaoServer;
    }
    part def OpenBaoSigningGuest specializes LinuxVirtualGuest {
        part linux : OpenBaoGuestOS :>> LinuxVirtualGuest::linux;
        part localRaft : LocalOpenBaoRaftFilesystem;
        ref part execution : ProxmoxVirtualization;
        bind linux.openBao.originalRaftState = localRaft.originalState;
    }
    part def OpenBaoSigningAuthority specializes HomelabUsbHsm::'Optional signing API' {
        ref part memberServers[1..*] : OpenBaoServer;
        doc /* One policy and signing authority over the selected member servers. Each
            native server has its own process, HSM client and original member state. */
    }

    part def IndependentOpenBaoSnapshotRepository {
        doc /* Existing independent signing-service repository and retained original Shamir
            material, versioned configuration, TLS, accepted binary/plugin and public pins.
            Use a separate input and repository identity from original Vault. A snapshot
            captures encrypted service state and key mappings. Vendor key recovery is a
            separately authorized path. Snapshot access and Shamir share custody remain
            separately governed. Keep recovery material with its authorized custodian. */
    }
    part def OpenBaoDeploymentProfile {
        attribute voterCount : Integer;
        attribute learningOnly : Boolean;
        part voters[voterCount] : OpenBaoSigningGuest;
        assert constraint <'HL-OPENBAO-VOTER-PROFILE'> {
            (learningOnly and voterCount == 1) or (not learningOnly and voterCount == 3)
        }
        doc /* The signing role accepts exactly three declared voting identities, or one in
            an explicitly selected learning scope. Count alone establishes no fault tolerance. */
    }
    part def ThreeVoterOpenBaoProfile specializes OpenBaoDeploymentProfile {
        attribute :>> voterCount = 3;
        attribute :>> learningOnly = false;
    }
    part def OneVoterOpenBaoLearningProfile specializes OpenBaoDeploymentProfile {
        attribute :>> voterCount = 1;
        attribute :>> learningOnly = true;
        doc /* Learning mode has no HA claim. It is an alternative input profile and does not
            add a voter to the three-member environment. */
    }
    variation part <'HL-OPENBAO-DEPLOYMENT-OPTIONS'> deploymentProfile[0..1] : OpenBaoDeploymentProfile {
        variant part threeVoters : ThreeVoterOpenBaoProfile;
        variant part learning : OneVoterOpenBaoLearningProfile;
    }

    part <'HL-OPENBAO-REFERENCE'> 'Independent OpenBao signing reference' : ThreeVoterOpenBaoProfile {
        ref part <'HL-OPENBAO-CLIENTS'> 'Authorized callers' : OpenBaoSigningClient;
        ref part <'HL-OPENBAO-ENDPOINT'> 'Existing private signing endpoint' : PrivateSigningEndpoint;
        part <'HL-OPENBAO-AUTHORITY'> 'OpenBao signing API' : OpenBaoSigningAuthority;
        part <'HL-OPENBAO-BAO-1'> 'bao-1' : OpenBaoSigningGuest subsets voters {
            part <'HL-OPENBAO-RAFT-1'> localRaft : LocalOpenBaoRaftFilesystem :>> OpenBaoSigningGuest::localRaft;
        }
        part <'HL-OPENBAO-BAO-2'> 'bao-2' : OpenBaoSigningGuest subsets voters {
            part <'HL-OPENBAO-RAFT-2'> localRaft : LocalOpenBaoRaftFilesystem :>> OpenBaoSigningGuest::localRaft;
        }
        part <'HL-OPENBAO-BAO-3'> 'bao-3' : OpenBaoSigningGuest subsets voters {
            part <'HL-OPENBAO-RAFT-3'> localRaft : LocalOpenBaoRaftFilesystem :>> OpenBaoSigningGuest::localRaft;
        }
        part :>> voters = ('bao-1', 'bao-2', 'bao-3');
        ref part <'HL-OPENBAO-HSM-DOMAIN'> 'Qualified HSM key domain' : OpenBaoExternalKeyDomain;
        ref part <'HL-OPENBAO-NETWORK'> 'Cryptographic services' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Control'.'Cryptographic services';
        ref part <'HL-OPENBAO-PROXMOX'> 'Proxmox execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-OPENBAO-LOCAL-DISKS'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-OPENBAO-SNAPSHOT-REPOSITORY'> 'Independent signing snapshots'
            : IndependentOpenBaoSnapshotRepository;
        ref part <'HL-OPENBAO-OFFLINE-CUSTODY'> 'Offline original HSM key custody' : RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody';
        bind 'OpenBao signing API'.memberServers = voters.linux.openBao;
        bind voters.linux.openBao.keyDomain = 'Qualified HSM key domain';
        bind voters.localRaft.diskProvider = 'Proxmox local guest disks';
        bind voters.execution = 'Proxmox execution';

        connection <'HL-OPENBAO-API-HTTPS'> 'Verified TLS and scoped access'
            connect 'Authorized callers'.api to 'Existing private signing endpoint'.clients;
        connection <'HL-OPENBAO-ROUTE-1'> 'Eligible API member 1'
            connect 'Existing private signing endpoint'.selectedMember to 'bao-1'.linux.openBao.api;
        connection <'HL-OPENBAO-ROUTE-2'> 'Eligible API member 2'
            connect 'Existing private signing endpoint'.selectedMember to 'bao-2'.linux.openBao.api;
        connection <'HL-OPENBAO-ROUTE-3'> 'Eligible API member 3'
            connect 'Existing private signing endpoint'.selectedMember to 'bao-3'.linux.openBao.api;
        connection <'HL-OPENBAO-NIC-1'> 'bao-1 attachment to cryptography'
            connect 'bao-1'.nic.attachment to 'Cryptographic services'.guests;
        connection <'HL-OPENBAO-NIC-2'> 'bao-2 attachment to cryptography'
            connect 'bao-2'.nic.attachment to 'Cryptographic services'.guests;
        connection <'HL-OPENBAO-NIC-3'> 'bao-3 attachment to cryptography'
            connect 'bao-3'.nic.attachment to 'Cryptographic services'.guests;
        dependency <'HL-OPENBAO-KEY-CALLS'> 'Uses approved PKCS#11 provider'
            from 'OpenBao signing API' to 'Qualified HSM key domain';
        dependency <'HL-OPENBAO-SNAPSHOT-CUSTODY'> 'Preserve original signing state'
            from 'OpenBao signing API' to 'Independent signing snapshots';
        dependency <'HL-OPENBAO-KEY-CUSTODY'> 'Vendor-native original key recovery'
            from 'Qualified HSM key domain' to 'Offline original HSM key custody';
        allocation <'HL-OPENBAO-API-AUTHORITY'> 'Realizes the existing scoped signing behavior' allocate
            'OpenBao signing API'.handleRequest to 'OpenBao signing API';
        doc /* Reference member names come from the separate signing environment. Observe
            each accepted ingress route, exact Proxmox placement, local Raft datastore and
            per-member provider configuration. An already accepted independent API can enter
            at Stage 6 action 4 without provisioning guests with this repository. */
    }
    dependency <'HL-OPENBAO-PROXMOX-BACKING'> 'Uses selected Proxmox execution'
        from 'Independent OpenBao signing reference' to 'Independent OpenBao signing reference'::'Proxmox execution';
    dependency <'HL-OPENBAO-DISK-BACKING'> 'Each member uses local guest backing'
        from 'Independent OpenBao signing reference' to 'Independent OpenBao signing reference'::'Proxmox local guest disks';

    verification def <'HL-VC-OPENBAO-DEPLOYMENT'> assessIndependentOpenBaoDeployment {
        subject deployment : ThreeVoterOpenBaoProfile = 'Independent OpenBao signing reference';
        objective { doc /* Qualify the selected independent signing service placement and observed health. */ }
        doc Method /* Planned. Check the distinct signing state and inputs, approved runtime
            and plugin identities, each guest NIC, local Raft filesystem, host/data placement,
            private TLS and restricted source identity; inspect actual named voters, one leader,
            native Autopilot health and configured file/stdout audit before use. For the selected
            three-voter branch require actual reported failure tolerance of at least one.
A host-loss claim additionally requires observed independent physical failure
domains and authorized end-to-end fault acceptance. */
        doc Acceptance /* Record allowed/refused signing and same-original-key evidence with
            the existing signing API case. Qualify affected member and hardware-recovery paths
            separately. Demonstrate isolated matching-version snapshot restore and original-key
            recovery under their own authorizations before discussing operational resilience. */
        doc Source /* Stage 6 step-11b-openbao.md, tier-0/terraform/deployments/vault/main.tf,
            tier-0/ansible/playbooks/deployment/openbao-signing.yml and the vault role's
            openbao.yml, openbao-signing-inputs.yml and openbao-signing.yml. */
    }
    dependency <'HL-OPENBAO-SIGNING-VERIFICATION'> 'Use scoped signing and original-key evidence'
        from assessIndependentOpenBaoDeployment to HomelabUsbHsm::assessOptionalSigningApi;
    dependency <'HL-OPENBAO-INDEPENDENT-RECOVERY'> 'Use independent Tier 0 recovery evidence'
        from assessIndependentOpenBaoDeployment to HomelabRecoveryVerificationCases::assessTier0Recovery;
}
