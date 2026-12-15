package ProxmoxHostManagementReference {
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::ManagementComputer;
    private import PlatformProductArchitecture::ProxmoxHostRuntime;
    private import PlatformNetworkArchitecture::GuestNetworkSegment;

    item def HostManagementCommand;
    item def HostManagementResult;
    item def LocalHostManagementInputs {
        doc /* Tier 0 inventory, local configuration and approved SSH identity reference.
            The private key remains on the execution host or its approved agent. Actual host
            names, addresses, identities and credentials are owned by the selected site. */
    }
    part def ExistingHostConsole {
        doc /* Accepted independent access to the selected host, such as its existing console or
            GUI shell. This access must work before trusting the new controller SSH path. */
        ref part operator : Administrator;
    }
    port def HostSshClient {
        out item command : HostManagementCommand;
        in item result : HostManagementResult;
    }
    port def HostSshEndpoint {
        in item command : HostManagementCommand;
        out item result : HostManagementResult;
    }

    part def ProxmoxHostManagementPath {
        doc /* Per-host management path. Repeat only across the one or more already installed
            hosts selected in Tier 0 all.children.hypervisors.hosts. This path does not create,
            import or rename a host or select its installed management access. */
    }
    part <'HL-PROXMOX-HOST-MGMT'> 'Tier 0 Proxmox host management' : ProxmoxHostManagementPath {
        ref part <'HL-PROXMOX-HOST-MGMT-CLIENT'> 'boot-1 or approved Linux · Ansible / SSH'
            : ManagementComputer =
                HomelabFoundationReference::'Foundation bootstrap reference'.'Git / Terraform · Ansible / SSH' {
            port hostSsh : HostSshClient;
        }
        ref item <'HL-PROXMOX-HOST-MGMT-INPUTS'> 'Tier 0 inventory · Config and SSH identity'
            : LocalHostManagementInputs;
        ref part <'HL-PROXMOX-HOST-MGMT-TARGET'> 'hypervisors · Selected installed host'
            : ProxmoxHostRuntime {
            port hostSsh : HostSshEndpoint;
            doc /* This represents one eligible existing Proxmox host OS. The scoped inventory
                maps its actual name to a management FQDN resolved by independent DNS or a reviewed
                per-host IP/FQDN override. Use the approved host account and its required privilege. */
        }
        ref part <'HL-PROXMOX-HOST-MGMT-CONSOLE'> 'Independent host console' : ExistingHostConsole {
            ref part :>> operator =
                HomelabFoundationReference::'Foundation bootstrap reference'.'Privileged workstation · console / recovery';
        }
        ref part <'HL-PROXMOX-HOST-MGMT-NETWORK'> 'Host management network' : GuestNetworkSegment =
            PlatformNetworkArchitecture::'Platform network plan'.'Fabric'.'Host management';

        dependency <'HL-PROXMOX-HOST-MGMT-USES-INPUTS'> 'Scoped inventory and local key'
            from 'boot-1 or approved Linux · Ansible / SSH' to 'Tier 0 inventory · Config and SSH identity';
        dependency <'HL-PROXMOX-HOST-MGMT-USES-CONSOLE'> 'Enroll public key · read host fingerprint'
            from 'Independent host console' to 'hypervisors · Selected installed host';
        dependency <'HL-PROXMOX-HOST-MGMT-TRANSPORT'> 'Authorized management transport'
            from 'hypervisors · Selected installed host' to 'Host management network';

        connection <'HL-PROXMOX-HOST-MGMT-SESSION'> 'Authenticated SSH / remote Python'
            connect 'boot-1 or approved Linux · Ansible / SSH'.hostSsh
            to 'hypervisors · Selected installed host'.hostSsh;

        flow <'HL-PROXMOX-HOST-MGMT-SSH'> 'SSH / remote Python'
            from 'boot-1 or approved Linux · Ansible / SSH'.hostSsh.command
            to 'hypervisors · Selected installed host'.hostSsh.command;
        flow <'HL-PROXMOX-HOST-MGMT-RESULT'> 'Host task result'
            from 'hypervisors · Selected installed host'.hostSsh.result
            to 'boot-1 or approved Linux · Ansible / SSH'.hostSsh.result;

        doc /* Source: docs/05-operations/01-hosting/README.md, the Tier 0 example inventory and
            tier-0/ansible/playbooks/proxmox-hosts.yml. The execution role uses its own key identity.
            The independent console establishes the accepted fingerprint and authorizes the public
            key before first use. Check the observed host key and stop on unexpected identity,
            unexpected target or failed authentication. This path uses no provisioning API token. */
    }
    verification def <'HL-VC-PROXMOX-HOST-MGMT'> assessDirectHostManagement {
        subject reference : ProxmoxHostManagementPath = 'Tier 0 Proxmox host management';
        objective { doc /* Verify the accepted controller reaches only the approved host scope. */ }
        doc Method /* Planned. Check the approved controller, per-host inventory bindings,
            accepted account, network access and separately obtained host key. Inspect the
            Ansible graph and require builtin ping to return pong from each intended host using
            the host account. Record SSH and remote Python observations separately from actual
            host changes. Stop on any unexpected target or failed host check. */
    }
    dependency <'HL-PROXMOX-HOST-MGMT-FOUNDATION'> 'Check the prepared Tier 0 controller path'
        from FoundationVerificationCases::assessFoundationBootstrap to assessDirectHostManagement;
}
