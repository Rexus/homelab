package VaultTransitStartupProbe {
    private import ScalarValues::Integer;
    private import VaultTransitUnsealRealization::*;

    calc def Prove {
        item accepted : TransitUnwrapResult {
            attribute :>> originalRequestMatched = true;
            attribute :>> operationSucceeded = true;
        }
        item wrongRequest : TransitUnwrapResult {
            attribute :>> originalRequestMatched = false;
            attribute :>> operationSucceeded = true;
        }
        item upstreamRefusal : TransitUnwrapResult {
            attribute :>> originalRequestMatched = true;
            attribute :>> operationSucceeded = false;
        }
        return scenarioMask : Integer =
            (if transitStartupPermitted("starting", "provider", true, true, true, true) ? 1 else 0) +
            (if not transitStartupPermitted("starting", "starting", true, true, true, true) ? 2 else 0) +
            (if not transitStartupPermitted("", "provider", true, true, true, true) ? 4 else 0) +
            (if not transitStartupPermitted("starting", "", true, true, true, true) ? 8 else 0) +
            (if not transitStartupPermitted("starting", "provider", false, true, true, true) ? 16 else 0) +
            (if not transitStartupPermitted("starting", "provider", true, false, true, true) ? 32 else 0) +
            (if not transitStartupPermitted("starting", "provider", true, true, false, true) ? 64 else 0) +
            (if not transitStartupPermitted("starting", "provider", true, true, true, false) ? 128 else 0) +
            (if transitUnsealCompleted(true, accepted) ? 256 else 0) +
            (if not transitUnsealCompleted(false, accepted) ? 512 else 0) +
            (if not transitUnsealCompleted(true, wrongRequest) ? 1024 else 0) +
            (if not transitUnsealCompleted(true, upstreamRefusal) ? 2048 else 0);
    }
}
