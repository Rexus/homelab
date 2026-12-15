package SoftwareIntakeFunctionalArchitecture {
    action def ControlledSoftwareSupply {
        doc /* Admit retrieval, preserve HTTP freshness/privacy, relay admitted CONNECT,
            and retain client verification before use. This transport/cache responsibility
            does not approve artifacts. The separate Tier 1 publication worker performs
            its own verification/scan/publication gates. */
        attribute viaConnect : ScalarValues::Boolean;
        first start;
        then action identifyTransport;
        then action chooseTransport if viaConnect
        action <'HL-FN-SUPPLY-CONNECT'> 'HTTPS CONNECT' : HttpsRetrieval { }
        else action <'HL-FN-SUPPLY-HTTP'> 'HTTP retrieval' : HttpRetrieval { }
    }
    item def IntakeRetrievalRequest;
    item def IntakeCacheLookupResult {
        ref item candidate[0..1] : SoftwareIntakeLogicalArchitecture::CachedResponse;
        doc /* The selected cache may return no candidate. The proxy checks eligibility,
            freshness and privacy under the existing HTTP branch. */
    }
    item def IntakeHttpSourceResult {
        doc /* Origin content or a successful freshness response during conditional
            revalidation. Source failure follows the separately guarded error branch. */
    }
    item def IntakeRetrievalFailure;
    item def IntakeTcpOpenRequest;
    item def IntakeUpstreamTcpReady;
    item def IntakeConnectReady {
        doc /* The downstream CONNECT success acknowledges tunnel establishment only.
            It carries no source authentication, publisher claim or adoption decision. */
    }
    item def IntakeSourceTlsHandshake {
        doc /* Client-to-source attempt over the tunnel. This request carries no proof
            of success. The source presents its certificate and retains its private key;
            the client checks the source certificate and hostname. */
    }
    item def IntakeEncryptedExchange;

    action def <'HL-BEHAVIOR-HTTP'> HttpRetrieval {
        doc /* Recovered HTTP alternatives from f69366a SoftwareIntakeBehavior.sysml.
            Guards describe conditions/observed outcomes, not recorded test passes. An absent
            or expired response needs source access; failed revalidation returns an error,
            never an expired fallback. A fresh eligible hit avoids a source request and
            retains admission and client authenticity checks. */
        attribute admitted : ScalarValues::Boolean;
        attribute eligibleFreshResponse : ScalarValues::Boolean;
        attribute sourceAvailable : ScalarValues::Boolean;
        attribute responseDelivered : ScalarValues::Boolean;
        attribute contentVerified : ScalarValues::Boolean;
        ref part updateClient : SoftwareIntakeLogicalArchitecture::UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            event occurrence requestSent;
            event occurrence contentReceived;
            event occurrence refusalReceived;
        }
        ref part policyProxy : SoftwareIntakeLogicalArchitecture::PolicyProxy =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy {
            event occurrence requestReceived;
            event occurrence lookupSent;
            event occurrence lookupResultReceived;
            event occurrence originRequestSent;
            event occurrence originResultReceived;
            event occurrence contentSent;
            event occurrence refusalSent;
        }
        ref part responseCache : SoftwareIntakeLogicalArchitecture::DisposableCache =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.cache {
            event occurrence lookupReceived;
            event occurrence lookupResultSent;
        }
        ref part approvedSource : SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources {
            event occurrence originRequestReceived;
            event occurrence originResultSent;
        }
        first start;
        then message <'HL-HTTP-CLIENT-REQUEST'> httpRepositoryRequest of IntakeRetrievalRequest
            from updateClient.requestSent to policyProxy.requestReceived;
        then action checkAdmission;
        then action admission if admitted
        action allowed {
            action checkFreshness {
                message <'HL-HTTP-CACHE-LOOKUP'> lookupResponse of IntakeRetrievalRequest
                    from policyProxy.lookupSent to responseCache.lookupReceived;
                then message <'HL-HTTP-CACHE-RESULT'> cacheLookupResult of IntakeCacheLookupResult
                    from responseCache.lookupResultSent to policyProxy.lookupResultReceived;
            }
            then action cacheChoice if eligibleFreshResponse
            action hit {
                action returnFreshResponse {
                    message <'HL-HTTP-FRESH-RESPONSE'> returnFreshCachedResponse
                        of SoftwareIntakeLogicalArchitecture::CachedResponse
                        from policyProxy.contentSent to updateClient.contentReceived;
                }
            }
            else action miss {
                action fetchOrRevalidate {
                    message <'HL-HTTP-ORIGIN-REQUEST'> fetchOrRevalidateAtSource of IntakeRetrievalRequest
                        from policyProxy.originRequestSent to approvedSource.originRequestReceived;
                }
                then action availability if sourceAvailable
                action available {
                    message <'HL-HTTP-ORIGIN-RESULT'> originContentOrFreshness of IntakeHttpSourceResult
                        from approvedSource.originResultSent to policyProxy.originResultReceived;
                    then action preserveCacheAndPrivacyRules;
                    then action returnResponse {
                        message <'HL-HTTP-ORIGIN-RESPONSE'> returnQualifiedHttpResponse
                            of HomelabLogicalArchitecture::SoftwareSupply
                            from policyProxy.contentSent to updateClient.contentReceived;
                    }
                } else action unavailable {
                    action returnRetrievalError {
                        message <'HL-HTTP-SOURCE-FAILURE'> sourceUnavailableWithoutContent of IntakeRetrievalFailure
                            from policyProxy.refusalSent to updateClient.refusalReceived;
                    }
                }
            }
            then action delivery if responseDelivered
            action received {
                action verifyAtClient;
                then action authenticity if contentVerified
                action trusted { action acceptForUse; }
                else action untrusted { action rejectBeforeUse; }
            } else action noContent { action stopWithoutContentVerification; }
        } else action denied {
            action denyBeforeCacheOrSource {
                message <'HL-HTTP-POLICY-REFUSAL'> denyWithoutLookupOrFetch of IntakeRetrievalFailure
                    from policyProxy.refusalSent to updateClient.refusalReceived;
            }
        }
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
        ref part updateClient : SoftwareIntakeLogicalArchitecture::UpdateClient =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients {
            event occurrence requestSent;
            event occurrence tunnelReplyReceived;
            event occurrence tunnelFailureReceived;
            event occurrence tlsHandshakeSent;
            event occurrence encryptedRequestSent;
            event occurrence encryptedResponseReceived;
        }
        ref part policyProxy : SoftwareIntakeLogicalArchitecture::PolicyProxy =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy {
            event occurrence requestReceived;
            event occurrence tcpOpenSent;
            event occurrence tcpEstablished;
            event occurrence tunnelReplySent;
            event occurrence tunnelFailureSent;
        }
        ref part approvedSource : SoftwareIntakeLogicalArchitecture::ApprovedSoftwareSource =
            HomelabLogicalArchitecture::context.homelab.'Software Intake'.sources {
            event occurrence tcpOpenReceived;
            event occurrence tcpEstablished;
            event occurrence tlsHandshakeReceived;
            event occurrence encryptedRequestReceived;
            event occurrence encryptedResponseSent;
        }
        first start;
        then message <'HL-CONNECT-CLIENT-REQUEST'> connectRequest of IntakeRetrievalRequest
            from updateClient.requestSent to policyProxy.requestReceived;
        then action checkAdmission;
        then action admission if admitted
        action allowed {
            action establishConnect {
                message <'HL-CONNECT-OPEN-UPSTREAM'> openPermittedUpstream of IntakeTcpOpenRequest
                    from policyProxy.tcpOpenSent to approvedSource.tcpOpenReceived;
            }
            then action transport if transportEstablished
            action connected {
                message <'HL-CONNECT-TCP-ESTABLISHED'> upstreamTcpEstablished of IntakeUpstreamTcpReady
                    from approvedSource.tcpEstablished to policyProxy.tcpEstablished;
                then message <'HL-CONNECT-READY-TO-CLIENT'> downstreamConnectEstablished of IntakeConnectReady
                    from policyProxy.tunnelReplySent to updateClient.tunnelReplyReceived;
                then action authenticateSourceTlsAtClient {
                    message <'HL-CONNECT-TLS-ATTEMPT'> clientToSourceTlsAttempt of IntakeSourceTlsHandshake
                        from updateClient.tlsHandshakeSent to approvedSource.tlsHandshakeReceived;
                }
                then action peerTrust if sourceAuthenticated
                action authenticated {
                    action relayEncryptedPayload {
                        message <'HL-CONNECT-ENCRYPTED-REQUEST'> fetchInAuthenticatedTunnel of IntakeEncryptedExchange
                            from updateClient.encryptedRequestSent to approvedSource.encryptedRequestReceived;
                        then message <'HL-CONNECT-ENCRYPTED-RESPONSE'> receiveInAuthenticatedTunnel of IntakeEncryptedExchange
                            from approvedSource.encryptedResponseSent to updateClient.encryptedResponseReceived;
                    }
                    then action receiveEncryptedPayload;
                    then action verifyPublisherAtClient;
                    then action authenticity if contentVerified
                    action trusted { action acceptForUse; }
                    else action untrusted { action rejectBeforeUse; }
                } else action untrustedPeer { action rejectSourceTls; }
            } else action transportFailure {
                message <'HL-CONNECT-TUNNEL-FAILURE'> returnFailedTunnel of IntakeRetrievalFailure
                    from policyProxy.tunnelFailureSent to updateClient.tunnelFailureReceived;
                then action stopRetrieval;
            }
        } else action denied {
            action denyWithoutSourceConnection {
                message <'HL-CONNECT-POLICY-REFUSAL'> denyBeforeSourceConnection of IntakeRetrievalFailure
                    from policyProxy.tunnelFailureSent to updateClient.tunnelFailureReceived;
            }
        }
    }
    action <'HL-FN-SUPPLY'> provideControlledSoftware : ControlledSoftwareSupply;
    allocation <'HL-ALLOC-SUPPLY'> allocate provideControlledSoftware
        to HomelabLogicalArchitecture::context.homelab.'Software Intake';

    allocation <'HL-ALLOC-INTAKE-HTTP-ADMISSION'> allocate
        provideControlledSoftware.chooseTransport.'HTTP retrieval'.checkAdmission
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    allocation <'HL-ALLOC-INTAKE-CONNECT-ADMISSION'> allocate
        provideControlledSoftware.chooseTransport.'HTTPS CONNECT'.checkAdmission
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    allocation <'HL-ALLOC-INTAKE-HTTP-SOURCE-FETCH'> allocate
        provideControlledSoftware.chooseTransport.'HTTP retrieval'.admission.allowed.cacheChoice.miss.fetchOrRevalidate
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    allocation <'HL-ALLOC-INTAKE-CONNECT-ESTABLISH'> allocate
        provideControlledSoftware.chooseTransport.'HTTPS CONNECT'.admission.allowed.establishConnect
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    allocation <'HL-ALLOC-INTAKE-CONNECT-RELAY'> allocate
        provideControlledSoftware.chooseTransport.'HTTPS CONNECT'.admission.allowed.transport.connected.peerTrust.authenticated.relayEncryptedPayload
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    allocation <'HL-ALLOC-INTAKE-CACHE-ELIGIBILITY'> allocate
        provideControlledSoftware.chooseTransport.'HTTP retrieval'.admission.allowed.checkFreshness
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    allocation <'HL-ALLOC-INTAKE-CACHE-RESPONSE'> allocate
        provideControlledSoftware.chooseTransport.'HTTP retrieval'.admission.allowed.cacheChoice.hit.returnFreshResponse
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.proxy;
    dependency <'HL-INTAKE-CACHE-RESPONSE-BACKING'> 'Reads eligible disposable storage'
        from HttpRetrieval::admission::allowed::cacheChoice::hit::returnFreshResponse
        to HomelabLogicalArchitecture::context::homelab::'Software Intake'::cache;
    dependency <'HL-HTTP-REUSE'> 'Returns a matching response without source access'
        from HttpRetrieval::admission::allowed::cacheChoice::hit::returnFreshResponse
        to SoftwareIntakeRequirements::avoidRepeatDownload;

    allocation <'HL-ALLOC-INTAKE-HTTP-CLIENT-VERIFICATION'> allocate
        provideControlledSoftware.chooseTransport.'HTTP retrieval'.admission.allowed.delivery.received.verifyAtClient
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients;
    allocation <'HL-ALLOC-INTAKE-CONNECT-CLIENT-TLS'> allocate
        provideControlledSoftware.chooseTransport.'HTTPS CONNECT'.admission.allowed.transport.connected.authenticateSourceTlsAtClient
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients;
    allocation <'HL-ALLOC-INTAKE-CONNECT-CLIENT-VERIFICATION'> allocate
        provideControlledSoftware.chooseTransport.'HTTPS CONNECT'.admission.allowed.transport.connected.peerTrust.authenticated.verifyPublisherAtClient
        to HomelabLogicalArchitecture::context.homelab.'Software Intake'.clients;

    dependency <'HL-INTAKE-USE-CASE-FUNCTION'> 'Provides controlled retrieval'
        from SoftwareIntakeUseCases::retrieveAndVerify to provideControlledSoftware;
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
