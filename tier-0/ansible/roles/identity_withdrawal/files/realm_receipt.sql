-- One-time DBA installation, dedicated database, Keycloak 26.8.1 persistent sessions.
-- Run with psql -X and the five -v selections below. Never run as the application.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL search_path = pg_catalog, pg_temp;
CREATE SCHEMA homelab;
CREATE ROLE homelab_receipt NOLOGIN;
REVOKE ALL ON SCHEMA homelab FROM PUBLIC, :"app_role", homelab_receipt;

CREATE TABLE homelab.policy (
    singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
    realm_id text NOT NULL CHECK (realm_id <> ''),
    realm_name text NOT NULL CHECK (realm_name <> '' AND realm_name <> 'master'),
    federation_id text NOT NULL CHECK (federation_id <> ''),
    profile_hash text NOT NULL CHECK (profile_hash ~ '^[0-9a-f]{64}$'),
    app_role text NOT NULL
);
INSERT INTO homelab.policy (realm_id, realm_name, federation_id, profile_hash, app_role)
VALUES (:'realm_id', :'realm_name', :'federation_id', :'profile_hash', :'app_role');

DO $$
DECLARE
    p homelab.policy;
    app oid;
BEGIN
    SELECT * INTO STRICT p FROM homelab.policy;
    -- Trigger bodies are compiled lazily. Resolve required JPA columns now.
    PERFORM u.id, u.username, u.federation_link, u.realm_id, u.enabled IS TRUE
        FROM public.user_entity u WHERE false;
    PERFORM c.id, c.user_id, c.type FROM public.credential c WHERE false;
    PERFORM s.user_session_id, s.realm_id, s.user_id, s.created_on > 0, s.offline_flag = '0'
        FROM public.offline_user_session s WHERE false;
    SELECT oid INTO STRICT app FROM pg_roles WHERE rolname = p.app_role AND rolcanlogin
        AND NOT (rolsuper OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls);
    IF EXISTS (SELECT FROM pg_auth_members WHERE member = app)
       OR has_database_privilege(app, current_database(), 'CREATE')
       OR has_schema_privilege(app, 'public', 'CREATE')
       OR has_parameter_privilege(app, 'session_replication_role', 'SET')
       OR EXISTS (
           SELECT FROM pg_class WHERE oid IN ('public.realm'::regclass, 'public.user_entity'::regclass,
                  'public.credential'::regclass, 'public.offline_user_session'::regclass)
               AND (relowner = app OR relkind <> 'r' OR relpersistence <> 'p'
                    OR has_table_privilege(app, oid, 'TRIGGER, TRUNCATE')))
       OR NOT EXISTS (SELECT FROM public.realm WHERE id = p.realm_id AND name = p.realm_name AND enabled)
    THEN
        RAISE EXCEPTION 'requires an active selected realm and a separate, restricted DML login';
    END IF;
END $$;

CREATE TABLE homelab.intent (
    operation_id text PRIMARY KEY CHECK (operation_id ~ '^[0-9a-f]{64}$'),
    case_hash text NOT NULL CHECK (case_hash ~ '^[0-9a-f]{64}$'),
    subject text NOT NULL CHECK (subject ~ '^[A-Za-z0-9_-]{1,128}$'),
    uid text NOT NULL CHECK (uid ~ '^[a-z][a-z0-9_-]{0,26}$' AND uid !~ '_adm$'
                            AND uid NOT IN ('admin','root','automation','ansible','nobody')),
    effect text NOT NULL CHECK (effect IN ('credential','disable','session')),
    target text NOT NULL CHECK (target ~ '^[A-Za-z0-9_-]{1,128}$'),
    started bigint,
    expires bigint NOT NULL,
    CHECK (effect <> 'disable' OR target = subject),
    CHECK ((effect = 'session') = (started IS NOT NULL) AND (started IS NULL OR started > 0)),
    UNIQUE (case_hash, effect, target)
);

-- A newer review can replace an expired reservation. Old evidence never changes
-- and a restored resource can never inherit a prior authorization or confirmation.
CREATE TABLE homelab.reservation (
    effect text NOT NULL,
    target text NOT NULL,
    operation_id text UNIQUE NOT NULL REFERENCES homelab.intent,
    expires bigint NOT NULL,
    PRIMARY KEY (effect, target)
);
CREATE TABLE homelab.outbox (
    operation_id text PRIMARY KEY REFERENCES homelab.intent,
    event_id text NOT NULL UNIQUE DEFAULT replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
    recorded_at bigint NOT NULL DEFAULT floor(extract(epoch FROM clock_timestamp())),
    receipt_id text UNIQUE CHECK (receipt_id ~ '^[0-9a-f]{64}$'),
    receipt text CHECK (octet_length(receipt) BETWEEN 1 AND 4096 AND receipt COLLATE "C" ~ '^[ -~]+$'),
    CHECK ((receipt_id IS NULL) = (receipt IS NULL))
);

CREATE FUNCTION homelab.reserve() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    p homelab.policy;
    active boolean;
BEGIN
    SELECT * INTO STRICT p FROM homelab.policy;
    SELECT u.enabled INTO STRICT active FROM public.user_entity u JOIN public.realm r ON r.id = u.realm_id
        WHERE r.id = p.realm_id AND r.name = p.realm_name AND r.enabled
          AND u.id = NEW.subject AND u.username = NEW.uid AND u.federation_link = p.federation_id FOR SHARE;
    IF NEW.effect = 'session' THEN
        PERFORM FROM public.offline_user_session WHERE user_session_id = NEW.target AND offline_flag = '0'
            AND user_id = NEW.subject AND realm_id = p.realm_id AND created_on = NEW.started FOR SHARE;
    ELSIF NEW.effect = 'credential' THEN
        PERFORM FROM public.credential WHERE id = NEW.target AND user_id = NEW.subject
            AND type = 'webauthn-passwordless' FOR SHARE;
    ELSE
        PERFORM 1 WHERE active;
    END IF;
    IF NOT FOUND OR NEW.expires <= extract(epoch FROM clock_timestamp()) THEN
        RAISE EXCEPTION 'missing live withdrawal target or expired review';
    END IF;
    INSERT INTO homelab.reservation VALUES (NEW.effect, NEW.target, NEW.operation_id, NEW.expires)
    ON CONFLICT (effect, target) DO UPDATE SET operation_id = excluded.operation_id, expires = excluded.expires
        WHERE homelab.reservation.expires <= extract(epoch FROM clock_timestamp());
    IF NOT FOUND THEN
        RAISE EXCEPTION 'conflicting withdrawal reservation';
    END IF;
    RETURN NULL;
END $$;
CREATE TRIGGER reserve AFTER INSERT ON homelab.intent FOR EACH ROW EXECUTE FUNCTION homelab.reserve();

CREATE FUNCTION homelab.capture() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    p homelab.policy;
    principal text;
    action text;
    resource text;
    start_time bigint;
    account text;
    op text;
BEGIN
    SELECT * INTO STRICT p FROM homelab.policy;
    IF TG_TABLE_NAME = 'user_entity' THEN
        action := 'disable';
        principal := OLD.id;
        resource := OLD.id;
    ELSIF TG_TABLE_NAME = 'credential' THEN
        action := 'credential';
        principal := OLD.user_id;
        resource := OLD.id;
    ELSE
        IF OLD.realm_id IS DISTINCT FROM p.realm_id THEN RETURN NULL; END IF;
        action := 'session';
        principal := OLD.user_id;
        resource := OLD.user_session_id;
        start_time := OLD.created_on;
        IF NOT EXISTS (SELECT FROM homelab.reservation WHERE effect = action AND target = resource)
        THEN RETURN NULL; END IF;
    END IF;
    SELECT username INTO account FROM public.user_entity
        WHERE id = principal AND realm_id = p.realm_id AND federation_link = p.federation_id FOR SHARE;
    IF NOT FOUND THEN RETURN NULL; END IF;
    SELECT i.operation_id INTO op FROM homelab.reservation a JOIN homelab.intent i USING (operation_id)
        JOIN public.realm r ON r.id = p.realm_id AND r.name = p.realm_name AND r.enabled
        WHERE a.effect = action AND a.target = resource AND i.subject = principal AND i.uid = account
          AND i.started IS NOT DISTINCT FROM start_time AND session_user = p.app_role
          AND i.expires > extract(epoch FROM clock_timestamp()) FOR UPDATE OF a;
    IF NOT FOUND THEN
        -- Natural expiry and logout are never blocked. A matching deletion is
        -- evidence of removal only. Actor attribution requires separate proof.
        IF action = 'session' THEN RETURN NULL; END IF;
        RAISE EXCEPTION 'missing valid withdrawal reservation';
    END IF;
    INSERT INTO homelab.outbox (operation_id) SELECT op FROM homelab.intent
        WHERE operation_id = op AND expires > extract(epoch FROM clock_timestamp());
    IF NOT FOUND AND action <> 'session' THEN
        RAISE EXCEPTION 'withdrawal review expired while waiting for reservation';
    END IF;
    RETURN NULL;
END $$;
CREATE TRIGGER capture_disable AFTER UPDATE OF enabled ON public.user_entity
    FOR EACH ROW WHEN (OLD.enabled AND NEW.enabled IS NOT TRUE) EXECUTE FUNCTION homelab.capture();
CREATE TRIGGER capture_credential AFTER DELETE ON public.credential
    FOR EACH ROW WHEN (OLD.type = 'webauthn-passwordless') EXECUTE FUNCTION homelab.capture();
CREATE TRIGGER capture_session AFTER DELETE ON public.offline_user_session
    FOR EACH ROW WHEN (OLD.offline_flag = '0') EXECUTE FUNCTION homelab.capture();

-- Do not allow identity changes to turn an approved withdrawal into a
-- different mutation. A separate DBA process must handle principal migration.
CREATE FUNCTION homelab.guard_identity() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'user_entity' THEN
        IF EXISTS (SELECT FROM homelab.policy WHERE realm_id = OLD.realm_id AND federation_id = OLD.federation_link)
        THEN RAISE EXCEPTION 'selected principal migration requires review'; END IF;
    ELSIF EXISTS (SELECT FROM homelab.policy p JOIN public.user_entity u
                 ON u.realm_id = p.realm_id AND u.federation_link = p.federation_id WHERE u.id = OLD.user_id)
    THEN RAISE EXCEPTION 'selected credential reassignment requires review'; END IF;
    RETURN NULL;
END $$;
CREATE TRIGGER guard_principal AFTER UPDATE ON public.user_entity FOR EACH ROW
    WHEN ((OLD.id,OLD.realm_id,OLD.federation_link,OLD.username) IS DISTINCT FROM
          (NEW.id,NEW.realm_id,NEW.federation_link,NEW.username)) EXECUTE FUNCTION homelab.guard_identity();
CREATE TRIGGER guard_principal_delete AFTER DELETE ON public.user_entity
    FOR EACH ROW EXECUTE FUNCTION homelab.guard_identity();
CREATE TRIGGER guard_credential AFTER UPDATE ON public.credential FOR EACH ROW
    WHEN (OLD.type = 'webauthn-passwordless' AND (OLD.id,OLD.user_id,OLD.type) IS DISTINCT FROM
          (NEW.id,NEW.user_id,NEW.type)) EXECUTE FUNCTION homelab.guard_identity();

CREATE FUNCTION homelab.invalidate() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
    IF TG_TABLE_NAME = 'user_entity' THEN
        DELETE FROM homelab.reservation WHERE effect = 'disable' AND target = NEW.id;
    ELSIF TG_TABLE_NAME = 'credential' THEN
        DELETE FROM homelab.reservation WHERE effect = 'credential' AND target = NEW.id;
    ELSE
        DELETE FROM homelab.reservation WHERE effect = 'session' AND target = NEW.user_session_id;
        IF TG_OP = 'UPDATE' THEN
            DELETE FROM homelab.reservation WHERE effect = 'session' AND target = OLD.user_session_id;
        END IF;
    END IF;
    RETURN NULL;
END $$;
CREATE TRIGGER restored_user AFTER UPDATE ON public.user_entity FOR EACH ROW
    WHEN (OLD.enabled IS NOT TRUE AND NEW.enabled) EXECUTE FUNCTION homelab.invalidate();
CREATE TRIGGER restored_credential AFTER INSERT ON public.credential
    FOR EACH ROW EXECUTE FUNCTION homelab.invalidate();
CREATE TRIGGER changed_credential AFTER UPDATE ON public.credential
    FOR EACH ROW WHEN (OLD.id IS DISTINCT FROM NEW.id) EXECUTE FUNCTION homelab.invalidate();
CREATE TRIGGER restored_session AFTER INSERT ON public.offline_user_session
    FOR EACH ROW WHEN (NEW.offline_flag = '0') EXECUTE FUNCTION homelab.invalidate();
CREATE TRIGGER changed_session AFTER UPDATE ON public.offline_user_session FOR EACH ROW
    WHEN ((OLD.offline_flag = '0' OR NEW.offline_flag = '0') AND
          (OLD.offline_flag,OLD.user_session_id,OLD.realm_id,OLD.user_id,OLD.created_on) IS DISTINCT FROM
          (NEW.offline_flag,NEW.user_session_id,NEW.realm_id,NEW.user_id,NEW.created_on))
    EXECUTE FUNCTION homelab.invalidate();

CREATE FUNCTION homelab.effect_current(op text) RETURNS boolean
LANGUAGE sql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
    SELECT EXISTS (
        SELECT FROM homelab.intent i JOIN homelab.outbox o USING (operation_id)
        JOIN homelab.reservation a USING (operation_id) CROSS JOIN homelab.policy p
        JOIN public.realm r ON r.id = p.realm_id AND r.name = p.realm_name AND r.enabled
        JOIN public.user_entity u ON u.realm_id = r.id AND u.federation_link = p.federation_id
        WHERE i.operation_id = op AND u.id = i.subject AND u.username = i.uid AND
            CASE i.effect
                WHEN 'disable' THEN u.enabled IS FALSE
                WHEN 'credential' THEN NOT EXISTS (SELECT FROM public.credential WHERE id = i.target)
                WHEN 'session' THEN NOT EXISTS (SELECT FROM public.offline_user_session
                                               WHERE user_session_id = i.target AND offline_flag = '0')
            END FOR SHARE OF a
    )
$$;

CREATE FUNCTION homelab.confirm() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, pg_temp AS $$
BEGIN
    IF OLD.receipt_id IS NOT NULL OR NEW.receipt_id IS NULL
       OR NEW.receipt::jsonb->>'operationIdentity' IS DISTINCT FROM OLD.operation_id
       OR NEW.receipt::jsonb->>'eventIdentity' IS DISTINCT FROM OLD.event_id
       OR NEW.receipt::jsonb->>'receiptIdentity' IS DISTINCT FROM NEW.receipt_id
       OR NOT homelab.effect_current(OLD.operation_id)
    THEN RAISE EXCEPTION 'missing, inconsistent or already confirmed effect'; END IF;
    RETURN NEW;
END $$;
CREATE TRIGGER confirm BEFORE UPDATE ON homelab.outbox FOR EACH ROW EXECUTE FUNCTION homelab.confirm();

REVOKE ALL ON ALL TABLES IN SCHEMA homelab FROM PUBLIC, :"app_role", homelab_receipt;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA homelab FROM PUBLIC, :"app_role", homelab_receipt;
GRANT USAGE ON SCHEMA homelab TO homelab_receipt;
GRANT SELECT ON homelab.policy, homelab.intent, homelab.outbox TO homelab_receipt;
GRANT INSERT ON homelab.intent TO homelab_receipt;
GRANT UPDATE (receipt_id, receipt) ON homelab.outbox TO homelab_receipt;
GRANT EXECUTE ON FUNCTION homelab.effect_current(text) TO homelab_receipt;
COMMIT;
