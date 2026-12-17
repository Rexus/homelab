package GuestProvisioningInputs {
    private import Parts::Part;
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    private import HomelabTierOwnership::ReusableAutomationCode;
    private import HomelabTierOwnership::TierRepositoryScope;
    private import PlatformNetworkArchitecture::GuestNetworkLink;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;
    private import PlatformProductArchitecture::LinuxScsiTemplate;
    private import PlatformProductArchitecture::LinuxVirtualGuest;
    private import PlatformProductArchitecture::TemplateDerivedLinuxGuest;
    private import PlatformProductArchitecture::LocalGuestDiskService;
    private import PlatformProductArchitecture::ProxmoxVirtualNic;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import PlatformProductArchitecture::VirtualGuestDisk;

    item def GuestKeyedRecord { attribute logicalHostKey : String; }
    item def TierHostSelection specializes GuestKeyedRecord {
        doc /* The owning tier supplies the stable Ansible inventory host key and service
            groups. The key stays stable across a deployment environment's name decoration. */
    }
    item def TierGuestAddress specializes GuestKeyedRecord {
        doc /* The owning tier's ordered data group variables supply the address input and
            name decoration. Later top-level mappings replace earlier ones. An address-map
            override supplies the complete map. Exact selected values stay with the tier. */
    }
    item def TierGuestHardware specializes GuestKeyedRecord {
        doc /* The owning tier's Terraform map selects VM or LXC, capacity and overrides.
            Terraform iterates that map. The inventory can include other hosts without
            making them provisioned resources. Provisioning limits and security policy
            remain with Infrastructure Control. */
    }
    item def TierSharedGuestInputs {
        item host : TierHostSelection;
        item address : TierGuestAddress;
    }
    item def SharedGuestProvisioningReferences {
        doc /* Shared distributes reviewed platform and image references. Tier 0 publishes
            approved templates and protected baseline policy. Consumer references do not
            create an applied template, transfer infrastructure privileges or own site inputs. */
    }
    item def ScopedGuestDeploymentInputs {
        attribute logicalHostKey : String;
        item common : TierSharedGuestInputs;
        item hardware : TierGuestHardware;
        assert constraint <'HL-GUEST-INPUT-KEY-CONSISTENCY'> {
            common.host.logicalHostKey == logicalHostKey and
            common.address.logicalHostKey == logicalHostKey and
            hardware.logicalHostKey == logicalHostKey
        }
        doc /* A guest selected for provisioning uses the same scoped key in the inventory,
            address map and hardware map. Key consistency is separate from preview approval,
            safe action authorization, isolation and actual network or provider availability. */
    }
    item def LinuxDeploymentStateBinding {
        attribute owningRepository : String;
        attribute setup : String;
        attribute environment : String;
        attribute originalBackendPath : String;
        doc /* The owning repository selects the setup and environment. The Linux deployment
            wrapper binds its local Terraform backend to that original tier-owned state.
            Physical or private state location, inventory keys and provider credentials
            remain deployment inputs. Shared supplies code without owning these bindings. */
    }
    item def SavedLinuxDeploymentContext {
        attribute reviewedContext : String;
        attribute currentContext : String;
        attribute savedPlanAvailable : Boolean;
        attribute infrastructureAppliedMarkerPresent : Boolean;
        attribute contextMatches : Boolean = reviewedContext == currentContext;
        attribute mayApplySavedPlan : Boolean = contextMatches and savedPlanAvailable and
            not infrastructureAppliedMarkerPresent;
        attribute mayRetryConfigurationOnly : Boolean = contextMatches and infrastructureAppliedMarkerPresent;
        doc /* The private review sidecar identifies the setup, environment, state path,
            ordered inputs and in-scope file hashes. The wrapper compares the complete
            context against those inputs before applying the existing plan or recognizing
            its applied marker. The sidecar carries no plan file digest or live state
            contents. Approval, provider readback and authorized sole writer are separate. */
    }
    item def LinuxInfrastructureAppliedMarker {
        doc /* A local execution checkpoint following successful Terraform apply. The wrapper
            retains the same context and consumes the plan. A matching combined retry skips
            another apply; successful completion of the configuration consumes the checkpoint.
            This checkpoint alone provides no live resource identity or readiness readback. */
    }

    part def TierTerraformGuestProvisioning {
        ref item common : TierSharedGuestInputs;
        ref item hardware : TierGuestHardware;
        ref item sharedReferences : SharedGuestProvisioningReferences;
        doc /* Terraform resolves the selected inventory/address records, environment-specific
            name, applicable network and clone references and target placement. VM and LXC
            have distinct module/resource paths. A provider plan must show the expected
            scoped key, resolved fields and authorized action. */
    }
    part def TierAnsibleGuestConfiguration {
        ref item common : TierSharedGuestInputs;
        doc /* Ansible uses the same inventory and ordered data group vars in the combined
            deployment path. It checks guest readiness before applying the intended recipe.
            The isolated Ansible-only path may use separate private secret inputs.
            Shared roles supply the baseline without taking ownership of tier state. */
    }
    part def GuestProvisioningExample;

    part <'HL-GUEST-INPUTS-LAB-REFERENCE'> 'Lab VM provisioning input example' : GuestProvisioningExample {
        ref part <'HL-GUEST-INPUTS-DELEGATION'> 'Delegated lifecycle boundary' : Part =
            PlatformLogicalArchitecture::'Delegated provisioning';
        ref item <'HL-GUEST-INPUTS-TIER-OWNER'> 'Tier 2 workload owner' : TierRepositoryScope =
            HomelabTierOwnership::'Homelab repository ownership reference'.'Tier 2 / edge and workloads';
        ref item <'HL-GUEST-INPUTS-SHARED-BASELINE'> 'Reusable Shared automation' : ReusableAutomationCode =
            HomelabTierOwnership::'Homelab repository ownership reference'.'Shared execution code';
        item <'HL-GUEST-INPUTS-RECORD'> 'lab-2 illustrative inputs' : ScopedGuestDeploymentInputs {
            attribute :>> logicalHostKey = "lab-2";
            item <'HL-GUEST-INPUTS-COMMON'> 'One inventory and ordered data vars' : TierSharedGuestInputs
                :>> ScopedGuestDeploymentInputs::common {
                item <'HL-GUEST-INPUTS-INVENTORY'> 'Inventory host entry' : TierHostSelection
                    :>> TierSharedGuestInputs::host;
                item <'HL-GUEST-INPUTS-ADDRESS'> 'Address data entry' : TierGuestAddress
                    :>> TierSharedGuestInputs::address;
            }
            item <'HL-GUEST-INPUTS-HARDWARE'> 'Terraform hardware entry' : TierGuestHardware
                :>> ScopedGuestDeploymentInputs::hardware;
            bind 'One inventory and ordered data vars'.'Inventory host entry'.logicalHostKey = logicalHostKey;
            bind 'One inventory and ordered data vars'.'Address data entry'.logicalHostKey = logicalHostKey;
            bind 'Terraform hardware entry'.logicalHostKey = logicalHostKey;
        }
        item <'HL-GUEST-INPUTS-PLATFORM-REFERENCES'> 'Shared platform and image references'
            : SharedGuestProvisioningReferences;
        part <'HL-GUEST-INPUTS-TERRAFORM'> 'Tier 2 Terraform provisioning' : TierTerraformGuestProvisioning {
            ref item :>> common = 'lab-2 illustrative inputs'.'One inventory and ordered data vars';
            ref item :>> hardware = 'lab-2 illustrative inputs'.'Terraform hardware entry';
            ref item :>> sharedReferences = 'Shared platform and image references';
        }
        part <'HL-GUEST-INPUTS-ANSIBLE'> 'Tier 2 Ansible guest configuration' : TierAnsibleGuestConfiguration {
            ref item :>> common = 'lab-2 illustrative inputs'.'One inventory and ordered data vars';
        }
        part <'HL-GUEST-INPUTS-VM'> 'lab-2 · guide example' : TemplateDerivedLinuxGuest {
            ref item :>> sourceTemplate = 'Lab VM provisioning input example'.'Approved Linux clone source';
            part <'HL-GUEST-INPUTS-NIC'> 'VirtIO NIC' : ProxmoxVirtualNic :>> LinuxVirtualGuest::nic {
                port attachment : GuestNetworkLink :>> ProxmoxVirtualNic::attachment;
            }
            part <'HL-GUEST-INPUTS-DISK'> 'scsi0 · OS disk' : VirtualGuestDisk :>> LinuxVirtualGuest::bootDisk;
        }
        item <'HL-GUEST-INPUTS-TEMPLATE'> 'Approved Linux clone source' : LinuxScsiTemplate;
        ref part <'HL-GUEST-INPUTS-PROXMOX'> 'Proxmox virtual execution' : ProxmoxVirtualization =
            PlatformProductArchitecture::virtualization;
        ref part <'HL-GUEST-INPUTS-LOCAL-DISK'> 'Proxmox local guest disks' : LocalGuestDiskService =
            PlatformProductArchitecture::virtualization.'Local guest disks';
        ref part <'HL-GUEST-INPUTS-NETWORK'> 'Application services guide network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Services'.'Application services' {
            port guests : GuestNetworkLink :>> GuestNetworkSegment::guests;
        }
        item <'HL-GUEST-LINUX-STATE'> 'Original tier and environment state' : LinuxDeploymentStateBinding;
        item <'HL-GUEST-LINUX-REVIEWED-PLAN'> 'Saved plan and review context' : SavedLinuxDeploymentContext;
        item <'HL-GUEST-LINUX-APPLIED-CONTEXT'> 'Infrastructure applied checkpoint'[0..1]
            : LinuxInfrastructureAppliedMarker;
        dependency <'HL-GUEST-LINUX-TF-STATE'> 'Uses the original state binding'
            from 'Tier 2 Terraform provisioning' to 'Original tier and environment state';
        dependency <'HL-GUEST-LINUX-STATE-OWNER'> 'Owned by this tier'
            from 'Original tier and environment state' to 'Tier 2 workload owner';
        dependency <'HL-GUEST-LINUX-TF-PLAN'> 'Matches reviewed context'
            from 'Tier 2 Terraform provisioning' to 'Saved plan and review context';
        dependency <'HL-GUEST-LINUX-PLAN-STATE'> 'Names backend path'
            from 'Saved plan and review context' to 'Original tier and environment state';
        dependency <'HL-GUEST-LINUX-APPLIED-PLAN'> 'Retains context after apply'
            from 'Infrastructure applied checkpoint' to 'Saved plan and review context';
        dependency <'HL-GUEST-LINUX-ANSIBLE-RETRY'> 'Enables configuration-only retry'
            from 'Tier 2 Ansible guest configuration' to 'Infrastructure applied checkpoint';

        dependency <'HL-GUEST-INPUTS-AUTHORITY'> 'Uses the delegated boundary'
            from 'Tier 2 Terraform provisioning' to 'Delegated lifecycle boundary';
        dependency <'HL-GUEST-INPUTS-OWNER-BINDING'> 'Input authority'
            from 'lab-2 illustrative inputs' to 'Tier 2 workload owner';
        dependency <'HL-GUEST-INPUTS-TF-COMMON'> 'Resolves identity and address'
            from 'Tier 2 Terraform provisioning' to 'lab-2 illustrative inputs'::'One inventory and ordered data vars';
        dependency <'HL-GUEST-INPUTS-ANSIBLE-COMMON'> 'Reads the same guest inputs'
            from 'Tier 2 Ansible guest configuration' to 'lab-2 illustrative inputs'::'One inventory and ordered data vars';
        dependency <'HL-GUEST-INPUTS-TF-HARDWARE'> 'Resolves capacity and provider inputs'
            from 'Tier 2 Terraform provisioning' to 'lab-2 illustrative inputs'::'Terraform hardware entry';
        dependency <'HL-GUEST-INPUTS-TF-SHARED'> 'Uses reviewed Shared catalog references'
            from 'Tier 2 Terraform provisioning' to 'Shared platform and image references';
        dependency <'HL-GUEST-INPUTS-ANSIBLE-BASELINE'> 'Runs the Shared baseline'
            from 'Tier 2 Ansible guest configuration' to 'Reusable Shared automation';
        dependency <'HL-GUEST-INPUTS-ANSIBLE-TARGET'> 'Configures the ready guest'
            from 'Tier 2 Ansible guest configuration' to 'lab-2 · guide example';
        dependency <'HL-GUEST-INPUTS-TF-TARGET'> 'Plans VM by the stable key'
            from 'Tier 2 Terraform provisioning' to 'lab-2 · guide example';
        dependency <'HL-GUEST-INPUTS-VM-HOST'> 'Consumes Proxmox virtual execution'
            from 'lab-2 · guide example' to 'Proxmox virtual execution';
        dependency <'HL-GUEST-INPUTS-VM-CLONE'> 'Clones from the accepted Linux source'
            from 'lab-2 · guide example' to 'Approved Linux clone source';
        dependency <'HL-GUEST-INPUTS-VM-DISK'> 'Uses local guest disk backing'
            from 'lab-2 · guide example'::'scsi0 · OS disk' to 'Proxmox local guest disks';
        connection <'HL-GUEST-INPUTS-VM-NIC'> 'Attaches to the guide network'
            connect 'lab-2 · guide example'.'VirtIO NIC'.attachment to 'Application services guide network'.guests;
        doc Source /* M106 adding-service guide adds lab-2 to its inventory, platform_host_ips,
            and vm_instances. The starter has lab-1 (VM) and util-1 (LXC). This example selects the
            guide's Application services attachment and local storage class. Require the site
            network isolation, effective datastore/host and authorization before any use.
            It is a standalone workload guest; Lab KaaS member placement is separately owned. */
    }

    verification def <'HL-VC-GUEST-INPUTS-RESOLUTION'> assessTierGuestInputResolution {
        subject reference : GuestProvisioningExample = 'Lab VM provisioning input example';
        objective { doc /* Check consistent host keys, data overlay precedence, and use of
            the intended VM module and baseline recipe. */ }
        doc Method /* tests/test_tier_inventory_tools.py compares native Terraform and
            Ansible resolution for starter keys in an isolated generated collection.
            Add the illustrative lab-2 and mismatched-key cases to a local fixture before
            treating this example's resolution as verified. Review its non-mutating plan
            and confirm the selected original state and authorized writer separately.
            Site/provider observations are pending. */
    }
    verification def <'HL-VC-GUEST-LINUX-STATE-HANDOFF'> assessLinuxGuestDeploymentStateHandoff {
        subject reference : GuestProvisioningExample = 'Lab VM provisioning input example';
        objective { doc /* Verify the Linux saved-plan branch keeps the original owning-tier
            backend, refuses a context change, and resumes only configuration after an
            interrupted Ansible run with an accepted infrastructure checkpoint. */ }
        doc Method /* Use isolated Bash command fixtures from tests/test_tier_ci_execution.py.
            Check actual backend arguments for separate tier/setup/environment selections;
            refuse a changed selection or tracked input, and prevent second apply on matching
            combined retry. For commissioning, independently observe the intended original
            Terraform bindings and runtime guest identity, then read the ready guest over its
            approved SSH/Python path. Do not treat the marker or operator record as readback.
            Existing source fixtures use command doubles; target and sole-writer evidence
            remain planned. Other deployment entry points have their own authority contracts. */
    }
    dependency <'HL-GUEST-LINUX-VERIFY-STATE'> from assessLinuxGuestDeploymentStateHandoff
        to HomelabChangeVerification::assessChangeStateCustody;
    dependency <'HL-GUEST-LINUX-VERIFY-INPUTS'> from assessLinuxGuestDeploymentStateHandoff
        to assessTierGuestInputResolution;

    dependency <'HL-GUEST-INPUTS-LAB-USE-CASE'> 'Refines the approved Lab lifecycle path'
        from 'Lab VM provisioning input example' to HomelabLabEnvironmentSpecification::useIsolatedLab;
    dependency <'HL-GUEST-INPUTS-STATE-CUSTODY'> 'Uses the owning-tier state contract'
        from assessTierGuestInputResolution to HomelabChangeVerification::assessChangeStateCustody;
}
