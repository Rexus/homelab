package SoftwareIntakeFunctionalArchitecture {
    action def ControlledSoftwareSupply {
        doc /* Admit retrieval, preserve HTTP freshness/privacy, relay admitted CONNECT,
            and retain client verification before use. This transport/cache responsibility
            does not approve artifacts. The separate Tier 1 publication worker performs
            its own verification/scan/publication gates. */
    }
    action def <'HL-BEHAVIOR-HTTP'> HttpRetrieval {
        doc /* Recovered HTTP alternatives from f69366a SoftwareIntakeBehavior.sysml.
            Guards describe conditions/observed outcomes, not recorded test passes. An absent
            or expired response needs source access; failed revalidation returns an error,
            never an expired fallback. A fresh eligible hit can avoid a source request but
            cannot bypass admission or client authenticity checks. */
        attribute admitted : ScalarValues::Boolean;
        attribute eligibleFreshResponse : ScalarValues::Boolean;
        attribute sourceAvailable : ScalarValues::Boolean;
        attribute responseDelivered : ScalarValues::Boolean;
        attribute contentVerified : ScalarValues::Boolean;
        first start;
        then action checkAdmission;
        then action admission if admitted
        action allowed {
            action checkFreshness;
            then action cacheChoice if eligibleFreshResponse
            action hit { action returnFreshResponse; }
            else action miss {
                action fetchOrRevalidate;
                then action availability if sourceAvailable
                action available {
                    action preserveCacheAndPrivacyRules;
                    then action returnResponse;
                } else action unavailable { action returnRetrievalError; }
            }
            then action delivery if responseDelivered
            action received {
                action verifyAtClient;
                then action authenticity if contentVerified
                action trusted { action acceptForUse; }
                else action untrusted { action rejectBeforeUse; }
            } else action noContent { action stopWithoutContentVerification; }
        } else action denied { action denyBeforeCacheOrSource; }
    }
    action def <'HL-BEHAVIOR-CONNECT'> HttpsRetrieval {
        doc /* Recovered CONNECT/TLS intent. The proxy admits client/destination/port and
            relays an encrypted client-to-source exchange; it neither decrypts, scans nor
            caches that payload. Transport, source-authentication or publisher-verification
            failure stops use. Retry/time-limit details remain unspecified. */
        attribute admitted : ScalarValues::Boolean;
        attribute transportEstablished : ScalarValues::Boolean;
        attribute sourceAuthenticated : ScalarValues::Boolean;
        attribute contentVerified : ScalarValues::Boolean;
        first start;
        then action checkAdmission;
        then action admission if admitted
        action allowed {
            action establishConnect;
            then action transport if transportEstablished
            action connected {
                action authenticateSourceTlsAtClient;
                then action peerTrust if sourceAuthenticated
                action authenticated {
                    action receiveEncryptedPayload;
                    then action verifyPublisherAtClient;
                    then action authenticity if contentVerified
                    action trusted { action acceptForUse; }
                    else action untrusted { action rejectBeforeUse; }
                } else action untrustedPeer { action rejectSourceTls; }
            } else action transportFailure { action stopRetrieval; }
        } else action denied { action denyWithoutSourceConnection; }
    }
    action <'HL-FN-SUPPLY'> provideControlledSoftware : ControlledSoftwareSupply;
    allocation <'HL-ALLOC-SUPPLY'> allocate provideControlledSoftware
        to HomelabLogicalArchitecture::context.homelab.'Software Intake';
    dependency <'HL-UC-FUNCTION'> 'Supports scenario'
        from HomelabSystemSpecification::maintainSoftware to provideControlledSoftware;
    dependency <'HL-HTTP-ADMISSION'> from HttpRetrieval to
        SoftwareIntakeRequirements::admittedRequests;
    dependency <'HL-HTTP-VERIFICATION'> from HttpRetrieval to
        SoftwareIntakeRequirements::consumerVerification;
    dependency <'HL-CONNECT-ADMISSION'> from HttpsRetrieval to
        SoftwareIntakeRequirements::admittedRequests;
    dependency <'HL-CONNECT-VERIFICATION'> from HttpsRetrieval to
        SoftwareIntakeRequirements::consumerVerification;
}
