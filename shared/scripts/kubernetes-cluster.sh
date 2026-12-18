#!/usr/bin/env bash
set -euo pipefail
umask 077

# Kubernetes is the deployment goal; Talos is this implementation's node OS.
# Preserve existing backend, working-data, plan, and credential paths across the rename.

if [[ $# == 1 && "$1" == --help ]]; then
  echo "Usage: bash scripts/kubernetes-cluster.sh {init|plan|apply|credentials|export-plan|verify-security}"
  echo "Current implementation: Talos. Reference: docs/deployment/stage-04-kubernetes/procedures/kubernetes.md"
  exit 0
fi

if [[ $# != 1 || ! "$1" =~ ^(init|plan|apply|credentials|export-plan|verify-security)$ ]]; then
  echo "Usage: bash scripts/kubernetes-cluster.sh {init|plan|apply|credentials|export-plan|verify-security}" >&2
  echo "Current implementation: Talos. Reference: docs/deployment/stage-04-kubernetes/procedures/kubernetes.md" >&2
  exit 1
fi
action="$1"
# Validate the execution directory before touching its saved plan. Do not run the
# shared dependency precheck until an attempted re-plan invalidates the old plan.
repo_root="$(CDPATH= cd -- "${DEPLOYMENT_REPO_DIR:-.}" && pwd -P)"
if [[ ! . -ef "$repo_root" || ! -f "$repo_root/.deployment-setups" ]]; then
  echo "Run from the owning tier repository root." >&2
  echo "Expected: $repo_root; current: $(pwd -P)" >&2
  exit 1
fi
root="$repo_root/terraform/deployments/kubernetes"
shared="$(CDPATH= cd -- "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
state="$repo_root/.terraform/state/talos/terraform.tfstate"
plan="$repo_root/.terraform/plans/talos.tfplan"
plan_json="$repo_root/secrets/talos/plan.json"
export TF_DATA_DIR="$repo_root/.terraform/data/talos"

if [[ "$action" == plan ]]; then
  # Never allow a failed re-plan, including a layout check, to leave an older apply target.
  rm -f "$plan" "$plan_json" "$plan.pool.json" "$plan.context"
fi
if [[ "$action" == plan || "$action" == apply ]]; then
  for tls_option in PROXMOX_VE_INSECURE PM_VE_INSECURE; do
    case "${!tls_option:-}" in
      ''|0|f|F|false|False|FALSE) ;;
      *)
        echo "Refusing Proxmox TLS bypass: unset $tls_option and install approved API trust." >&2
        echo "See docs/operations/01-hosting/proxmox-tls.md." >&2
        exit 1
        ;;
    esac
  done
fi
bash "$repo_root/scripts/check-shared.sh"
if [[ "$action" == plan || "$action" == apply ]]; then
  # This root has one production state. Talos names the backend, Kubernetes owns the plan.
  source "$shared/scripts/lib/workload-pool.sh"
  configure_workload_pool "$repo_root" "$shared" kubernetes prod
fi
for legacy in terraform/talos terraform/deployments/talos; do
  for file in "$repo_root/$legacy/"*.tf "$repo_root/$legacy/"*.tfvars \
    "$repo_root/$legacy/"*.tf.json "$repo_root/$legacy/"*.tfvars.json; do
    [[ -f "$file" ]] || continue
    echo "Legacy Terraform deployment found: $legacy" >&2
    echo "Migrate to terraform/deployments/kubernetes before continuing." >&2
    echo "See docs/development/generated-repositories.md#terraform-layout-upgrade." >&2
    exit 1
  done
done

if [[ "$action" == init ]]; then
  for relative in ansible/inventory/hosts.yml ansible/group_vars/talos.yml terraform/deployments/kubernetes/terraform.tfvars; do
    if [[ ! -e "$repo_root/$relative" ]]; then
      cp -n "$repo_root/$relative.example" "$repo_root/$relative"
    fi
  done
  echo "Review tier-local Kubernetes inputs: Talos inventory, DHCP reservations,"
  echo "and terraform/deployments/kubernetes/terraform.tfvars."
  echo "Existing inventory is not merged: add the Talos groups from its example if missing."
  echo "Set PROXMOX_VE_ENDPOINT and PROXMOX_VE_API_TOKEN outside Git, then run plan."
  exit 0
fi

if [[ "$action" == plan ]]; then
  for path in "$repo_root/ansible/inventory/hosts.yml" "$repo_root/ansible/group_vars/talos.yml" \
    "$root/terraform.tfvars" "$shared/templates/proxmox-catalog.tfvars" "$shared/config/guest-sizes.json"; do
    if [[ ! -f "$path" ]]; then
      echo "Missing input: $path" >&2
      exit 1
    fi
  done
fi
if [[ ( "$action" == apply || "$action" == export-plan ) && ! -f "$plan" ]]; then
  echo "No saved Kubernetes plan. Run plan and review it first." >&2
  exit 1
fi
if [[ ( "$action" == credentials || "$action" == verify-security ) && ! -f "$state" ]]; then
  echo "No local Kubernetes deployment state. Restore the existing state; do not bootstrap a replacement cluster." >&2
  exit 1
fi

mkdir -p "$TF_DATA_DIR" "$(dirname "$state")" "$(dirname "$plan")"
terraform -chdir="$root" init -input=false -lockfile=readonly -reconfigure -backend-config="path=$state"

kubernetes_plan_context() {
  # Record both choices so deleting the pool and its receipt cannot undo enrollment.
  local -a inputs=("$plan")
  if [[ -n "$workload_pool" ]]; then
    inputs+=("$workload_pool" "$plan.pool.json")
  fi
  python3 "$shared/scripts/saved-plan-context.py" \
    --repo "$repo_root" --shared "$shared" --setup kubernetes --environment prod --state "$state" \
    "${inputs[@]}"
}

verify_boot_security() (
  # Private exports are temporary: the verifier never logs cluster credentials or source JSON.
  security_export="$(mktemp -d "$TF_DATA_DIR/.boot-security.XXXXXX")"
  trap 'rm -rf -- "$security_export"' EXIT
  terraform -chdir="$root" output -raw talosconfig > "$security_export/talosconfig"
  terraform -chdir="$root" output -json nodes > "$security_export/nodes.json"
  terraform -chdir="$root" output -json boot_security > "$security_export/policy.json"
  python3 "$shared/scripts/talos-boot-security.py" verify --talosconfig "$security_export/talosconfig" \
    --nodes "$security_export/nodes.json" --policy "$security_export/policy.json"
)
case "$action" in
  plan)
    terraform -chdir="$root" validate
    if ! terraform -chdir="$root" plan -input=false -lock-timeout=60s \
      -var-file="$shared/templates/proxmox-catalog.tfvars" -out="$plan"; then
      rm -f "$plan"
      exit 1
    fi
    if ! terraform -chdir="$root" show -json "$plan" | python3 "$shared/scripts/talos-boot-security.py" plan-guard; then
      rm -f "$plan"
      exit 1
    fi
    if ! check_workload_plan plan "$plan" -chdir="$root" || ! kubernetes_plan_context > "$plan.context"; then
      rm -f "$plan" "$plan.pool.json" "$plan.context"
      exit 1
    fi
    echo "Review the saved cluster plan. Updates retain the original state and cluster identities."
    ;;
  apply)
    terraform -chdir="$root" show -json "$plan" | python3 "$shared/scripts/talos-boot-security.py" plan-guard --require-talosctl
    if [[ -L "$plan" || ! -f "$plan.context" || -L "$plan.context" \
        || ( -n "$workload_pool" && ( ! -f "$plan.pool.json" || -L "$plan.pool.json" ) ) ]] || \
        ! kubernetes_plan_context | cmp -s - "$plan.context"; then
      echo "Missing or changed Kubernetes plan context. Run scripts/kubernetes-cluster.sh plan and review it again." >&2
      exit 1
    fi
    check_workload_plan verify "$plan" -chdir="$root"
    retire_workload_receipt "$repo_root/.terraform/protection/kubernetes/prod"
    terraform -chdir="$root" apply -input=false -lock-timeout=60s "$plan"
    rm -f "$plan" "$plan_json" "$plan.context"
    record_workload_receipt "$plan"
    rm -f "$plan.pool.json"
    verify_boot_security
    echo "Export protected client files with: bash scripts/kubernetes-cluster.sh credentials"
    source "$shared/scripts/lib/deployment-record.sh"
    print_deployment_record "$repo_root" kubernetes
    ;;
  verify-security)
    verify_boot_security
    ;;
  export-plan)
    directory="$(dirname "$plan_json")"
    mkdir -p "$directory"
    temporary="$(mktemp "$directory/.plan.XXXXXX")"
    trap 'rm -f "$temporary"' EXIT
    terraform -chdir="$root" show -json "$plan" > "$temporary"
    mv -- "$temporary" "$plan_json"
    chmod 600 "$plan_json"
    echo "Sensitive saved-plan JSON written to $plan_json; never publish it or treat it as acceptance evidence."
    ;;
  credentials)
    directory="$repo_root/secrets/talos"
    mkdir -p "$directory"
    temporary="$(mktemp -d "$directory/.export.XXXXXX")"
    trap 'rm -rf "$temporary"' EXIT
    terraform -chdir="$root" output -raw talosconfig > "$temporary/talosconfig"
    terraform -chdir="$root" output -raw kubeconfig > "$temporary/kubeconfig"
    terraform -chdir="$root" output -json machine_configurations > "$temporary/machine-configurations.json"
    mv "$temporary/"* "$directory/"
    echo "Credentials and recovery configurations written to $directory; back them up securely outside the cluster."
    ;;
esac
