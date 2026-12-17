package RestorationMilestoneProbe {
    private import HomelabRecoveryRequirements::AssessRestoration;
    private import HomelabRecoveryRequirements::MilestoneEvidence;
    private import HomelabRecoveryRequirements::MilestoneVerdict;
    private import HomelabRecoveryRequirements::JointVerdict;
    private import HomelabRecoveryRequirements::RestorationVerdict;

    doc /* Synthetic seconds and observations only. An unresolved milestone must
        remain distinguishable from a proven miss and from a met target. */
    item exampleTerms : HomelabRecoveryRequirements::RestorationSla {
        attribute :>> revision = "test only";
        attribute :>> startEvent = "synthetic fault";
        attribute :>> serviceDeadlineSeconds = 30;
        attribute :>> protectionDeadlineSeconds = 300;
    }
    item examplePlan : HomelabRecoveryRequirements::FailureRestorationPlan {
        attribute :>> scenario = "synthetic host loss";
        attribute :>> affectedService = "example service";
        attribute :>> responsibleOwner = "test owner";
        attribute :>> procedure = "test recovery";
        attribute :>> serviceProbe = "test transaction";
        attribute :>> protectionProbe = "test membership";
        ref item :>> sla = exampleTerms;
    }
    item serviceReturn : MilestoneEvidence {
        attribute :>> affectedService = examplePlan.affectedService;
        attribute :>> slaRevision = exampleTerms.revision;
        attribute :>> probe = examplePlan.serviceProbe;
        attribute :>> startEventIdentity = "event-A";
        attribute :>> verified = true;
        attribute :>> elapsedSeconds = 30;
        attribute :>> stillOutstanding = false;
        attribute :>> priorMiss = false;
    }
    item protectionReturn : MilestoneEvidence {
        attribute :>> affectedService = examplePlan.affectedService;
        attribute :>> slaRevision = exampleTerms.revision;
        attribute :>> probe = examplePlan.protectionProbe;
        attribute :>> startEventIdentity = "event-A";
        attribute :>> verified = true;
        attribute :>> elapsedSeconds = 300;
        attribute :>> stillOutstanding = false;
        attribute :>> priorMiss = false;
    }
    item otherIncident : MilestoneEvidence {
        attribute :>> affectedService = examplePlan.affectedService;
        attribute :>> slaRevision = exampleTerms.revision;
        attribute :>> probe = examplePlan.protectionProbe;
        attribute :>> startEventIdentity = "event-B";
        attribute :>> verified = true;
        attribute :>> elapsedSeconds = 300;
        attribute :>> stillOutstanding = false;
        attribute :>> priorMiss = false;
    }
    item otherService : MilestoneEvidence {
        attribute :>> startEventIdentity = "event-A";
        attribute :>> affectedService = "another service";
        attribute :>> slaRevision = exampleTerms.revision;
        attribute :>> probe = examplePlan.serviceProbe;
        attribute :>> verified = true;
        attribute :>> elapsedSeconds = 12;
        attribute :>> stillOutstanding = false;
        attribute :>> priorMiss = false;
    }
    action bothOnTime : AssessRestoration {
        in item :>> plan = examplePlan;
        in attribute :>> approvedPlanAndSla = true;
        in attribute :>> startEventIdentity = "event-A";
        in attribute :>> clockSeconds = 310;
        in item :>> service = serviceReturn;
        in item :>> protection = protectionReturn;
    }
    action wrongOrigin : AssessRestoration {
        in item :>> plan = examplePlan;
        in attribute :>> approvedPlanAndSla = true;
        in attribute :>> startEventIdentity = "event-A";
        in attribute :>> clockSeconds = 310;
        in item :>> service = serviceReturn;
        in item :>> protection = otherIncident;
    }

    item unassigned : HomelabRecoveryRequirements::FailureRestorationPlan {
        attribute :>> scenario = examplePlan.scenario;
        attribute :>> affectedService = examplePlan.affectedService;
        attribute :>> responsibleOwner = "";
        attribute :>> procedure = examplePlan.procedure;
        attribute :>> serviceProbe = examplePlan.serviceProbe;
        attribute :>> protectionProbe = examplePlan.protectionProbe;
        ref item :>> sla = exampleTerms;
    }

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if MilestoneVerdict(true, 30, true, 30, false, 40, false) == RestorationVerdict::met ? 1 else 0) +
            (if MilestoneVerdict(true, 0, true, 0, false, 40, false) == RestorationVerdict::met ? 2 else 0) +
            (if MilestoneVerdict(true, 30, true, 31, false, 40, false) == RestorationVerdict::missed ? 4 else 0) +
            (if MilestoneVerdict(true, 30, false, 0, true, 30, false) == RestorationVerdict::open ? 8 else 0) +
            (if MilestoneVerdict(true, 30, false, 0, true, 31, false) == RestorationVerdict::missed ? 16 else 0) +
            (if MilestoneVerdict(true, 30, false, 0, false, 31, false) == RestorationVerdict::open ? 32 else 0) +
            (if MilestoneVerdict(false, 30, true, 15, false, 40, false) == RestorationVerdict::open ? 64 else 0) +
            (if MilestoneVerdict(true, -1, true, 15, false, 40, false) == RestorationVerdict::open ? 128 else 0) +
            (if MilestoneVerdict(true, 30, true, -1, false, 40, false) == RestorationVerdict::open ? 256 else 0) +
            (if MilestoneVerdict(true, 30, false, 0, true, -1, false) == RestorationVerdict::open ? 512 else 0) +
            (if MilestoneVerdict(true, 30, true, 20, false, 40, true) == RestorationVerdict::missed ? 1024 else 0) +
            (if MilestoneVerdict(true, 30, true, 30, true, 30, false) == RestorationVerdict::open ? 2048 else 0) +

            (if JointVerdict(RestorationVerdict::met, RestorationVerdict::met, true) ==
                RestorationVerdict::met ? 4096 else 0) +
            (if JointVerdict(RestorationVerdict::met, RestorationVerdict::met, false) ==
                RestorationVerdict::open ? 8192 else 0) +
            (if JointVerdict(RestorationVerdict::missed, RestorationVerdict::open, false) ==
                RestorationVerdict::missed ? 16384 else 0) +
            (if JointVerdict(RestorationVerdict::open, RestorationVerdict::missed, false) ==
                RestorationVerdict::missed ? 32768 else 0) +
            (if JointVerdict(RestorationVerdict::met, RestorationVerdict::missed, true) ==
                RestorationVerdict::missed ? 65536 else 0) +
            (if JointVerdict(RestorationVerdict::open, RestorationVerdict::met, true) ==
                RestorationVerdict::open ? 131072 else 0) +

            (if bothOnTime.serviceVerdict == RestorationVerdict::met ? 262144 else 0) +
            (if bothOnTime.protectionVerdict == RestorationVerdict::met ? 524288 else 0) +
            (if bothOnTime.verdict == RestorationVerdict::met ? 1048576 else 0) +
            (if wrongOrigin.serviceVerdict == RestorationVerdict::met ? 2097152 else 0) +
            (if wrongOrigin.protectionVerdict == RestorationVerdict::open ? 4194304 else 0) +
            (if wrongOrigin.verdict == RestorationVerdict::open ? 8388608 else 0) +
            (if HomelabRecoveryRequirements::PlanReady(true, examplePlan) ? 16777216 else 0) +
            (if not HomelabRecoveryRequirements::PlanReady(false, examplePlan) ? 33554432 else 0) +
            (if not HomelabRecoveryRequirements::PlanReady(true, unassigned) ? 67108864 else 0) +
            (if MilestoneVerdict(true, 30, true, 25, false, 10, false) == RestorationVerdict::open ?
                134217728 else 0) +
            (if MilestoneVerdict(true, 30, true, 25, false, -1, false) == RestorationVerdict::open ?
                268435456 else 0) +
            (if not HomelabRecoveryRequirements::EvidenceMatchesPlan(otherService, examplePlan,
                "event-A", examplePlan.serviceProbe) ? 536870912 else 0) +
            (if not HomelabRecoveryRequirements::EvidenceMatchesPlan(protectionReturn, examplePlan,
                "event-A", examplePlan.serviceProbe) ? 1073741824 else 0);
    }
}
