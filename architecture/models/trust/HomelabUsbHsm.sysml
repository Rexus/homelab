package HomelabUsbHsm {
    private import HomelabCapabilityArchitecture::ProtectedLogging;
    private import ScalarValues::Boolean;
    private import ScalarValues::String;
    doc /* Current repository design, traced to the 2026-11-27 USB key services figure
        and docs/08-reference/capabilities/08-cryptography/04-usb-hsm.md. The consumer
        options share a provider contract. No site, token family, key or pool size is selected. */

    port def UsbAttachment;
    item def ProtectedKeyObject {
        doc /* Original private key material remains within the selected device during
            operations. Authorized vendor-native recovery material is separately held.
            The same key purpose, allowed operation and original public identity must
            survive a qualified provider change. No key material or credentials are stored here. */
    }
    item def TokenPermission {
        attribute consumerIdentity : ScalarValues::String;
        attribute operationScopeIdentity : ScalarValues::String;
        doc /* Native device/token/domain capability and credential scope. In the
            raw remote profile, authorization applies to the dedicated token.
            Per-object application policy is a separately qualified boundary. */
    }
    part def <'HL-USB-HSM-DEVICE-TYPE'> UsbHsm {
        port usb : UsbAttachment;
        item keys[0..*] : ProtectedKeyObject;
        item permissions[0..*] : TokenPermission;
        doc /* Local physical USB token. Device permissions and mechanism compatibility
            are qualified for each key consumer. A label does not isolate a key, and a
            second device does not replicate the first device's objects or history. */
    }
    part def UsbProviderHost {
        port usb : UsbAttachment;
        doc /* Middleware executes on the qualified host. A dedicated VM requires the
            actual USB passthrough/host affinity; a bare-metal provider uses a native
            attachment. A YubiHSM connector is local to the provider host. */
    }
    part def <'HL-USB-HSM-MEMBER'> 'Pinned provider member' {
        part <'HL-USB-HSM-HOST'> 'Provider host' : UsbProviderHost;
        part <'HL-USB-HSM-TOKEN'> 'Local USB HSM' : UsbHsm {
            item <'HL-USB-HSM-TOKEN-PERMISSIONS'> 'Token permissions'
                : TokenPermission :>> UsbHsm::permissions;
        }
        connection <'HL-USB-HSM-ATTACHMENT'> 'USB attachment'
            connect 'Provider host'.usb to 'Local USB HSM'.usb;
        doc /* One provider member pairs its own runtime with its own local token.
            Host and token remain distinct, and the token is not virtual storage. */
    }

    part def AuthorizedKeyConsumer {
        doc /* Policy and credentials are scoped to one consumer and its selected key.
            Offline root and online issuer use separate authority. Ordinary application
            jobs receive neither issuer key authority nor device administration. */
    }
    part def <'HL-USB-HSM-ACCESS-PROFILE'> UsbKeyAccessProfile {
        doc /* One active path is selected for each consumer integration. */
    }
    part def <'HL-USB-HSM-DIRECT'> 'Direct PKCS#11' specializes UsbKeyAccessProfile {
        doc /* Trusted application owns policy and session recovery. The supplied remote
            path uses restricted SSH with pinned host keys and a dedicated token per
            authorized consumer. It does not enforce per-object application policy. */
    }
    item def SigningApiRequest {
        attribute requestIdentity : String;
        attribute claimedCallerIdentity : String;
        attribute keyIdentity : String;
        attribute operationIdentity : String;
        doc /* Non-secret request correlation and the exact requested key and operation,
            including the selected version and permitted signing parameters where applicable.
            The requested caller identity alone grants no authority. */
    }
    item def SigningApiPolicyDecision {
        ref item request : SigningApiRequest;
        attribute callerAuthenticated : Boolean;
        attribute authenticatedCallerIdentity[0..1] : String;
        attribute scopedGrantPresent : Boolean;
        attribute grantedCallerIdentity[0..1] : String;
        attribute grantedKeyIdentity[0..1] : String;
        attribute grantedOperationIdentity[0..1] : String;
        attribute permitted : Boolean = if callerAuthenticated and scopedGrantPresent ?
            (authenticatedCallerIdentity == request.claimedCallerIdentity
            and grantedCallerIdentity == authenticatedCallerIdentity
            and grantedKeyIdentity == request.keyIdentity
            and grantedOperationIdentity == request.operationIdentity) else false;
    }
    item def SigningApiSignature {
        ref item request : SigningApiRequest;
        doc /* Opaque signature output for the exact authorized request, verifiable under
            the approved original public key. No private key leaves the provider. */
    }
    enum def SigningApiDisposition { enum refused; enum signed; enum unconfirmed; }
    item def SigningApiOutcome {
        ref item request : SigningApiRequest;
        attribute disposition : SigningApiDisposition;
        ref item signature[0..1] : SigningApiSignature;
    }
    item def SigningApiAuditEvent specializes HomelabTrustAndEvidenceContracts::EvidenceSubmission {
        ref item request : SigningApiRequest;
        attribute disposition : SigningApiDisposition;
        doc /* Correlate the outcome with non-secret request metadata. Intake derives trusted
            producer scope. Neither credentials, message or signature payloads nor private key
            material enter this evidence record. */
    }
    action def AssessSigningApiPolicy {
        in item request : SigningApiRequest;
        out item decision : SigningApiPolicyDecision;
        bind decision.request = request;
        doc /* Authenticate at the selected service boundary and resolve the exact request
            against grants for that actual identity. Failed or stale authentication, absent
            grants and out-of-scope requests each refuse access. */
    }
    action def SignAuthorizedApiRequest {
        in item request : SigningApiRequest;
        in item decision : SigningApiPolicyDecision;
        assert constraint { decision.permitted }
        out item signature[0..1] : SigningApiSignature;
        out item outcome : SigningApiOutcome;
        bind decision.request = request;
        assert constraint {
            if SequenceFunctions::size(signature) == 1 ? signature.request == request else true
        }
        bind outcome.request = request;
        bind outcome.signature = signature;
        attribute disposition : SigningApiDisposition = if SequenceFunctions::size(signature) == 1 ?
            SigningApiDisposition::signed else SigningApiDisposition::unconfirmed;
        bind outcome.disposition = disposition;
        doc /* Use only the qualified provider and expected original key. A missing/wrong
            key, unavailable provider or interrupted call cannot yield confirmed success.
            Reconcile an unknown outcome under the selected retry policy before repeating. */
    }
    action def RefuseSigningApiRequest {
        in item request : SigningApiRequest;
        out item signature[0] : SigningApiSignature;
        out item outcome : SigningApiOutcome;
        bind outcome.request = request;
        bind outcome.signature = signature;
        attribute disposition : SigningApiDisposition = SigningApiDisposition::refused;
        bind outcome.disposition = disposition;
        doc /* Refuse without calling the provider, invoking a fallback key or exposing a signature. */
    }
    action def RecordSigningApiOutcome {
        in item outcome : SigningApiOutcome;
        out item auditEvent : SigningApiAuditEvent;
        bind auditEvent.request = outcome.request;
        bind auditEvent.disposition = outcome.disposition;
    }
    action def HandleSigningApiRequest {
        in item request : SigningApiRequest;
        out item outcome : SigningApiOutcome = if assess.decision.permitted ?
            sign.outcome else refuse.outcome;
        out item audit : SigningApiAuditEvent = recordOutcome.auditEvent;
        action assess : AssessSigningApiPolicy {
            in item :>> request = HandleSigningApiRequest::request;
        }
        action sign : SignAuthorizedApiRequest {
            in item :>> request = HandleSigningApiRequest::request;
            in item :>> decision = HandleSigningApiRequest::assess.decision;
        }
        action refuse : RefuseSigningApiRequest {
            in item :>> request = HandleSigningApiRequest::request;
        }
        action recordOutcome : RecordSigningApiOutcome {
            in item :>> outcome = HandleSigningApiRequest::outcome;
        }
        first start;
        then assess;
        then decide;
        if assess.decision.permitted then sign;
        else refuse;
        first sign;
        then audited;
        first refuse;
        then audited;
        merge audited;
        then recordOutcome;
    }

    part def <'HL-USB-HSM-API'> 'Optional signing API' specializes UsbKeyAccessProfile {
        part <'HL-USB-HSM-API-POLICY'> 'Signing API policy' {
            doc /* Own the effective caller, key and operation grant at the signing API boundary. */
        }
        ref part <'HL-USB-HSM-API-AUDIT'> 'Protected audit logging'
            : ProtectedLogging =
                HomelabLogicalArchitecture::context.homelab.'Operations and recovery'.'Protected logging';
        part <'HL-USB-HSM-API-STATE'> 'Signing API state' {
            doc /* Service state and recovery remain separate from device key custody. */
        }
        action <'HL-USB-HSM-API-HANDLE'> handleRequest : HandleSigningApiRequest;
        flow <'HL-USB-HSM-API-AUDIT-FLOW'> 'Signing API outcome evidence'
            from handleRequest.audit to 'Protected audit logging'.submissions.records;
        doc /* Stage 6 describes an optional OpenBao integration. The initial issuer has
            its own startup and recovery path. Protected outcome forwarding uses the
            selected authenticated audit integration. Any separately classified Control
            write remains subject to its own durable-receipt contract. */
    }
    dependency <'HL-USB-HSM-API-POLICY-USE'> 'Applied signing policy'
        from 'Optional signing API'::handleRequest to 'Optional signing API'::'Signing API policy';
    dependency <'HL-USB-HSM-DIRECT-PROVIDER'> 'Pinned PKCS#11'
        from 'Direct PKCS#11' to 'Pinned provider member';
    dependency <'HL-USB-HSM-API-PROVIDER'> 'Qualified key provider'
        from 'Optional signing API' to 'Pinned provider member';

    part def <'HL-USB-HSM-SERVICES'> 'USB key service integration' {
        ref part <'HL-USB-HSM-CONSUMER'> 'Authorized consumer' : AuthorizedKeyConsumer;
        ref part provider : 'Pinned provider member';
        ref part <'HL-USB-HSM-ALTERNATES'> 'Other pinned members'[0..*] : 'Pinned provider member';
        ref part keyProtection : HomelabCapabilityArchitecture::KeyProtection =
            HomelabLogicalArchitecture::context.homelab.Trust.'Key protection';
        ref part <'HL-USB-HSM-RECOVERY'> 'Offline custody' :
            HomelabLogicalArchitecture::RecoveryCustody =
                HomelabLogicalArchitecture::context.homelab.'Offline custody';
        variation part accessProfile[1] : UsbKeyAccessProfile {
            variant part direct : 'Direct PKCS#11';
            variant part policyApi : 'Optional signing API';
        }
        doc /* Select one path per consumer integration. Additional pinned members are
            optional and only their qualified client/application integration may reconnect.
            A lost session can leave the result uncertain. The initial local issuer and
            offline root are separate paths, with no routine online dependency on each other. */
    }
    dependency <'HL-USB-HSM-CONSUMER-PROFILE'> 'Select one profile'
        from 'USB key service integration'::'Authorized consumer' to UsbKeyAccessProfile;
    dependency <'HL-USB-HSM-INDEPENDENT-RECOVERY'> 'Independent key recovery'
        from 'Pinned provider member' to 'USB key service integration'::'Offline custody';
    dependency <'HL-USB-HSM-API-RECOVERY'> 'Separate API recovery'
        from 'Optional signing API' to 'USB key service integration'::'Offline custody';

    verification def <'HL-VC-USB-SIGNING-API'> assessOptionalSigningApi {
        subject api : 'Optional signing API';
        objective {
            doc /* Planned qualification of scoped requests, outcome evidence and independent
                recovery for a consumer that selects the signing API profile. */
        }
        doc Setup /* Use the selected authenticated consumer, exact key/version and signing
            operation, original public key pin, qualified provider and protected audit route.
            Prepare accepted separate service-state recovery and authorized device custody. */
        doc Exercise /* Confirm the allowed signature against the original key. Exercise
            invalid/expired/revoked credentials, a different caller/key/version/path or
            operation and absence of an approved provider. Confirm each denied request sends
            no provider operation and returns no signature. Correlate request and outcome in
            protected logging without exposing credentials, private keys or payloads. */
        doc Recovery /* In an isolated qualified recovery exercise restore API state and
            mappings separately from vendor-native original-key recovery. Confirm the same
            original public identity, authorization and audit after recovery. Interrupt an
            in-flight request and check outcome reconciliation before any client retry. */
        doc Acceptance /* Record allowed, refused, unavailable and uncertain outcomes with
            only the authorized original key producing a valid signature. Site qualification,
            independent restore and protected audit observations remain open. */
    }
    dependency <'HL-USB-HSM-API-CASE'> from assessOptionalSigningApi
        to 'Optional signing API'::handleRequest;

    doc ImplementationProvenance /* The hsm Terraform root maps usb_devices to Tier 0
        VM inputs; hsm_provider inspects native devices and original key identity.
        hsm_remote configures the separate source-restricted pinned SSH path.
        Candidate API binding: docs/03-deployment/stage-06-secrets/step-11b-openbao.md,
        tier-0/ansible/playbooks/deployment/openbao-signing.yml and the vault role's
        openbao-signing-policy.hcl.j2. tests/test_tier_openbao_signing.py provides
        policy and isolated software-token fixtures. Deployment, real hardware
        qualification and independent recovery evidence remain open. */
}
