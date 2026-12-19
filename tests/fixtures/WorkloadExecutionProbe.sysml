package WorkloadExecutionProbe {
    private import KubernetesFunctionalArchitecture::WorkloadServing;
    doc /* Synthetic converged Deployment observations. A single replica can serve,
        but cannot establish failure tolerance. No cluster or service is contacted. */
    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if WorkloadServing("lab", "lab", "rev", "rev", 2, 2, true, true, true, true, true) ? 1 else 0) +
            (if WorkloadServing("lab", "lab", "rev", "rev", 5, 5, true, true, true, true, true) ? 2 else 0) +
            (if WorkloadServing("lab", "lab", "rev", "rev", 1, 1, true, true, true, true, true) ? 4 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 0, 0, true, true, true, true, true) ? 8 else 0) +
            (if not WorkloadServing("lab", "other", "rev", "rev", 2, 2, true, true, true, true, true) ? 16 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "old", 2, 2, true, true, true, true, true) ? 32 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 2, 1, true, true, true, true, true) ? 64 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 2, 2, false, true, true, true, true) ? 128 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 2, 2, true, false, true, true, true) ? 256 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 2, 2, true, true, false, true, true) ? 512 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 2, 2, true, true, true, false, true) ? 1024 else 0) +
            (if not WorkloadServing("lab", "lab", "rev", "rev", 2, 2, true, true, true, true, false) ? 2048 else 0);
    }
}
