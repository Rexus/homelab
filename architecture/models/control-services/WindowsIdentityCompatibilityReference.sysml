package WindowsIdentityCompatibilityReference {
    private import HomelabCapabilityArchitecture::DirectoryAuthority;
    private import HomelabCapabilityArchitecture::KerberosServiceCompatibility;
    private import HomelabCapabilityArchitecture::WindowsDomainExtension;
    private import HomelabLogicalArchitecture::ExternalClients;
    private import HomelabLogicalArchitecture::IdentityService;

    part def WindowsCompatibilityComparison;

    part <'HL-WINDOWS-COMPATIBILITY-REFERENCE'> 'Windows identity compatibility comparison'
        : WindowsCompatibilityComparison {
        ref part identity : IdentityService = HomelabLogicalArchitecture::context.homelab.Identity;
        ref part <'HL-WINDOWS-PRIMARY-DIRECTORY'> 'Primary FreeIPA directory authority' : DirectoryAuthority =
            identity.Directory;
        ref part <'HL-WINDOWS-CLIENT-SCOPE'> 'Windows clients in scope'[0..1] : ExternalClients
            subsets HomelabLogicalArchitecture::context.Clients;

        ref part <'HL-WINDOWS-KERBEROS-OPTION'> 'Kerberos service interoperability'[0..1]
            : KerberosServiceCompatibility subsets identity.'Windows compatibility' {
            doc /* Qualify access to the exact Kerberos-enabled service under the existing
                directory namespace. The service retains its own authorization policy. */
        }
        ref part <'HL-WINDOWS-DOMAIN-OPTION'> 'Samba AD extension'[0..1]
            : WindowsDomainExtension subsets identity.'Windows compatibility' {
            doc /* A project integration path for selected domain join, domain logon or
                Group Policy. Qualify how user and group identities align with the existing
                authority. Directory ownership and Control startup stay independent. */
        }

        dependency <'HL-WINDOWS-CLIENT-SERVICE'> 'Selected service access'
            from 'Windows clients in scope' to 'Kerberos service interoperability';
        dependency <'HL-WINDOWS-CLIENT-DOMAIN'> 'Domain join, logon or Group Policy'
            from 'Windows clients in scope' to 'Samba AD extension';
        dependency <'HL-WINDOWS-KERBEROS-AUTHORITY'> 'Uses primary Kerberos authority'
            from 'Kerberos service interoperability' to 'Primary FreeIPA directory authority';
        dependency <'HL-WINDOWS-DOMAIN-ALIGNMENT'> 'Identity alignment to qualify'
            from 'Samba AD extension' to 'Primary FreeIPA directory authority';

        doc /* These views follow the existing optional Windows compatibility choice on
            Identity. The two references expose its typed alternatives. Scope follows
            the selected client needs. An accepted deployment, any domain trust and
            the supported mechanism for identity alignment require separate qualification. */
    }

    verification def <'HL-VC-WINDOWS-COMPATIBILITY-MODE'> assessWindowsCompatibilityMode {
        subject comparison : WindowsCompatibilityComparison = 'Windows identity compatibility comparison';
        objective { doc /* Qualify the exact client behavior and boundary of any adopted mode. */ }
        doc Method /* Planned. Record the Windows client and service combinations and the
            selected purpose. For service interoperability, check permitted and refused
            access using the actual primary Kerberos authority and service policy.
            For an extension, check the selected join, logon or Group Policy behavior and
            the accepted identity alignment. For either option, exercise its recovery and
            check primary directory and Control startup while the extension is unavailable.
            Source: docs/08-reference/capabilities/09-identity/01-windows-integration.md. */
    }
}
