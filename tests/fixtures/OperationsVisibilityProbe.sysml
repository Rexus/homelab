package OperationsVisibilityProbe {
    private import OperationsVisibilityFunctionalArchitecture::ClassifySilence;
    private import OperationsVisibilityFunctionalArchitecture::IndependentResponse;
    private import OperationsVisibilityFunctionalArchitecture::WorkloadVisibility;
    private import ObservabilityFunctionalArchitecture::CompleteReadAllowed;
    private import ObservabilityFunctionalArchitecture::ProjectionAllowed;

    calc def Prove {
        return scenarioMask : ScalarValues::Integer =
            (if ClassifySilence(false, false, false, false) ? 1 else 0) +
            (if not ClassifySilence(true, false, false, false) ? 2 else 0) +
            (if not ClassifySilence(true, true, true, false) ? 4 else 0) +
            (if ClassifySilence(true, true, false, true) ? 8 else 0) +
            (if IndependentResponse(true, false, true, false,
                true, true, true, true, true, true, 60, 60) ? 16 else 0) +
            (if IndependentResponse(false, true, false, true,
                true, true, true, true, true, true, 45, 90) ? 32 else 0) +
            (if not IndependentResponse(true, false, true, false,
                true, true, false, true, true, true, 30, 60) ? 64 else 0) +
            (if not IndependentResponse(false, true, false, true,
                true, true, true, false, true, true, 30, 60) ? 128 else 0) +
            (if not IndependentResponse(true, false, true, false,
                true, true, true, true, false, true, 30, 60) ? 256 else 0) +
            (if not IndependentResponse(false, true, false, true,
                true, true, true, true, true, false, 30, 60) ? 512 else 0) +
            (if not IndependentResponse(true, false, true, false,
                true, true, true, true, true, true, 61, 60) ? 1024 else 0) +
            (if WorkloadVisibility(true, true, true, true, false, false, false, false) ? 2048 else 0) +
            (if WorkloadVisibility(true, true, true, true, true, true, true, true) ? 4096 else 0) +
            (if not WorkloadVisibility(true, true, false, true, true, true, true, true) ? 8192 else 0) +
            (if not WorkloadVisibility(true, true, true, false, false, false, false, false) ? 16384 else 0) +
            (if not WorkloadVisibility(true, true, true, true, true, true, false, true) ? 32768 else 0) +
            (if CompleteReadAllowed(true, true, 10, 20, 10, 20, 0) ? 65536 else 0) +
            (if CompleteReadAllowed(true, true, 10, 20, 0, 30, 0) ? 131072 else 0) +
            (if not CompleteReadAllowed(true, true, 10, 20, 10, 19, 0) ? 262144 else 0) +
            (if not CompleteReadAllowed(true, true, 10, 20, 11, 20, 0) ? 524288 else 0) +
            (if not CompleteReadAllowed(true, true, 10, 20, 10, 20, 1) ? 1048576 else 0) +
            (if not CompleteReadAllowed(false, true, 10, 20, 10, 20, 0) ? 2097152 else 0) +
            (if ProjectionAllowed(true, true, true, true) ? 4194304 else 0) +
            (if not ProjectionAllowed(false, true, true, true) ? 8388608 else 0) +
            (if not ProjectionAllowed(true, false, true, true) ? 16777216 else 0) +
            (if not ProjectionAllowed(true, true, true, false) ? 33554432 else 0);
    }
}
