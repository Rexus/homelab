package HomelabFoundationReference {
    private import HomelabLogicalArchitecture::Administrator;
    private import HomelabLogicalArchitecture::ManagementComputer;
    private import PlatformLogicalArchitecture::RetainedRecoveryInputs;
    private import PlatformProductArchitecture::ProxmoxVirtualization;
    private import BootstrapProductArchitecture::BootstrapExecution;
    private import BootstrapProductArchitecture::'Bootstrap execution host realization';
    private import BootstrapLogicalArchitecture::LocalExecutionWorkspace;

    item def AuthorizedSshSessionRequest;
    item def ScopedProxmoxApiRequest;
    port def SshClient {
        out item request : AuthorizedSshSessionRequest;
    }
    port def SshEndpoint {
        in item request : AuthorizedSshSessionRequest;
    }
    port def ProxmoxApiClient {
        out item request : ScopedProxmoxApiRequest;
    }
    port def ProxmoxApiEndpoint {
        in item request : ScopedProxmoxApiRequest;
    }

    part <'HL-FOUNDATION-REFERENCE'> 'Foundation bootstrap reference' {
        ref part <'HL-FOUNDATION-BOOTSTRAP'> bootstrap : BootstrapExecution =
            'Bootstrap execution host realization';
        ref part <'HL-FOUNDATION-OPERATOR'> 'Privileged workstation · console / recovery'
            : Administrator = FoundationLogicalArchitecture::commissioning.administrator {
            port ssh : SshClient;
        }
        ref part <'HL-FOUNDATION-EXECUTOR'> 'Git / Terraform · Ansible / SSH'
            : ManagementComputer = bootstrap.executionRole {
            port ssh : SshEndpoint;
            port api : ProxmoxApiClient;
            ref item <'HL-FOUNDATION-WORKSPACE'> 'Repositories / artifacts · local inputs / state'
                : LocalExecutionWorkspace = bootstrap.executionRole.workspace;
        }
        ref part <'HL-FOUNDATION-PROXMOX'> 'Proxmox API · VM storage · approved templates'
            : ProxmoxVirtualization = PlatformProductArchitecture::virtualization {
            port api : ProxmoxApiEndpoint;
            doc /* Logical control surface for the selected Proxmox platform, VM storage and
                approved template catalog. This reference neither selects additional hosts
                nor commissions a datastore or grants its clients access to another tier. */
        }
        ref item <'HL-FOUNDATION-RECOVERY'> 'Independent recovery inputs · Bootstrap backup / state / keys'
            : RetainedRecoveryInputs =
                FoundationLogicalArchitecture::commissioning.recoveryInputs {
            doc /* Separately retained and qualified for use when the execution host or target
                is unavailable. The preparation path does not install a backup service. */
        }

        flow <'HL-FOUNDATION-AUTHORIZED-SSH'> 'Authorized SSH'
            from 'Privileged workstation · console / recovery'.ssh.request
            to 'Git / Terraform · Ansible / SSH'.ssh.request;
        flow <'HL-FOUNDATION-SCOPED-API'> 'Verified HTTPS · scoped API access'
            from 'Git / Terraform · Ansible / SSH'.api.request
            to 'Proxmox API · VM storage · approved templates'.api.request;

        doc /* Foundation preparation reference sourced from docs/deployment/foundation/README.md
            and docs/deployment/foundation/bootstrap/README.md. Tier 0 owns the reference
            execution and Proxmox control path and retains recovery inputs independently of the
            connected execution environment. An accepted external Linux execution host instead
            needs its approved route to the same API. The execution role may be boot-1 or an
            accepted existing host. The flows show only the initiators and authorized interfaces.
            Approved template publication follows preparation by the authorized owner. */
    }

    dependency <'HL-BOOT1-SSH-BINDING'> 'SSH to bootstrap tools'
        from 'Foundation bootstrap reference'::'Privileged workstation · console / recovery'
        to 'Bootstrap execution host realization'::'boot-1 · manual full clone'::'Approved Linux execution OS'::'Git / Terraform · Ansible / SSH';
    dependency <'HL-BOOT1-API-BINDING'> 'Verified API TLS'
        from 'Bootstrap execution host realization'::'boot-1 · manual full clone'::'Approved Linux execution OS'::'Git / Terraform · Ansible / SSH'
        to 'Foundation bootstrap reference'::'Proxmox API · VM storage · approved templates';
    dependency <'HL-BOOT1-RECOVERY-PATH'> 'Independent recovery stays available'
        from 'Foundation bootstrap reference'::'Privileged workstation · console / recovery'
        to 'Foundation bootstrap reference'::'Independent recovery inputs · Bootstrap backup / state / keys';

    dependency <'HL-BOOT1-FOUNDATION-DETAIL'> 'Realizes either approved Foundation execution path'
        from 'Foundation bootstrap reference' to 'Bootstrap execution host realization';

    dependency <'HL-FOUNDATION-REFERENCE-SCENARIO'>
        from 'Foundation bootstrap reference' to FoundationUseCases::commissionFoundation;
    dependency <'HL-FOUNDATION-REFERENCE-POLICY'>
        from 'Foundation bootstrap reference' to HomelabNetworkPolicy::networkAdmission;
}
