package HomelabNetworkPolicy {
    doc /* Logical default-deny contract from the retained networking/firewall guide and
        foundation firewall rollout. No installed rules, addresses, ports, products or
        firewall topology are selected. Tier ownership is independent of protection purpose. */

    enum def NetworkProtectionZone {
        enum internet;
        enum dmz;
        enum services;
        enum control;
        enum fabricManagement;
    }
    enum def ConnectionPurpose {
        enum publishedIngress;
        enum serviceConsumption;
        enum controlledEgress;
        enum privilegedAdministration;
        enum protectedSubmission;
        enum readOnlyMonitoring;
        enum selectedPeers;
    }
    item def NewConnection {
        attribute initiatorIdentity : ScalarValues::String;
        attribute initiatorZone : NetworkProtectionZone;
        attribute listenerIdentity : ScalarValues::String;
        attribute listenerZone : NetworkProtectionZone;
        attribute protocolIdentity : ScalarValues::String;
        attribute addressFamilyIdentity : ScalarValues::String;
        attribute purpose : ConnectionPurpose;
        doc /* Identities are scoped selectors, not addresses or credentials. The receiving
            listener covers the accepted service and port where applicable. A flow's purpose
            describes its intended use. A rule cannot confer the target service's authority. */
    }
    item def AllowedConnection {
        item allowedScope : NewConnection;
        attribute enforcementIdentity : ScalarValues::String;
        attribute policyOwnerIdentity : ScalarValues::String;
        doc /* Bind an approved exception to a real enforcement boundary and owner. Temporary
            exceptions need explicit expiry. The zone matrix directs review, but its cells
            never grant a connection on their own, including between members of one zone. */
    }
    constraint def <'HL-NETWORK-EXACT-ALLOW'> ExactNewConnectionAllowed {
        in item requested : NewConnection;
        in item rule[0..1] : AllowedConnection;
        in attribute ruleCurrentAndAuthorized : ScalarValues::Boolean;
        in attribute scopeEnforcedAtBoundary : ScalarValues::Boolean;

        ruleCurrentAndAuthorized and scopeEnforcedAtBoundary and
            (if SequenceFunctions::size(rule) == 1 ?
                (requested.initiatorIdentity == rule.allowedScope.initiatorIdentity and
                    requested.initiatorZone == rule.allowedScope.initiatorZone and
                    requested.listenerIdentity == rule.allowedScope.listenerIdentity and
                    requested.listenerZone == rule.allowedScope.listenerZone and
                    requested.protocolIdentity == rule.allowedScope.protocolIdentity and
                    requested.addressFamilyIdentity == rule.allowedScope.addressFamilyIdentity and
                    requested.purpose == rule.allowedScope.purpose)
                else false)
    }
    requirement <'HL-REQ-NETWORK-ADMISSION'> networkAdmission : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        require constraint {
            doc /* Homelab shall deny a new connection unless an effective, scoped rule
                authorizes its initiator, listener, protocol, address family and purpose
                at an enforcement point that covers the path. Established replies follow the
                admitted session without opening a new reverse-direction connection. */
        }
        doc Scope /* Published WAN access goes through named ingress listeners and selected
            backends. Approved egress stays on scoped proxy paths; direct bootstrap exceptions
            must expire. Selected service and monitoring paths grant only their declared
            operations. Administrative, host/cluster-peer and authenticated evidence paths
            retain their own principals and boundaries. The observed starter receiver may
            share a management subnet with separate listener policy. Lab membership gives no
            platform or key-provider administration. Offline custody has no connected zone. */
        doc AcceptanceBoundary /* Routed, same-zone, same-subnet and workload-local paths may
            need different enforcement. Cover applicable IPv4 and IPv6, gateway services,
            VPN/NAT exposure and the selected host-only storage/cluster fabric boundary.
            Authorization at the listener remains separate from network admission. */
    }
    dependency <'HL-NETWORK-ADMISSION-CONTRACT'> from networkAdmission to ExactNewConnectionAllowed;
    dependency <'HL-NETWORK-ADMISSION-ENFORCER'>
        from PlatformLogicalArchitecture::PlatformServices::'Network enforcement'
        to networkAdmission;
    dependency <'HL-SERVICE-ACCESS-NETWORK-POLICY'>
        from HomelabServiceAccess::serviceAccessBoundary to networkAdmission;

    verification def <'HL-VC-NETWORK-ADMISSION'> assessNetworkAdmission {
        subject system : HomelabLogicalArchitecture::Homelab;
        objective { verify networkAdmission; }
        doc Method /* Planned scoped firewall/routing inspection and authorized isolated probes. */
        doc Acceptance /* Trace an allowed listener to its intended enforcer and observe the
            matched request and an established reply. Repeat with an unmatched initiator or
            listener, direct egress, new reverse session, same-zone peer and applicable IPv6.
            Confirm public/service access yields no administrative, storage-peer or offline
            custody access. Inspect any temporary access and its expiry observation. Intent or
            configured policy alone does not establish a deployed result. */
    }
}
