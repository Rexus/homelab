# Find a capability

Choose a capability, then open its design, installation or operations. Architecture
describes the completed system; deployment stages describe the order in which the
reference is built. An operations link may cover only part of a capability.

| Capability | Architecture | Deployment | Operations |
| --- | --- | --- | --- |
| Software intake | [Intake design](../reference/capabilities/07-software-intake/README.md) | [Stage 1](../deployment/stage-01-software-intake/README.md) | [Intake operations](../operations/02-software-intake/README.md) |
| Cryptographic trust | [Trust design](../reference/capabilities/08-cryptography/01-certificate-authority.md) | [Stage 2](../deployment/stage-02-trust/README.md) | [Trust operations](../operations/03-cryptography/README.md) |
| Protected logging | [Logging design](../reference/capabilities/11-operations/01-protected-logging.md) | [Stage 3](../deployment/stage-03-logging/README.md) | [Logging operations](../operations/06-resilience/protected-logging.md) |
| Kubernetes | [Kubernetes design](../reference/capabilities/04-hosting/03-kubernetes.md) | [Stage 4](../deployment/stage-04-kubernetes/README.md) | [Kubernetes operations](../operations/01-hosting/kubernetes-and-labs.md) |
| Identity | [Identity design](../reference/capabilities/09-identity/README.md) | [Stage 5](../deployment/stage-05-identity/README.md) | [Identity operations](../operations/04-identity.md) |
| Secrets | [Secrets design](../reference/capabilities/08-cryptography/08-secrets.md) | [Stage 6](../deployment/stage-06-secrets/README.md) | [Secrets operations](../operations/03-cryptography/README.md) |
| Delivery | [Delivery design](../reference/capabilities/10-delivery/README.md) | [Stage 7](../deployment/stage-07-delivery/README.md) | [Delivery operations](../operations/05-delivery.md) |
| Observability | [Observability design](../reference/capabilities/11-operations/03-observability.md) | [Stage 8](../deployment/stage-08-observability/README.md) | [Observability operations](../operations/06-resilience/observability.md) |
| Development platform | [Development design](../reference/capabilities/10-delivery/03-development-platform.md) | [Stage 9](../deployment/stage-09-development/README.md) | [Development operations](../operations/05-delivery.md) |
| Lab environments | [Lab design](../reference/capabilities/04-hosting/04-lab-environments.md) | [Stage 10](../deployment/stage-10-lab-environments/README.md) | [Lab operations](../operations/01-hosting/kubernetes-and-labs.md) |

For the system as a whole, start with the [platform architecture](../reference/capabilities/README.md).
The unnumbered [Foundation](../deployment/foundation/README.md) prepares hosts,
networks, storage, the bootstrap and templates; its supporting design and operating
guides are linked there.
For implementation ownership and code changes, use the [development map](../development/README.md).

[Hardware provider hosts](../deployment/stage-02-trust/step-1b-usb-hsm.md) and optional
[PKCS#11 remoting](../deployment/stage-02-trust/procedures/pkcs11-remoting.md) belong to Cryptographic trust.
They expose qualified key operations, not an application API. The independent
[signing API](../deployment/stage-06-secrets/step-11b-openbao.md) is a separate Stage 6 choice;
neither it nor a different Vault seal is required by the initial PKI/HashiCorp Vault path.
