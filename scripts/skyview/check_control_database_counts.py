"""Compare rendered Control PostgreSQL instance counts with the checked native selection."""

import argparse
import json
from pathlib import Path

import yaml

from check_control_plan import HERE, Rejected, checked_selection, current_model_sources, read_json, require, valid_id


DATABASES = {
    ("keycloak", "keycloak-db"): ("identityDatabase", "HL-PRODUCT-IDP-DB"),
    ("netbox", "netbox-db"): ("inventoryDatabase", "HL-PRODUCT-INVENTORY-DB"),
}
CNPG_API_VERSION = "postgresql.cnpg.io/v1"


class ManifestLoader(yaml.SafeLoader):
    def construct_mapping(self, node, deep=False):
        mapping = {}
        for key_node, value_node in node.value:
            key = self.construct_object(key_node, deep=deep)
            require(isinstance(key, str) and key not in mapping, "invalid-or-duplicate-manifest-key")
            mapping[key] = self.construct_object(value_node, deep=deep)
        return mapping


def selected_database_counts(receipt, sources, lock):
    selection = checked_selection(receipt, sources, lock)
    placement = selection["placementConsistency"]
    require(placement["status"] == "passed", "native-database-allocation-not-passed")
    counts = {}
    for role, model_id in DATABASES.values():
        count = placement["collectionSizes"].get(role)
        require(valid_id(count) and count == placement["statefulHostSeparatedMemberCounts"].get(role),
                f"invalid-selected-database-count:{model_id}")
        counts[model_id] = count
    return counts


def checked_render(documents, expected):
    counts = {}
    for document in documents:
        if document is None:
            continue
        require(isinstance(document, dict), "invalid-manifest-document")
        version, kind = document.get("apiVersion"), document.get("kind")
        require(isinstance(version, str) and bool(version) and isinstance(kind, str) and bool(kind),
                "invalid-manifest-resource-type")
        if not version.startswith("postgresql.cnpg.io/") or kind != "Cluster":
            continue
        metadata = document.get("metadata")
        require(isinstance(metadata, dict), "missing-cnpg-metadata")
        name, namespace = metadata.get("name"), metadata.get("namespace")
        require(isinstance(name, str) and bool(name) and isinstance(namespace, str) and bool(namespace),
                "invalid-cnpg-identity")
        if (namespace, name) not in DATABASES:
            continue
        _, model_id = DATABASES[(namespace, name)]
        require(version == CNPG_API_VERSION, f"unsupported-cnpg-api-version:{model_id}")
        require(model_id not in counts, f"duplicate-rendered-cnpg-cluster:{model_id}")
        spec = document.get("spec")
        require(isinstance(spec, dict) and valid_id(spec.get("instances")), f"invalid-cnpg-instance-count:{model_id}")
        counts[model_id] = spec["instances"]
    for model_id, count in expected.items():
        require(model_id in counts, f"missing-rendered-cnpg-cluster:{model_id}")
        require(counts[model_id] == count, f"cnpg-instance-count-mismatch:{model_id}")
    return counts


def read_manifests(paths):
    for path in paths:
        yield from yaml.load_all(path.read_text(encoding="utf-8-sig"), Loader=ManifestLoader)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--selection", required=True, type=Path, help="Current native report or publication manifest")
    parser.add_argument("--manifest", required=True, type=Path, nargs="+", help="Rendered YAML manifest file paths")
    args = parser.parse_args(argv)
    try:
        expected = selected_database_counts(read_json(args.selection), current_model_sources(),
                                            read_json(HERE / "toolchain.lock.json"))
        result = {"status": "passed", "instances": checked_render(read_manifests(args.manifest), expected)}
    except Rejected as error:
        result = {"status": "failed", "reason": str(error)}
    except (OSError, ValueError, TypeError, KeyError, AttributeError, yaml.YAMLError):
        result = {"status": "failed", "reason": "missing-invalid-or-unreadable-input"}
    print(json.dumps({"renderedCnpg": result, "liveDatabase": "not-checked"}, sort_keys=True))
    return int(result["status"] == "failed")


if __name__ == "__main__":
    raise SystemExit(main())
