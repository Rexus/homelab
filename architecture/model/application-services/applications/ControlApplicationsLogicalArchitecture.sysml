package ControlApplicationsLogicalArchitecture {
    part def <'HL-CTRL-OPERATION-SCOPE'> ApplicationOperationScope {
        ref part application : Parts::Part;
        ref part enforcer : Parts::Part;
        ref part runtime : HomelabLogicalArchitecture::KubernetesService;
        ref part evidence : HomelabCapabilityArchitecture::ProtectedLogging;
        doc /* One service operation on the Control runtime. The application may own
            its permission check or present another service's authorized response.
            Identify that enforcer separately so a login or page load cannot substitute
            for a resource decision. Protected collection remains independently owned. */
    }
    dependency <'HL-CTRL-SCOPE-NEED'> 'Service boundary' from ApplicationOperationScope
        to ControlApplicationsRequirements::applicationService;
}
