package HomelabSystemSpecification {
    use case <'HL-UC-REBUILD-TIER'> rebuildHigherTier : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        doc Goal /* Contain and rebuild a compromised Tier 2 while Tier 0 and Tier 1
            continue to serve their own consumers. Apply the same rule to Tier 0 when
            both higher tiers are unavailable. */
        doc Scenario /* Withdraw the suspect tier's access. Check lower-tier service,
            management and startup paths with independent inputs. Defer optional new
            acquisitions. Rebuild only the authorized scope from accepted sources and
            grant access again only after admission and service checks succeed. */
        doc Refusal /* Missing independent trust, custody, recovery material or authority
            blocks the affected action. Never grant a bypass or recreate lower-tier state. */
    }
    requirement <'HL-REQ-TIER-INDEPENDENCE'> lowerTierOperation : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* When all higher tiers are unavailable, Homelab shall sustain the accepted
                operating functions of each commissioned service in the lower tier, including
                startup and administration, without a required input from a higher tier. */
        }
        doc Scope /* Owner direction, 2026-12-13. Evaluate Tier 0 without 1 and 2, and Tier 1
            without 2. A controlled, deferrable update may cross tiers. Services, state,
            credentials and tools needed to keep operating or start again cannot depend on it.
            Independent restoration has separate requirements and tests. */
    }
    dependency <'HL-REBUILD-OPERATION'> from rebuildHigherTier to lowerTierOperation;
    constraint def <'HL-LOWER-TIER-INPUTS'> IndependentLowerTierInputs {
        in attribute consumer : HomelabLogicalArchitecture::TierKind;
        in attribute dependenciesAccountedFor : ScalarValues::Boolean;
        in attribute requiresTier1 : ScalarValues::Boolean;
        in attribute requiresTier2 : ScalarValues::Boolean;
        doc /* One required path, including every transitive provider. Evaluate use,
            startup, authorized administration and recovery separately. A deferred
            download is outside these paths. Unknown dependencies leave the path open.
            The scope is Tier 0 and Tier 1. This test grants no access. */
        dependenciesAccountedFor and not requiresTier2 and
            ((consumer == HomelabLogicalArchitecture::TierKind::tier0 and not requiresTier1) or
              consumer == HomelabLogicalArchitecture::TierKind::tier1)
    }
    dependency <'HL-OPERATION-INPUT-RULE'> from lowerTierOperation to IndependentLowerTierInputs;
    dependency <'HL-REBUILD-FOUNDATION'> from rebuildHigherTier to HomelabRecoveryRequirements::tier0Recovery;
    dependency <'HL-REBUILD-SHARED'> from rebuildHigherTier to HomelabRecoveryRequirements::tier1Recovery;
    dependency <'HL-REBUILD-STATE'> from rebuildHigherTier to changeStateCustody;
    dependency <'HL-REBUILD-AUTHORITY'> from rebuildHigherTier to changeAuthority;
    dependency <'HL-REBUILD-SUPPLY'> from rebuildHigherTier to maintainSoftware;
    dependency <'HL-REBUILD-CUSTODY'> from rebuildHigherTier
        to HomelabLogicalArchitecture::Homelab::'Offline custody';

    requirement <'HL-REQ-SOLUTION-RIGHTS'> solutionUseRights : SYSMOD::ExtendedRequirement {
        subject project : SYSMOD::Project = HomelabProject::project;
        frame HomelabConcept::stakeholderNeeds;
        require constraint {
            doc /* For each required capability in the reference solution, the project shall
                select a realization whose required features a small business can lawfully
                operate without a mandatory licence or subscription fee. */
        }
        doc Selection /* Owner direction, 2026-12-13. Prefer permissive open source such as MIT.
            Evaluate editions and dependencies together. Separate optional support and operating
            costs. Reassess on a version, licence, feature, scale or substitution change. */
    }
    use case <'HL-UC-VM-LOSS'> continueAfterVmLoss : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        doc Goal /* Keep or regain the affected functions after loss of one VM. */
        doc Scenario /* Identify all affected consumers, start the agreed SLA clock and
            isolate the failed VM. On a redundant service, use the surviving path, preserve
            authority and check the client outcome. Repair or replace the failed member,
            restore any required state and qualify the original protection level. */
        doc Alternative /* A standalone service follows its restore plan with an outage.
            It cannot claim VM redundancy. Escalate a missed deadline or absent safe path.
            Loss of a physical host or a shared provider is a separate failure scenario. */
    }
    dependency <'HL-VM-LOSS-NEED'> from continueAfterVmLoss to HomelabConcept::operationalNeeds;
    dependency <'HL-VM-LOSS-RECOVERY'> from continueAfterVmLoss to HomelabRecoveryRequirements::failureRestoration;
    use case <'HL-UC-HOST-LOSS'> continueAfterHostLoss : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator;
        doc Goal /* Continue accepted cluster and Control service functions after one of the
            three shared physical hosts fails, then repair without losing acknowledged writes. */
        doc Scenario /* Start from healthy independent Lab/Services/Control three-member KaaS,
            one member of each per Proxmox host. A host fails. Surviving cluster quorums, storage
            and service authorities establish safe degraded operation. Clients reconnect/retry
            through accepted endpoints. Keep two members per KaaS until authorized host repair,
            then rejoin/catch up while preserving authoritative state. */
        doc Alternatives /* If quorum, durable replication or safe writer authority is missing,
            stop acknowledging success rather than silently relaxing protection. Retain
            independent bootstrap, backups and seal inputs. Logical Lab failure alone must
            not prevent Control operation or its independent recovery. */
        doc TimingStatus /* Owner accepts a few minutes of automatic failover interruption,
            with zero loss of acknowledged Control writes. Numeric timing bound, service
            inventory, hardware/network/storage qualification and runtime evidence are open. */
    }
    dependency <'HL-HOST-LOSS-WRITES'> from continueAfterHostLoss
        to HomelabRecoveryRequirements::controlWriteDurability;
    dependency <'HL-HOST-LOSS-KAAS'> from continueAfterHostLoss
        to HomelabRecoveryRequirements::kaasHostLoss;
    dependency <'HL-HOST-LOSS-RESTORE'> from continueAfterHostLoss
        to HomelabRecoveryRequirements::failureRestoration;
    use case <'HL-UC-FOUNDATION'> commissionFoundation : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab;
        actor administrator : HomelabLogicalArchitecture::Administrator =
            HomelabLogicalArchitecture::context.Administrators;
        actor executionHost : HomelabLogicalArchitecture::ManagementComputer =
            HomelabLogicalArchitecture::context.'Management computer';
        doc Goal /* Commission Foundation or re-establish accepted Foundation control after
            loss, using the existing management/bootstrap execution role and independent inputs. */
        doc Preconditions /* Select an authorized clean execution/recovery host and accepted
            procedures. Record static addressing, route, independent name resolution and time,
            verified SSH/console recovery, API trust and retained code/state/credential records.
            The bootstrap host's recovery path must remain usable without that host or target. */
        doc Scenario /* Establish scoped management connectivity and accepted time/resolution.
            Verify console/SSH and the selected infrastructure API trust before provisioning.
            Select either approved connected acquisition through a scoped existing route or a
            verified, independently prepared offline bundle. Restore or initialize only the
            explicitly authorized state; retain each tier's existing resource/state ownership.
            Establish the selected Foundation providers and check their accepted handoff before
            commissioning dependent services or retiring temporary acquisition access. */
        doc Alternatives /* Unavailable hosted source control, normal SSO or Tier 2 intake does
            not authorize bypass or recreation of an existing signing identity/state. Use the
            accepted independent path; stop when required inputs, trust or recovery access are
            missing. Offline acquisition is a separate accepted variant, not a claim that every
            subsequent deployment can run without externally prepared inputs. */
        doc Status /* Recovered intended scenario from docs/03-deployment/foundation/bootstrap/
            README.md and step-3e-bootstrap-offline.md, foundation/network/firewall.md and
            docs/08-reference/capabilities/04-hosting/02-provisioning.md. Site provider choices,
            procedures, scopes and observations remain open; no commissioning run is claimed. */
    }
    use case <'HL-UC-UPDATE'> maintainSoftware : SYSMOD::SystemUseCase {
        subject system : HomelabLogicalArchitecture::Homelab = HomelabLogicalArchitecture::context.homelab;
        actor maintainer : HomelabLogicalArchitecture::Administrator = HomelabLogicalArchitecture::context.Administrators;
        doc /* Select a revision, acquire through an approved path, authenticate at the
            consumer and apply only under target-specific change authority. If acquisition
            is unavailable or untrusted, defer that change. Tier 0 and Tier 1 keep their
            existing operating state. Qualify retained software separately for restoration. */
    }
    dependency <'HL-MAINTENANCE-INDEPENDENCE'> from maintainSoftware to lowerTierOperation;
    dependency <'HL-MAINTENANCE-APPROVAL'> from maintainSoftware to changeAuthority;
    requirement <'HL-REQ-TIER0-INDEPENDENCE'> tier0Independence : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* During loss of Tier 2 Software Intake, Homelab shall retain operation of its
                already commissioned Tier 0 Identity service without retrieving Tier 2 software. */
        }
        doc Rationale /* Explicit owner direction, 2026-12-05. Controlled update supply is allowed;
            an operational dependency is not. Service acceptance probes and failure window must be
            agreed for a site before claiming runtime verification. */
    }
    dependency <'HL-UC-GUARDRAIL'> 'Scenario guardrail'
        from maintainSoftware to tier0Independence;
    requirement <'HL-REQ-CHANGE-AUTHORITY'> changeAuthority : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Before a protected infrastructure, template, guest-maintenance or release
                write, Homelab shall enforce a current authenticated authorization bound to the
                exact artifact, configuration/security-profile revision, target, proposed change,
                execution identity and accepted base. An unapproved, expired, changed or replayed
                proposal shall perform no new write outside that authorization. */
        }
        doc SourceStatus /* Recovered accepted authority contract: docs/08-reference/capabilities/
            04-hosting/02-provisioning.md and 10-delivery/04-approval-controls.md. An automated
            in-policy decision is allowed; routine capacity needs no separate manual Tier 0 sizing
            approval. Observing the same completed result is not authority for another execution.
            Product/enforcement selection and actual runtime assessment remain open. */
    }
    requirement <'HL-REQ-CHANGE-STATE'> changeStateCustody : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* During change and reconciliation, Homelab shall retain each scope's original
                tier-owned resource/state bindings, serialize state mutations and permit only its
                one authorized ongoing resource writer. Loss of a request/source/approval service
                or absence of a request shall preserve the last accepted state rather than
                authorize deletion, a competing writer or exposure of protected state/credentials. */
        }
        doc SourceStatus /* Recovered accepted state-custody contract from the provisioning guide
            and 10-delivery/02-controllers.md. Explicit writer handoff fences prior authority;
            recovery/data compatibility and lifecycle authorization remain separate obligations.
            Existing tier-local IaC roots are retained; no implementation or successful test claimed. */
    }
    requirement <'HL-REQ-REUSABLE-TEMPLATES'> reusableGuestTemplates : SYSMOD::ExtendedRequirement {
        subject provider : PlatformLogicalArchitecture::InfrastructureControl;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Homelab shall centrally define, qualify and publish versioned, reusable VM
                templates under Tier 0 authority. For each supported template-based deployment,
                use an approved revision of the applicable OS, protected security baseline
                and common device profile. Reject unapproved, altered or incompatible sources.
                Retain the source identity per guest and apply unique machine identity and
                authorized workload settings separately. */
        }
        doc Rationale /* One maintained baseline reduces duplicated hardening, limits
            configuration drift and avoids rebuilding the common OS for each deployment.
            Compare readiness times and deviations before claiming an improvement. */
    }
    dependency <'HL-REQ-TEMPLATE-ORIGIN'> 'Governs template publication'
        from reusableGuestTemplates to HomelabChangeUseCases::publishPlatformBaseline;
    dependency <'HL-REQ-TEMPLATE-PROTECTION'> 'Preserve protected settings'
        from reusableGuestTemplates to protectedGuestBaseline;
    satisfy reusableGuestTemplates by HomelabLogicalArchitecture::context.homelab.'Shared platform'.Control {
        doc /* Design allocation of responsibility. Site enforcement and acceptance are open. */
    }

    requirement <'HL-REQ-GUEST-BASELINE'> protectedGuestBaseline : SYSMOD::ExtendedRequirement {
        subject system : HomelabLogicalArchitecture::Homelab;
        frame HomelabConcept::operationalNeeds;
        require constraint {
            doc /* Homelab shall permit consuming-tier maintenance of its deployed guests and
                cluster nodes using admitted software/configuration while preventing that
                authority from changing Tier 0's mandatory security/trust/root baseline or
                administering underlying hosts/fabric. Publishing a template shall not itself
                update deployed guests. */
        }
        doc SourceStatus /* Owner-accepted boundary, 2026-12-05; provisioning request contract and
            existing immutable_template/template_refresh are source owners. Exact protected fields,
            admitted profiles/artifacts, credential separation and enforcement need qualification.
            Current broad machine_config_patches and operator outputs do not establish this gate. */
    }
}
