-- Single audited realm, OpenXPKI v3.34.0 / MariaDB backend schema 5.
-- Install once as DBA, before the first certificate import. No application DDL.
CREATE TABLE homelab_policy (
    singleton TINYINT PRIMARY KEY CHECK (singleton = 1),
    realm VARCHAR(255) NOT NULL,
    issuer VARCHAR(64) NOT NULL,
    root_id VARCHAR(64) NOT NULL,
    issuer_pem_sha256 CHAR(64) NOT NULL,
    root_pem_sha256 CHAR(64) NOT NULL,
    profile_hash CHAR(64) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=ascii COLLATE=ascii_bin;

CREATE TABLE homelab_outbox (
    operation_id CHAR(64) PRIMARY KEY DEFAULT (LOWER(HEX(RANDOM_BYTES(32)))),
    event_id CHAR(64) NOT NULL UNIQUE DEFAULT (LOWER(HEX(RANDOM_BYTES(32)))),
    kind ENUM('issuer.issue','issuer.revoke') NOT NULL,
    identifier VARCHAR(64) NOT NULL,
    workflow_id BIGINT UNSIGNED UNIQUE,
    original LONGTEXT NOT NULL CHECK (JSON_VALID(original)),
    receipt_id CHAR(64) UNIQUE,
    receipt BLOB,
    confirmed BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (kind, identifier),
    CHECK ((receipt IS NULL) = (receipt_id IS NULL)),
    CHECK (confirmed = FALSE OR receipt_id IS NOT NULL)
) ENGINE=InnoDB DEFAULT CHARSET=ascii COLLATE=ascii_bin;

CREATE TABLE homelab_escrow (
    identifier VARCHAR(64) PRIMARY KEY,
    pem LONGTEXT NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=ascii COLLATE=ascii_bin;

DELIMITER //
CREATE TRIGGER hl_leaf BEFORE INSERT ON certificate FOR EACH ROW
BEGIN
    DECLARE ca, trust_anchor VARCHAR(64);
    DECLARE scope_name VARCHAR(255);
    DECLARE pin, ca_digest, root_digest CHAR(64);
    SELECT issuer, root_id, realm, profile_hash, issuer_pem_sha256, root_pem_sha256
        INTO ca, trust_anchor, scope_name, pin, ca_digest, root_digest
        FROM homelab_policy WHERE singleton=1;
    IF pin IS NULL OR ca='' OR trust_anchor='' OR NEW.identifier IS NULL
        OR NEW.data IS NULL OR OCTET_LENGTH(NEW.data)=0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Missing issuer policy or material';
    END IF;
    IF NEW.req_key IS NULL OR LOWER(NEW.identifier) IN (LOWER(ca), LOWER(trust_anchor)) THEN
        IF NEW.req_key IS NOT NULL OR NOT (BINARY NEW.issuer_identifier <=> BINARY trust_anchor)
            OR NOT (BINARY NEW.status <=> BINARY 'ISSUED') OR NEW.revocation_id IS NOT NULL
            OR NEW.revocation_time IS NOT NULL OR NEW.reason_code IS NOT NULL OR NEW.invalidity_time IS NOT NULL
            OR NOT ((BINARY NEW.identifier = BINARY ca AND SHA2(NEW.data,256) = ca_digest)
                 OR (BINARY NEW.identifier = BINARY trust_anchor AND SHA2(NEW.data,256) = root_digest)) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Unapproved public CA import';
        END IF;
    ELSE
        IF NOT (BINARY NEW.pki_realm <=> BINARY scope_name)
            OR NOT (BINARY NEW.issuer_identifier <=> BINARY ca)
            OR NEW.cert_key <= 0 OR NEW.notbefore IS NULL OR NEW.notafter IS NULL
            OR NOT (NEW.status <=> 'ISSUED') OR NEW.revocation_id IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Unqualified certificate writer';
        END IF;
        INSERT INTO homelab_escrow (identifier,pem) VALUES (NEW.identifier, NEW.data);
        INSERT INTO homelab_outbox (kind,identifier,original) VALUES ('issuer.issue', NEW.identifier,
            JSON_OBJECT('policy',pin,'realm',scope_name,'issuer',ca,'serial',CAST(NEW.cert_key AS CHAR),
                'identifier',NEW.identifier,'csr',CAST(NEW.req_key AS CHAR),'leaf',SHA2(NEW.data,256),
                'start',NEW.notbefore,'end',NEW.notafter));
        SET NEW.data = NULL;
    END IF;
END//

CREATE TRIGGER hl_change BEFORE UPDATE ON certificate FOR EACH ROW
BEGIN
    DECLARE prior LONGTEXT;
    IF NOT (BINARY OLD.identifier <=> BINARY NEW.identifier)
        OR NOT (BINARY OLD.issuer_identifier <=> BINARY NEW.issuer_identifier)
        OR NOT (BINARY OLD.pki_realm <=> BINARY NEW.pki_realm)
        OR NOT (OLD.cert_key <=> NEW.cert_key) OR NOT (OLD.req_key <=> NEW.req_key)
        OR NOT (OLD.notbefore <=> NEW.notbefore) OR NOT (OLD.notafter <=> NEW.notafter) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Immutable certificate identity';
    END IF;
    IF NOT (BINARY NEW.data <=> BINARY OLD.data) THEN
        IF OLD.data IS NOT NULL OR NEW.data IS NULL OR OLD.status <> 'ISSUED'
            OR NEW.status <> 'ISSUED' OR NOT EXISTS (
                SELECT 1 FROM homelab_outbox o JOIN homelab_escrow e USING(identifier)
                WHERE o.identifier=BINARY OLD.identifier AND kind='issuer.issue' AND confirmed=TRUE
                AND BINARY e.pem=BINARY NEW.data AND JSON_VALUE(o.original,'$.leaf')=SHA2(NEW.data,256)
            ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Missing confirmed leaf';
        END IF;
    END IF;
    IF OLD.status='ISSUED' AND NEW.status='CRL_ISSUANCE_PENDING' THEN
        SELECT original INTO prior FROM homelab_outbox
            WHERE identifier=BINARY OLD.identifier AND kind='issuer.issue';
        IF prior IS NULL OR NEW.revocation_id IS NULL OR NEW.revocation_time IS NULL
            OR NEW.reason_code IS NULL OR NEW.reason_code IN ('removeFromCRL','certificateHold') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Expected permanent native revocation';
        END IF;
        INSERT INTO homelab_outbox (kind,identifier,original)
            VALUES ('issuer.revoke', NEW.identifier, JSON_SET(prior,
                '$.revocation',NEW.revocation_id,'$.reason',NEW.reason_code,
                '$.revokedAt',NEW.revocation_time,'$.invalidity',NEW.invalidity_time));
    ELSEIF (NOT (NEW.status <=> OLD.status) AND NOT
            (OLD.status <=> 'CRL_ISSUANCE_PENDING' AND NEW.status <=> 'REVOKED'))
        OR NOT (NEW.revocation_id <=> OLD.revocation_id) OR NOT (NEW.revocation_time <=> OLD.revocation_time)
        OR NOT (NEW.invalidity_time <=> OLD.invalidity_time)
        OR NOT (BINARY NEW.reason_code <=> BINARY OLD.reason_code) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Unsupported certificate transition';
    END IF;
END//

-- The pinned Local backend writes these associations within the mutation activity.
CREATE TRIGGER hl_associate AFTER INSERT ON certificate_attributes FOR EACH ROW
BEGIN
    IF NEW.attribute_contentkey IN ('system_workflow_csr','system_workflow_crr') THEN
        IF NEW.attribute_value IS NULL OR NEW.attribute_value NOT REGEXP '^[1-9][0-9]{0,19}$' THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Invalid workflow identity';
        END IF;
        UPDATE homelab_outbox SET workflow_id=NEW.attribute_value
            WHERE identifier=BINARY NEW.identifier AND workflow_id IS NULL
            AND kind=IF(NEW.attribute_contentkey='system_workflow_csr','issuer.issue','issuer.revoke');
        IF ROW_COUNT() <> 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Missing or repeated issuer transaction';
        END IF;
    END IF;
END//

-- Native persistence uses INSERT ... ON DUPLICATE KEY UPDATE. Check only a
-- genuine insertion here and apply the separate transition rule on updates.
CREATE TRIGGER hl_start AFTER INSERT ON workflow FOR EACH ROW
BEGIN
    IF NEW.workflow_type IN ('certificate_signing_request_v2','certificate_revocation_request_v2')
        AND NEW.workflow_state='SUCCESS' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Cannot import a successful operation';
    END IF;
END//

CREATE TRIGGER hl_finish BEFORE UPDATE ON workflow FOR EACH ROW
BEGIN
    IF NOT (OLD.workflow_type <=> NEW.workflow_type) OR NOT (OLD.workflow_id <=> NEW.workflow_id)
        OR NOT (OLD.pki_realm <=> NEW.pki_realm) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Immutable workflow identity';
    END IF;
    IF NEW.workflow_type IN ('certificate_signing_request_v2','certificate_revocation_request_v2')
        AND NEW.workflow_state='SUCCESS' AND NOT (OLD.workflow_state <=> 'SUCCESS')
        AND NOT EXISTS (
            SELECT 1 FROM homelab_outbox o JOIN certificate c ON BINARY c.identifier=o.identifier
            WHERE workflow_id=NEW.workflow_id AND confirmed=TRUE AND BINARY c.pki_realm=BINARY NEW.pki_realm
            AND ((NEW.workflow_type='certificate_signing_request_v2' AND kind='issuer.issue'
                  AND c.status='ISSUED' AND c.data IS NOT NULL AND c.notafter>UNIX_TIMESTAMP())
              OR (NEW.workflow_type='certificate_revocation_request_v2' AND kind='issuer.revoke' AND c.status='REVOKED'))
        ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='No live confirmation for issuer workflow';
    END IF;
END//
DELIMITER ;
