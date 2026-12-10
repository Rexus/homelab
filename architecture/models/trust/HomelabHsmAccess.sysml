package HomelabHsmAccess {
    private import HomelabLogicalArchitecture::RecoveryCustody;
    private import HomelabUsbHsm::UsbAttachment;
    private import HomelabUsbHsm::UsbHsm;
    private import PlatformLogicalArchitecture::ServerEquipment;

    doc /* Optional restricted native PKCS#11 access for an existing application. The two
        providers are a repository reference selection, not a deployed inventory or cluster.
        Sources: docs/03-deployment/stage-02-trust/procedures/pkcs11-remoting.md,
        tier-0/terraform/deployments/hsm/terraform.tfvars.example and
        tier-0/ansible/roles/hsm_remote. The common trust and key custody retain their owners. */

    item def Pkcs11Call {
        doc /* One call to the original approved key using the selected client's authorized
            session. The token serial and key identity select the intended device/object
            and separate authentication applies to the SSH transport and the token. */
    }
    item def Pkcs11Reply {
        doc /* Operation result or explicit failure with the selected key identity. Losing
            the session can leave the result uncertain, so the application owns safe retry
            and reconnect decisions. Remote execution returns a result, not private key bytes. */
    }
    port def PinnedPkcs11Session {
        inout item call : Pkcs11Call;
        inout item reply : Pkcs11Reply;
        doc /* Native p11-kit RPC, carried by SSH to one pinned endpoint per selected session.
            No HTTP signing API, load balancer, automatic replay or cross-device session. */
    }
    part def P11KitApplication {
        port session : PinnedPkcs11Session;
        doc /* Existing application and dedicated service identity on an approved network.
            p11-kit loads the explicitly configured endpoint modules. The client verifies
            the host key and selects the accepted token serial and original key; the
            application remains responsible for authorization and retry of its operations. */
    }
    part def P11KitProviderVm {
        port ssh : PinnedPkcs11Session;
        port usb : UsbAttachment;
        doc /* Restricted SSH endpoint with the supplied account/key and source network
            admission. A forced p11-kit provider uses the configured local USB token.
            The provider cannot choose an arbitrary shell, command or device from a client
            request. The original-key sign/verify check is separate from network reachability. */
    }

    part <'HL-HSM-REMOTE-EXAMPLE'> remoteAccessExample {
        doc /* Alternative explicit endpoint selections for a single authorized client session.
            hsm-1 and hsm-2 are the reference VM names. Their cryptography network interfaces,
            actual source-scoped routes and accepted key, serial and host pins are confirmed
            at the site. The physical hosts and USB devices have independent identities.
            No client VM, replicated key, shared state or failover controller is provisioned
            by choosing the remoting option. The operating guide owns reconnect qualification. */
        ref part <'HL-HSM-REMOTE-CLIENT'> 'Existing application' : P11KitApplication {
            port session : PinnedPkcs11Session :>> P11KitApplication::session;
        }
        part <'HL-HSM-REMOTE-PROVIDER-1'> 'hsm-1' : P11KitProviderVm {
            port ssh : PinnedPkcs11Session :>> P11KitProviderVm::ssh;
            port usb : UsbAttachment :>> P11KitProviderVm::usb;
        }
        part <'HL-HSM-REMOTE-PROVIDER-2'> 'hsm-2' : P11KitProviderVm {
            port ssh : PinnedPkcs11Session :>> P11KitProviderVm::ssh;
            port usb : UsbAttachment :>> P11KitProviderVm::usb;
        }
        ref part <'HL-HSM-REMOTE-HOST-1'> pve01 : ServerEquipment;
        ref part <'HL-HSM-REMOTE-HOST-2'> pve02 : ServerEquipment;
        ref part <'HL-HSM-REMOTE-TOKEN-1'> 'hsm-1-token' : UsbHsm {
            port usb : UsbAttachment :>> UsbHsm::usb;
        }
        ref part <'HL-HSM-REMOTE-TOKEN-2'> 'hsm-2-token' : UsbHsm {
            port usb : UsbAttachment :>> UsbHsm::usb;
        }
        ref part <'HL-HSM-REMOTE-CUSTODY'> 'Offline custody' : RecoveryCustody =
            HomelabLogicalArchitecture::context.homelab.'Offline custody';

        connection <'HL-HSM-REMOTE-SSH-1'> 'Pinned SSH to hsm-1'
            connect 'Existing application'.session to 'hsm-1'.ssh;
        connection <'HL-HSM-REMOTE-SSH-2'> 'Pinned SSH to hsm-2'
            connect 'Existing application'.session to 'hsm-2'.ssh;
        connection <'HL-HSM-REMOTE-USB-1'> 'USB passthrough to pve01 token'
            connect 'hsm-1'.usb to 'hsm-1-token'.usb;
        connection <'HL-HSM-REMOTE-USB-2'> 'USB passthrough to pve02 token'
            connect 'hsm-2'.usb to 'hsm-2-token'.usb;

        allocation <'HL-HSM-REMOTE-PLACEMENT-1'> allocate 'hsm-1' to pve01;
        allocation <'HL-HSM-REMOTE-PLACEMENT-2'> allocate 'hsm-2' to pve02;
        dependency <'HL-HSM-REMOTE-DEVICE-1'> 'USB mapping on pve01' from 'hsm-1-token' to pve01;
        dependency <'HL-HSM-REMOTE-DEVICE-2'> 'USB mapping on pve02' from 'hsm-2-token' to pve02;
        dependency <'HL-HSM-REMOTE-RECOVERY-1'> 'Original key custody for hsm-1'
            from 'hsm-1-token' to 'Offline custody';
        dependency <'HL-HSM-REMOTE-RECOVERY-2'> 'Original key custody for hsm-2'
            from 'hsm-2-token' to 'Offline custody';
        doc /* The recovery dependencies describe separately governed original-key material
            and the accepted public-key record. They do not establish an online custody route
            or a replication recipe. A mismatching original public key prevents reuse of
            that endpoint. The supplied client probe checks each endpoint separately. */
    }

    verification def <'HL-VC-HSM-REMOTE-ACCESS'> assessRestrictedPkcs11Access {
        subject access = remoteAccessExample;
        doc /* Planned commissioning assessment. For each selected endpoint, qualify the
            client account and permitted route, accepted host key, USB token binding,
            approved original public-key identity and permitted sign/verify result. Check
            refusal on rejected identity or key and document how the real client handles
            disconnect and reconnect with an uncertain result. Verify retained recovery
            inputs independently from application state. No site results are available. */
    }
    dependency <'HL-HSM-REMOTE-ASSESSMENT'> 'Assesses the selected remoting reference'
        from assessRestrictedPkcs11Access to remoteAccessExample;
}
