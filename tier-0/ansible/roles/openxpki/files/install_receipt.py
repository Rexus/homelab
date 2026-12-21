"""Install the audited OpenXPKI extension once. Reconciliation is a read-only check."""
import argparse
import base64
from contextlib import closing
import hashlib
import json
from pathlib import Path
import re
import sys

from issuer_receipt import GENERATION, SOCKET, audit, require, validate_policy

DDL = Path(__file__).with_name("issuer_receipt.sql")
APP, WORKER, SESSION = "openxpki", "issuer-receipt", "openxpki_session"
TABLES = """aliases application_log audittrail certificate certificate_attributes crl csr csr_attributes
datapool report secret backend_session workflow workflow_attributes workflow_context workflow_history ocsp_responses
seq_application_log seq_audittrail seq_certificate seq_certificate_attributes seq_crl seq_csr seq_csr_attributes
seq_secret seq_workflow seq_workflow_history""".split()
GRANTS = {
    APP: {table: ("SELECT,INSERT,UPDATE" if table in ("certificate", "workflow") else "SELECT,INSERT,UPDATE,DELETE")
          for table in TABLES},
    WORKER: {"homelab_policy": "SELECT", "homelab_escrow": "SELECT,DELETE",
             "homelab_outbox": "SELECT", "certificate": "SELECT", "workflow": "SELECT"},
    SESSION: {"frontend_session": "SELECT,INSERT,UPDATE,DELETE"},
}
COLUMNS = {"certificate": ("data",), "homelab_outbox": ("receipt_id", "receipt", "confirmed")}


def schema():
    # The file is a fixed, root-owned part of this release. No input is interpolated into its SQL.
    tables, triggers = DDL.read_text().split("DELIMITER //")
    return ([part.strip() for part in tables.split(";") if part.strip()],
            [part.strip() for part in triggers.split("DELIMITER ;")[0].split("//") if part.strip()])


def check_grants(cur, name, grants):
    account = f"'{name}'@'localhost'"
    cur.execute("SELECT PRIVILEGE_TYPE FROM information_schema.USER_PRIVILEGES WHERE GRANTEE=%s", (account,))
    require(all(row[0] == "USAGE" for row in cur))
    cur.execute("SELECT 1 FROM information_schema.SCHEMA_PRIVILEGES WHERE GRANTEE=%s", (account,))
    require(not cur.fetchall())
    for table in ("procs_priv", "roles_mapping", "proxies_priv"):
        cur.execute(f"SELECT 1 FROM mysql.{table} WHERE User=%s AND Host='localhost'", (name,))
        require(not cur.fetchall())
    cur.execute("SELECT TABLE_SCHEMA,TABLE_NAME,PRIVILEGE_TYPE,IS_GRANTABLE FROM "
                "information_schema.TABLE_PRIVILEGES WHERE GRANTEE=%s", (account,))
    require(set(cur) == {("openxpki", table, right, "NO") for table, rights in grants.items()
                         for right in rights.split(",")})
    cur.execute("SELECT TABLE_SCHEMA,TABLE_NAME,COLUMN_NAME,PRIVILEGE_TYPE,IS_GRANTABLE FROM "
                "information_schema.COLUMN_PRIVILEGES WHERE GRANTEE=%s", (account,))
    require(set(cur) == ({("openxpki", table, column, "UPDATE", "NO") for table, cols in COLUMNS.items()
                          for column in cols} if name == WORKER and grants else set()))


def verify_triggers(cur, triggers):
    expected = {}
    for sql in triggers:
        name, timing, event, table, body = re.search(
            r"CREATE TRIGGER (\w+) (\w+) (\w+) ON (\w+) FOR EACH ROW\s+(.+)", sql, re.S).groups()
        expected[name] = (timing, event, table, body.strip())
    cur.execute("SELECT TRIGGER_NAME,ACTION_TIMING,EVENT_MANIPULATION,EVENT_OBJECT_TABLE,ACTION_STATEMENT,DEFINER "
                "FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA='openxpki'")
    rows = cur.fetchall()
    require({name: (t, e, table, body.strip()) for name, t, e, table, body, _ in rows} == expected)
    cur.execute("SELECT CURRENT_USER()")
    require({row[-1] for row in rows} == {cur.fetchone()[0]})


def identifiers(directory):
    """Reproduce CertAndReqParser::get_identifier for public lookup only.

    The signer role separately validates the approved SHA-256 fingerprint.
    """
    from cryptography import x509
    from cryptography.hazmat.primitives.serialization import Encoding

    def public_id(name):
        pem = (directory / name).read_bytes()
        require(pem.count(b"-----BEGIN") == 1)
        cert = x509.load_pem_x509_certificate(pem)
        require(cert.extensions.get_extension_for_class(x509.BasicConstraints).value.ca)
        lookup = hashlib.sha1(cert.public_bytes(Encoding.DER), usedforsecurity=False).digest()
        # CertAndReqParser stores the 64-column PEM without the final LF.
        return (base64.urlsafe_b64encode(lookup).decode("ascii").rstrip("="),
                audit.digest(cert.public_bytes(Encoding.PEM).rstrip(b"\n")))

    issuer, issuer_pin = public_id("issuer.pem")
    root, root_pin = public_id("root.pem")
    return issuer, root, issuer_pin, root_pin


def install(db, policy, initialize=False, directory=None, bind=False):
    tables, triggers = schema()
    require(set(policy) == {"realm", "profile"} and re.fullmatch("[a-z][a-z0-9-]{1,62}", policy["realm"]))
    audit.validate_fields(policy["profile"])
    require(not bind or (directory is not None and not initialize))
    empty = (policy["realm"], "", "", "", "", audit.digest(audit.canonical(policy)))
    with db.cursor() as cur:
        cur.execute("SELECT DATABASE(),@@skip_networking,@@local_infile,@@innodb_flush_log_at_trx_commit")
        require(cur.fetchone() == ("openxpki", 1, 0, 1))
        cur.execute("SELECT datapool_value FROM datapool WHERE pki_realm='' AND namespace='config' "
                    "AND datapool_key='dbschema'")
        require(cur.fetchall() == (("5",),))
        check_grants(cur, SESSION, GRANTS[SESSION])
        if initialize:
            check_grants(cur, APP, {})
            for table in ("certificate", "workflow"):
                cur.execute(f"SELECT 1 FROM {table} LIMIT 1")
                require(not cur.fetchall())
            cur.execute("SELECT 1 FROM mysql.user WHERE User=%s", (WORKER,))
            require(not cur.fetchall())
            for sql in tables + triggers:
                cur.execute(sql)
            cur.execute("INSERT INTO homelab_policy VALUES (1,%s,%s,%s,%s,%s,%s)", empty)
            db.commit()
            verify_triggers(cur, triggers)
            cur.execute("CREATE USER 'issuer-receipt'@'localhost' IDENTIFIED VIA unix_socket")
            for name in (WORKER, APP):
                for table, privileges in GRANTS[name].items():
                    cur.execute(f"GRANT {privileges} ON openxpki.`{table}` TO '{name}'@'localhost'")
            for table, cols in COLUMNS.items():
                cur.execute(f"GRANT UPDATE ({','.join(cols)}) ON openxpki.{table} TO 'issuer-receipt'@'localhost'")
        cur.execute("SELECT Host,plugin FROM mysql.user WHERE User=%s", (WORKER,))
        require(cur.fetchall() == (("localhost", "unix_socket"),))
        for name in (APP, WORKER):
            check_grants(cur, name, GRANTS[name])
        verify_triggers(cur, triggers)
        cur.execute("SELECT TABLE_NAME,ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA='openxpki'")
        engines = dict(cur)
        require(all(engines.get(n) == "InnoDB" for n in ("workflow", "certificate", "certificate_attributes",
                                                        "homelab_policy", "homelab_outbox", "homelab_escrow")))
        cur.execute(f"SELECT realm,{GENERATION},profile_hash FROM homelab_policy WHERE singleton=1 FOR UPDATE")
        previous, = cur.fetchall()
        if previous == empty:
            for table in ("certificate", "workflow", "homelab_escrow", "homelab_outbox"):
                cur.execute(f"SELECT 1 FROM {table} LIMIT 1")
                require(not cur.fetchall())
            if directory is None:
                return False
            require(bind)
        generation = identifiers(directory) if directory is not None else previous[1:-1]
        issuer, root, issuer_pin, root_pin = generation
        selected = validate_policy(dict(policy, **dict(zip(GENERATION.split(","), generation))))
        pin = audit.digest(audit.canonical(selected))
        if previous == empty:
            require(cur.execute("UPDATE homelab_policy SET issuer=%s,root_id=%s,issuer_pem_sha256=%s,"
                                "root_pem_sha256=%s,profile_hash=%s "
                                "WHERE singleton=1 AND issuer='' AND root_id='' AND profile_hash=%s",
                                (*generation, pin, empty[-1])) == 1)
            db.commit()
            return True
        require(previous == (policy["realm"], *generation, pin))
        cur.execute("SELECT identifier,issuer_identifier,req_key,status,SHA2(data,256) FROM certificate "
                    "WHERE req_key IS NULL OR identifier IN (%s,%s)", (issuer, root))
        allowed = {(issuer, root, None, "ISSUED", issuer_pin), (root, root, None, "ISSUED", root_pin)}
        require(set(cur).issubset(allowed))
        return False


def main():
    import pymysql
    parser = argparse.ArgumentParser()
    parser.add_argument("--policy", type=Path, required=True)
    parser.add_argument("--initialize", action="store_true")
    parser.add_argument("--identity-dir", type=Path)
    parser.add_argument("--bind", action="store_true")
    args = parser.parse_args()
    policy = json.loads(args.policy.read_bytes(), object_pairs_hook=audit.unique)
    with closing(pymysql.connect(user="root", database="openxpki", unix_socket=SOCKET, local_infile=False,
                                 connect_timeout=3, read_timeout=15, write_timeout=15)) as db:
        if install(db, policy, args.initialize, args.identity_dir, args.bind):
            print("bound")


if __name__ == "__main__":
    try:
        main()
    except Exception:
        print("Issuer receipt schema or grants unqualified. Keep the writer stopped.", file=sys.stderr)
        sys.exit(1)
