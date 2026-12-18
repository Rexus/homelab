#!/usr/bin/env bash

set -euo pipefail
umask 077

usage() {
  cat <<'EOF'
Usage:
  ./scripts/deploy.sh <setup> [options]

Available setups are listed in the current tier's .deployment-setups file.
Each setup owns a Terraform root, inventory inputs and Ansible recipe in that tier.
For cache and intake, plan and apply require the reviewed selection in
.terraform/protection/<setup>/<environment>/selection.json (default environment prod).
For any guest setup, pool.json in that directory enables combined workload review.
It is required when the guest selection declares a topology.
Deployment also requires independent provider and guest evidence in guests.json
beside the applied receipt. Resume with --ansible-only after direct provisioning
or repeat the same --plan-file invocation to resume its configuration.

Options:
  --env NAME        Use ansible/group_vars/all.NAME.yml, matching setup vars,
                   and separate local state. Optional terraform.NAME.tfvars
                   files are layered only when present. Omit for production.
  --env-file PATH   Override the deployment environment file path.
                   By default, .env.local is used when it exists.
  --var-file PATH   Override the base setup Terraform variable file.
  --common-var-file PATH
                   Override the tier-wide Terraform variable file.
  --ansible-vars PATH
                   Add a vars file after automatic vars in both tools.
                   Encrypted secret-only files require --ansible-only or maintenance.
  --plan-only       Run Terraform init and plan, then stop.
  --plan-file PATH  Save with --plan-only, or apply that exact existing plan.
                   PATH must be inside this tier's .terraform/plans/ directory.
  --terraform-only  Run the precheck and Terraform only.
  --ansible-only    Run the precheck and mapped Ansible playbooks only.
  --playbook PATH   Select a tier-local deployment/ or maintenance/ recipe.
                   Requires --ansible-only; never changes Terraform state selection.
  --recipe NAME     deployment (default) or maintenance. Maintenance runs
                   Ansible only, using existing inventory and service vars.
  --destroy         Destroy the Terraform resources for this setup.
  --auto-approve    Apply/destroy without prompts; fail on missing Terraform inputs.
  --reset-known-hosts
                   Remove local SSH known_hosts entries for this setup's
                   static IPs before Ansible runs.
  --inventory PATH  Override the Ansible inventory file.
  -h, --help        Show this help text.

Examples:
  bash scripts/deploy.sh foundation
  bash scripts/deploy.sh foundation --env test --plan-only
  bash scripts/deploy.sh cluster-endpoint
  bash scripts/deploy.sh foundation --env-file secrets/proxmox.env
  bash scripts/deploy.sh foundation --env lab1
  bash scripts/deploy.sh foundation --env test --reset-known-hosts
  bash scripts/deploy.sh foundation --env test --destroy
  bash scripts/deploy.sh edge --env test
  bash scripts/deploy.sh cache --env test
  bash scripts/deploy.sh vault
  bash scripts/deploy.sh development --env test
  bash scripts/deploy.sh observability --env test
  bash scripts/deploy.sh podman-runner --env test
  bash scripts/deploy.sh immutable-template --env test
  bash scripts/deploy.sh template-refresh --env test
  bash scripts/deploy.sh hsm --auto-approve
EOF
}

if [[ $# -lt 1 ]]; then
  usage
  exit 1
fi

setup_name="$1"
shift

if [[ "$setup_name" == -h || "$setup_name" == --help ]]; then
  usage
  exit 0
fi

if [[ "$setup_name" == "image-template" ]]; then
  echo "==> setup image-template is deprecated; use immutable-template"
  setup_name="immutable-template"
fi

plan_only=false
saved_plan=""
terraform_only=false
ansible_only=false
auto_approve=false
destroy=false
reset_known_hosts=false
recipe=deployment
playbook_override=""
deployment_env="prod"
explicit_env=false
env_file_path=""
var_file_path=""
common_var_file_path=""
environment_var_file_path=""
environment_common_var_file_path=""
inventory_path=""
ansible_vars_paths=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --playbook)
      if [[ $# -lt 2 || ! "$2" =~ ^(deployment|maintenance)/[a-z0-9-]+\.yml$ ]]; then
        echo "--playbook requires deployment/<name>.yml or maintenance/<name>.yml." >&2
        exit 1
      fi
      playbook_override="$2"
      shift 2
      ;;
    --recipe)
      if [[ $# -lt 2 || ! "$2" =~ ^(deployment|maintenance)$ ]]; then
        echo "--recipe requires deployment or maintenance." >&2
        exit 1
      fi
      recipe="$2"
      shift 2
      ;;
    --env)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --env" >&2
        exit 1
      fi
      deployment_env="$2"
      explicit_env=true
      shift 2
      ;;
    --var-file)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --var-file" >&2
        exit 1
      fi
      var_file_path="$2"
      shift 2
      ;;
    --common-var-file)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --common-var-file" >&2
        exit 1
      fi
      common_var_file_path="$2"
      shift 2
      ;;
    --env-file)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --env-file" >&2
        exit 1
      fi
      env_file_path="$2"
      shift 2
      ;;
    --ansible-vars)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --ansible-vars" >&2
        exit 1
      fi
      ansible_vars_paths+=("$2")
      shift 2
      ;;
    --plan-only)
      plan_only=true
      shift
      ;;
    --plan-file)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --plan-file" >&2
        exit 1
      fi
      saved_plan="$2"
      shift 2
      ;;
    --terraform-only)
      terraform_only=true
      shift
      ;;
    --ansible-only)
      ansible_only=true
      shift
      ;;
    --destroy)
      destroy=true
      shift
      ;;
    --auto-approve)
      auto_approve=true
      shift
      ;;
    --reset-known-hosts)
      reset_known_hosts=true
      shift
      ;;
    --inventory)
      if [[ $# -lt 2 ]]; then
        echo "Missing value for --inventory" >&2
        exit 1
      fi
      inventory_path="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ "$recipe" == maintenance ]]; then
  ansible_only=true
fi

if [[ -n "$playbook_override" && "$ansible_only" != true ]]; then
  echo "--playbook requires --ansible-only (or --recipe maintenance)." >&2
  exit 1
fi

# The public cache playbook imports outbound-cache.yml. Resolve that alias before
# deciding whether an override can use this setup's handoff or skip commissioning.
recipe_owner=""
case "$playbook_override" in
  deployment/outbound-cache.yml|maintenance/cache.yml) recipe_owner=cache ;;
  deployment/intake.yml|maintenance/intake.yml) recipe_owner=intake ;;
esac
if [[ -n "$recipe_owner" || ( "$playbook_override" == deployment/* \
      && ( "$setup_name" == cache || "$setup_name" == intake ) ) ]]; then
  if [[ "$recipe_owner" != "$setup_name" \
        || ( "$recipe" == maintenance && "$playbook_override" == deployment/* ) ]]; then
    echo "Select the owning cache or intake setup and the matching recipe for $playbook_override." >&2
    exit 1
  fi
fi

if [[ "$plan_only" == true && "$ansible_only" == true ]]; then
  echo "--plan-only and --ansible-only cannot be used together." >&2
  exit 1
fi

if [[ "$terraform_only" == true && "$ansible_only" == true ]]; then
  echo "--terraform-only and --ansible-only cannot be used together." >&2
  exit 1
fi

if [[ "$destroy" == true && "$ansible_only" == true ]]; then
  echo "--destroy and --ansible-only cannot be used together." >&2
  exit 1
fi

if [[ ! "$deployment_env" =~ ^[A-Za-z0-9-]+$ ]]; then
  echo "--env may only contain letters, numbers, and dashes." >&2
  exit 1
fi

source "$(dirname "${BASH_SOURCE[0]}")/lib/deployment-context.sh"
source "$automation_root/scripts/lib/deployment-record.sh"
source "$automation_root/scripts/lib/provider-environment.sh"
source "$automation_root/scripts/lib/workload-pool.sh"
require_owned_setup "$setup_name"
require_current_terraform_layout "$setup_name"

protection_dir=""
if [[ ( "$setup_name" == cache || "$setup_name" == intake ) \
      && "$recipe" == deployment && "$playbook_override" != maintenance/* ]]; then
  protection_dir="$repo_root/.terraform/protection/$setup_name/$deployment_env"
  if [[ "$(realpath -m -- "$protection_dir")" != "$protection_dir" ]]; then
    echo "The protection directory must be local to this tier: $protection_dir" >&2
    exit 1
  fi
  # Serialize this local workspace from plan/checkpoint handling through Ansible.
  # Otherwise two retries could both accept the same independent observations.
  if [[ -d "$protection_dir" ]]; then
    exec {protection_lock}< "$protection_dir"
    if ! flock -n "$protection_lock"; then
      echo "Cannot lock $setup_name ($deployment_env). Wait for any other deployment to finish, then retry." >&2
      exit 1
    fi
  fi
fi
readonly protection_dir

if [[ -n "$saved_plan" ]]; then
  if [[ "$destroy" == true || "$ansible_only" == true ]]; then
    echo "--plan-file cannot be combined with --destroy or --ansible-only." >&2
    exit 1
  fi
  [[ "$saved_plan" == /* ]] || saved_plan="$repo_root/$saved_plan"
  if [[ -L "$saved_plan" ]]; then
    echo "--plan-file cannot be a symbolic link." >&2
    exit 1
  fi
  saved_plan="$(realpath -m -- "$saved_plan")"
  if [[ "$saved_plan" != "$repo_root/.terraform/plans/"* || "$saved_plan" != *.tfplan ]]; then
    echo "--plan-file must be a .tfplan inside this tier's .terraform/plans/ directory." >&2
    exit 1
  fi
  if [[ "$plan_only" == true ]]; then
    rm -f -- "$saved_plan" "$saved_plan.context" "$saved_plan.applied.context" \
      "$saved_plan.capacity.json" "$saved_plan.pool.json"
    mkdir -p -- "$(dirname "$saved_plan")"
  elif [[ ! -f "$saved_plan" && ! -f "$saved_plan.applied.context" ]]; then
    echo "No saved plan. Plan and review this exact deployment first." >&2
    exit 1
  fi
fi
ansible_group_vars_paths=("$ansible_dir/group_vars/all.yml")
environment_ansible_vars_path=""
setup_ansible_vars_base_path=""
environment_setup_ansible_vars_path=""
setup_ansible_vars_required=false
setup_ansible_vars_env_stem="$setup_name"

if [[ "$explicit_env" == true ]]; then
  environment_ansible_vars_path="$ansible_dir/group_vars/all.$deployment_env.yml"
fi

if [[ -z "$inventory_path" ]]; then
  inventory_path="$ansible_dir/inventory/hosts.yml"
elif [[ "$inventory_path" != /* ]]; then
  inventory_path="$repo_root/$inventory_path"
fi

if [[ -z "$env_file_path" && -f "$repo_root/.env.local" ]]; then
  env_file_path="$repo_root/.env.local"
elif [[ -n "$env_file_path" && "$env_file_path" != /* ]]; then
  env_file_path="$repo_root/$env_file_path"
fi

if [[ -z "$common_var_file_path" && -f "$repo_root/terraform/common.tfvars" ]]; then
  common_var_file_path="$repo_root/terraform/common.tfvars"
elif [[ -n "$common_var_file_path" && "$common_var_file_path" != /* ]]; then
  common_var_file_path="$repo_root/$common_var_file_path"
fi

if [[ -z "$common_var_file_path" && "$explicit_env" == true \
  && -f "$repo_root/terraform/common.$deployment_env.tfvars" ]]; then
  common_var_file_path="$repo_root/terraform/common.$deployment_env.tfvars"
elif [[ -n "$common_var_file_path" && "$explicit_env" == true \
  && -f "$repo_root/terraform/common.$deployment_env.tfvars" ]]; then
  environment_common_var_file_path="$repo_root/terraform/common.$deployment_env.tfvars"
fi

terraform_dir="$repo_root/terraform/deployments/$setup_name"
ansible_playbooks=("$setup_name.yml")
if [[ "$recipe" == maintenance ]]; then
  ansible_playbooks=("maintenance/$setup_name.yml")
fi
if [[ -n "$playbook_override" ]]; then
  ansible_playbooks=("$playbook_override")
fi
setup_ansible_vars_env_stem="${setup_name//-/_}"
setup_ansible_vars_base_path="$ansible_dir/group_vars/$setup_ansible_vars_env_stem.yml"
setup_ansible_vars_required=true
required_files=("$inventory_path" "$ansible_dir/group_vars/all.yml")

if [[ -z "$var_file_path" ]]; then
  var_file_path="$terraform_dir/terraform.tfvars"
elif [[ "$var_file_path" != /* ]]; then
  var_file_path="$repo_root/$var_file_path"
fi

if [[ "$explicit_env" == true \
  && -f "$terraform_dir/terraform.$deployment_env.tfvars" \
  && "$var_file_path" == "$terraform_dir/terraform.tfvars" ]]; then
  environment_var_file_path="$terraform_dir/terraform.$deployment_env.tfvars"
fi

if [[ "$explicit_env" == true ]]; then
  setup_env_candidate_path="$ansible_dir/group_vars/$setup_ansible_vars_env_stem.$deployment_env.yml"
  if [[ "$setup_ansible_vars_required" == true || -f "$setup_env_candidate_path" ]]; then
    environment_setup_ansible_vars_path="$setup_env_candidate_path"
  fi
fi

required_files=("$ansible_playbook_dir/control-node.yml" "${required_files[@]}")
if [[ "$ansible_only" == false ]]; then
  required_files+=("$var_file_path")
fi
for playbook in "${ansible_playbooks[@]}"; do
  required_files+=("$ansible_playbook_dir/$playbook")
done
if [[ "$setup_ansible_vars_required" == true ]]; then
  required_files=("$setup_ansible_vars_base_path" "${required_files[@]}")
fi
if [[ -n "$environment_ansible_vars_path" ]]; then
  required_files=("$environment_ansible_vars_path" "${required_files[@]}")
fi
if [[ -n "$environment_setup_ansible_vars_path" ]]; then
  required_files=("$environment_setup_ansible_vars_path" "${required_files[@]}")
fi
if [[ -n "$common_var_file_path" ]]; then
  required_files=("$common_var_file_path" "${required_files[@]}")
fi
if [[ -n "$environment_common_var_file_path" ]]; then
  required_files=("$environment_common_var_file_path" "${required_files[@]}")
fi
if [[ -n "$environment_var_file_path" ]]; then
  required_files=("$environment_var_file_path" "${required_files[@]}")
fi

resolved_ansible_vars_paths=("$ansible_dir/group_vars/all.yml")
if [[ "$setup_ansible_vars_required" == true && -n "$setup_ansible_vars_base_path" ]]; then
  resolved_ansible_vars_paths+=("$setup_ansible_vars_base_path")
fi
if [[ -n "$environment_ansible_vars_path" ]]; then
  resolved_ansible_vars_paths+=("$environment_ansible_vars_path")
fi
if [[ -n "$environment_setup_ansible_vars_path" ]]; then
  resolved_ansible_vars_paths+=("$environment_setup_ansible_vars_path")
fi

ansible_group_vars_paths=("$ansible_dir/group_vars/all.yml")
if [[ "$setup_ansible_vars_required" == true && -n "$setup_ansible_vars_base_path" ]]; then
  ansible_group_vars_paths+=("$setup_ansible_vars_base_path")
fi
if [[ -n "$environment_ansible_vars_path" ]]; then
  ansible_group_vars_paths+=("$environment_ansible_vars_path")
fi
if [[ -n "$environment_setup_ansible_vars_path" ]]; then
  ansible_group_vars_paths+=("$environment_setup_ansible_vars_path")
fi

for ansible_vars_path in "${ansible_vars_paths[@]}"; do
  if [[ "$ansible_vars_path" != /* ]]; then
    ansible_vars_path="$repo_root/$ansible_vars_path"
  fi

  resolved_ansible_vars_paths+=("$ansible_vars_path")
  ansible_group_vars_paths+=("$ansible_vars_path")
  required_files+=("$ansible_vars_path")
done

check_required_files() {
  local missing_files=()

  for file_path in "${required_files[@]}"; do
    if [[ ! -f "$file_path" ]]; then
      missing_files+=("$file_path")
    fi
  done

  if [[ "${#missing_files[@]}" -gt 0 ]]; then
    echo "Missing required local configuration files for $setup_name ($deployment_env):" >&2
    for file_path in "${missing_files[@]}"; do
      echo "  - $file_path" >&2
    done
    echo "Run scripts/init-local-files.sh --setup $setup_name, then edit the generated files." >&2
    if [[ "$explicit_env" == true ]]; then
      echo "For this environment, use scripts/init-local-files.sh --setup $setup_name --env $deployment_env." >&2
    fi
    exit 1
  fi
}

run_control_node_precheck() {
  local require_terraform=true
  local vars_file
  local precheck_args=(-i localhost,)
  if [[ "$ansible_only" == true ]]; then
    require_terraform=false
  fi
  for vars_file in "${resolved_ansible_vars_paths[@]}"; do
    precheck_args+=(-e "@$vars_file")
  done
  if [[ -n "${HOMELAB_DELEGATED_REQUEST:-}" ]]; then
    precheck_args+=(-e control_node_collections_mode=check)
  fi
  echo "==> Running deployment control-node precheck"
  (
    cd "$ansible_dir"
    ansible-playbook "${precheck_args[@]}" "$ansible_playbook_dir/control-node.yml" \
      -e "control_node_setup=$setup_name" \
      -e "control_node_require_terraform=$require_terraform"
  )
}

reset_known_host_entries() {
  local known_hosts_file="${HOME}/.ssh/known_hosts"
  local vars_file
  local reset_args=("-i" "localhost,")

  if [[ "$reset_known_hosts" == false ]]; then
    return
  fi

  if [[ ! -f "$known_hosts_file" ]]; then
    echo "==> No SSH known_hosts file found at $known_hosts_file"
    return
  fi

  if ! command -v ssh-keygen >/dev/null 2>&1; then
    echo "ssh-keygen is required for --reset-known-hosts." >&2
    exit 1
  fi

  echo "==> Removing SSH known_hosts entries for $setup_name ($deployment_env)"

  # Use the same YAML loading and environment precedence as guest configuration.
  for vars_file in "${resolved_ansible_vars_paths[@]}"; do
    reset_args+=("-e" "@$vars_file")
  done
  ansible-playbook "${reset_args[@]}" "$automation_root/ansible/playbooks/reset-known-hosts.yml"
}

check_capacity_plan() {
  local plan="$1" report="$2"
  # Never persist raw show JSON. pipefail also rejects a failing producer that emitted valid JSON.
  if ! terraform show -json "$plan" | python3 "$automation_root/scripts/check_capacity.py" plan \
    --selection "$selection_file" --setup "$setup_name" --environment "$deployment_env" \
    --plan-file "$plan" --output "$report"; then
    echo "Terraform show or the capacity check failed. Refusing this plan." >&2
    return 1
  fi
  [[ -s "$report" && ! -L "$report" ]]
}

retire_guest_handoff() {
  local release="$protection_dir/handoff.json" previous="$protection_dir/previous-handoff.json"
  if [[ -L "$release" || -L "$previous" || ( -e "$release" && ! -f "$release" ) \
      || ( -e "$previous" && ! -f "$previous" ) ]]; then
    echo "Guest handoff records must be regular files in $protection_dir." >&2
    exit 1
  fi
  # A failed retry must not erase the last release time or authorize reuse of its observations.
  if [[ -f "$release" ]]; then
    mv -fT -- "$release" "$previous"
  fi
}

retire_capacity_receipt() {
  # A failed apply/destroy can still change resources. Keep the prior receipt as history only.
  retire_workload_receipt "$repo_root/.terraform/protection/$setup_name/$deployment_env"
  if [[ -n "$protection_dir" ]]; then
    retire_guest_handoff
    if [[ -f "$protection_dir/applied.json" ]]; then
      mv -fT -- "$protection_dir/applied.json" "$protection_dir/previous-applied.json"
    fi
  fi
}

apply_checked_plan() {
  local plan="$1" report="$2"
  # Verify before the delegated writer consumes a one-use authorization.
  check_workload_plan verify "$plan"
  if [[ "${plan##*/}" == delegated-* || -n "${HOMELAB_DELEGATED_REQUEST:-}" ]]; then
    # Reserved plans can be consumed only through the Tier 0 runner, under both locks.
    [[ -n "${HOMELAB_DELEGATED_REQUEST:-}" && "$terraform_only" == true ]] || return 1
    python3 -I "${repo_root%tier-*}tier-0/scripts/delegated-capacity.py" verify \
      --setup "$setup_name" --environment "$deployment_env" --plan "$plan" || return 1
  fi
  retire_capacity_receipt
  terraform apply -input=false -lock-timeout=60s "$plan"
  # Never reapply on a retry after the provider succeeded, even if a later handoff fails.
  if [[ -n "$saved_plan" ]]; then
    mv -- "$saved_plan.context" "$saved_plan.applied.context"
    rm -f -- "$saved_plan"
  fi
  record_workload_receipt "$plan"
  if [[ -n "$selection_file" ]]; then
    python3 "$automation_root/scripts/check_capacity.py" applied \
      --report "$report" --output "$protection_dir/applied.json"
  fi
}

apply_reviewed_plan() {
  local context_path="$saved_plan.context" report=""
  if [[ -f "$saved_plan.applied.context" ]]; then
    context_path="$saved_plan.applied.context"
  fi
  if [[ -n "$selection_file" && ( ! -f "$context_path" || -L "$context_path" \
      || ! -f "$saved_plan.capacity.json" || -L "$saved_plan.capacity.json" ) ]]; then
    echo "A local saved plan context and capacity review are required. Review a new plan." >&2
    exit 1
  fi
  if [[ -n "$workload_pool" && ( ! -f "$context_path" || -L "$context_path" \
      || ! -f "$saved_plan.pool.json" || -L "$saved_plan.pool.json" ) ]]; then
    echo "Missing or unsafe saved workload context. Review a new plan." >&2
    exit 1
  fi
  if ! saved_plan_context | cmp -s - "$context_path"; then
    echo "Saved plan context does not match this setup, environment, state, configuration or Shared code." >&2
    exit 1
  fi
  if [[ "$context_path" == "$saved_plan.applied.context" ]]; then
    if [[ -n "$selection_file" ]]; then
      python3 "$automation_root/scripts/check_capacity.py" applied \
        --report "$saved_plan.capacity.json" --check "$protection_dir/applied.json"
    fi
    echo "==> Infrastructure already applied; retrying the approved configuration only"
    return
  fi
  if [[ -n "$selection_file" ]]; then
    report="$review_dir/rechecked.json"
    check_capacity_plan "$saved_plan" "$report"
    if ! cmp -s "$saved_plan.capacity.json" "$report"; then
      echo "Saved plan bytes or capacity differ from the approved review. Review a new plan." >&2
      exit 1
    fi
  fi
  apply_checked_plan "$saved_plan" "$report"
}

prepare_reviewed_plan() {
  local plan="${saved_plan:-$review_dir/deployment.tfplan}" approval
  if ! terraform plan -input=false -lock-timeout=60s -out="$plan" "$@"; then
    rm -f -- "$plan"
    exit 1
  fi
  if [[ -n "$selection_file" ]] && ! check_capacity_plan "$plan" "$plan.capacity.json"; then
    rm -f -- "$plan" "$plan.capacity.json"
    exit 1
  fi
  if ! check_workload_plan plan "$plan"; then
    rm -f -- "$plan" "$plan.capacity.json" "$plan.pool.json"
    exit 1
  fi
  if [[ -n "$saved_plan" ]]; then
    if ! saved_plan_context > "$saved_plan.context"; then
      rm -f -- "$saved_plan" "$saved_plan.context" "$saved_plan.capacity.json" "$saved_plan.pool.json"
      exit 1
    fi
    return
  fi
  if [[ "$plan_only" == true ]]; then
    return
  fi

  # Terraform applies a saved binary without prompting. Confirm the checked temporary one here.
  if [[ "$auto_approve" != true ]]; then
    local -a reviewed=("$plan")
    if [[ -n "$selection_file" ]]; then
      reviewed+=("$selection_file" "$plan.capacity.json")
    fi
    if [[ -n "$workload_pool" ]]; then
      reviewed+=("$workload_pool" "$plan.pool.json")
      if [[ -n "$workload_selection" && -z "$selection_file" ]]; then
        reviewed+=("$workload_selection")
      fi
    fi
    sha256sum -- "${reviewed[@]}" > "$review_dir/review.sha256"
    printf 'Apply the checked %s plan for %s? Type yes to proceed: ' "$setup_name" "$deployment_env"
    if ! IFS= read -r approval || [[ "$approval" != yes ]]; then
      echo "Apply cancelled." >&2
      exit 1
    fi
    if ! sha256sum --check --status "$review_dir/review.sha256"; then
      echo "Plan or selection changed during confirmation. Review a new plan." >&2
      exit 1
    fi
  fi
  apply_checked_plan "$plan" "$plan.capacity.json"
}

run_terraform() {
  echo "==> Running Terraform for $setup_name"
  (
    echo "==> Terraform directory $terraform_dir"
    cd "$terraform_dir"
    terraform_state_path="$repo_root/.terraform/state/$setup_name/$deployment_env/terraform.tfstate"
    terraform_data_dir="$repo_root/.terraform/data/$setup_name/$deployment_env"
    mkdir -p "$(dirname "$terraform_state_path")"
    mkdir -p "$terraform_data_dir"
    echo "==> Using Terraform state $terraform_state_path"
    export TF_DATA_DIR="$terraform_data_dir"
    if [[ -d "$TF_DATA_DIR/modules" ]]; then
      echo "==> Refreshing Terraform module cache"
      rm -rf "$TF_DATA_DIR/modules"
    fi
    terraform init -input=false -reconfigure -backend-config="path=$terraform_state_path"
    if [[ -n "${HOMELAB_DELEGATED_REQUEST:-}" ]]; then
      local workspace
      workspace="$(terraform workspace show)" || exit 1
      [[ "$workspace" == default ]] || exit 1
    fi

    if [[ -n "$selection_file" || -n "$workload_pool" ]]; then
      review_dir="$(mktemp -d "$repo_root/.terraform/protection/$setup_name/$deployment_env/.review.XXXXXXXX")"
      trap 'rm -rf -- "$review_dir"' EXIT
    fi

    if [[ -n "$saved_plan" && "$plan_only" != true ]]; then
      apply_reviewed_plan
      exit 0
    fi

    terraform_args=()
    # Later files replace variable values; roots merge shared/tier network maps by name.
    platform_profile_path="$automation_root/config/platform.tfvars"
    if [[ -f "$platform_profile_path" ]]; then
      echo "==> Shared platform references $platform_profile_path"
      terraform_args+=("-var-file=$platform_profile_path")
    else
      echo "Shared platform profile missing; using legacy tier-local defaults." >&2
    fi
    # One reviewed consumer catalog for all tiers; local overrides follow it.
    # Recipes and publication state remain Tier 0-owned. See the template-catalog guide.
    template_catalog_path="$automation_root/templates/proxmox-catalog.tfvars"
    if [[ -f "$template_catalog_path" ]]; then
      echo "==> Shared template references $template_catalog_path"
      terraform_args+=("-var-file=$template_catalog_path")
    else
      echo "Shared template catalog missing; using legacy tier-local inputs. Refresh shared to migrate." >&2
    fi
    if [[ -n "$common_var_file_path" ]]; then
      terraform_args+=("-var-file=$common_var_file_path")
    fi
    if [[ -n "$environment_common_var_file_path" ]]; then
      terraform_args+=("-var-file=$environment_common_var_file_path")
    fi
    terraform_group_vars_arg="["
    terraform_group_vars_separator=""
    for group_vars_path in "${ansible_group_vars_paths[@]}"; do
      escaped_group_vars_path="${group_vars_path//\\/\\\\}"
      escaped_group_vars_path="${escaped_group_vars_path//\"/\\\"}"
      terraform_group_vars_arg+="$terraform_group_vars_separator\"$escaped_group_vars_path\""
      terraform_group_vars_separator=","
    done
    terraform_group_vars_arg+="]"

    terraform_args+=("-var-file=$var_file_path")
    if [[ -n "$environment_var_file_path" ]]; then
      terraform_args+=("-var-file=$environment_var_file_path")
    fi
    terraform_args+=("-var=ansible_inventory_path=$inventory_path")
    terraform_args+=("-var=ansible_group_vars_paths=$terraform_group_vars_arg")

    if [[ "$destroy" == true ]]; then
      if [[ "$plan_only" != true ]]; then
        retire_capacity_receipt
      fi
      if [[ "$plan_only" == true ]]; then
        terraform plan -destroy "${terraform_args[@]}"
      elif [[ "$auto_approve" == true ]]; then
        terraform destroy -input=false -auto-approve "${terraform_args[@]}"
      else
        terraform destroy "${terraform_args[@]}"
      fi

      exit 0
    fi

    if [[ -n "$saved_plan" || -n "$selection_file" || -n "$workload_pool" ]]; then
      prepare_reviewed_plan "${terraform_args[@]}"
      exit 0
    fi

    # Other setups retain Terraform's own planning and approval.
    if [[ "$plan_only" == true ]]; then
      terraform plan "${terraform_args[@]}"
    else
      retire_workload_receipt "$repo_root/.terraform/protection/$setup_name/$deployment_env"
      if [[ "$auto_approve" == true ]]; then
        terraform apply -input=false -auto-approve "${terraform_args[@]}"
      else
        terraform apply "${terraform_args[@]}"
      fi
    fi
  )
}

saved_plan_context() {
  local -a inputs=("${required_files[@]}" "$env_file_path")
  if [[ -n "$selection_file" ]]; then
    # The report includes the binary plan digest and survives deletion of a consumed plan.
    inputs+=("$selection_file" "$saved_plan.capacity.json")
  fi
  if [[ -n "$workload_pool" ]]; then
    inputs+=("$workload_pool" "$saved_plan.pool.json")
    if [[ -n "$workload_selection" && -z "$selection_file" ]]; then
      inputs+=("$workload_selection")
    fi
  fi
  python3 "$automation_root/scripts/saved-plan-context.py" \
    --repo "$repo_root" --shared "$automation_root" --setup "$setup_name" \
    --environment "$deployment_env" --state "$terraform_state_path" \
    "${inputs[@]}"
}

require_guest_handoff() {
  local input vars_file release="$protection_dir/handoff.json"
  local -a inputs=(--selection "$protection_dir/selection.json" --receipt "$protection_dir/applied.json"
                   --evidence "$protection_dir/guests.json" --setup "$setup_name" --environment "$deployment_env"
                   --inventory "$inventory_path" --output "$release")
  for input in selection.json applied.json guests.json; do
    if [[ ! -f "$protection_dir/$input" || -L "$protection_dir/$input" ]]; then
      echo "Missing or unsafe guest handoff input: $protection_dir/$input" >&2
      return 1
    fi
  done
  if [[ -f "$protection_dir/previous-handoff.json" ]]; then
    inputs+=(--previous "$protection_dir/previous-handoff.json")
  fi
  for vars_file in "${resolved_ansible_vars_paths[@]}"; do
    inputs+=(--vars "$vars_file")
  done
  # Resolve hosts in the same Ansible working directory and with the same overrides as installation.
  (cd "$ansible_dir" && python3 "$automation_root/scripts/check_guest_handoff.py" "${inputs[@]}") || return 1
  [[ -f "$release" && ! -L "$release" && -s "$release" ]]
}

run_ansible_playbooks() {
  echo "==> Running Ansible playbooks for $setup_name"
  (
    cd "$ansible_dir"
    ansible_args=("-i" "$inventory_path")
    for vars_file in "${resolved_ansible_vars_paths[@]}"; do
      ansible_args+=("-e" "@$vars_file")
    done

    for playbook in "${ansible_playbooks[@]}"; do
      ansible-playbook "${ansible_args[@]}" "$ansible_playbook_dir/$playbook"
    done
  )
}

if ! command -v ansible-playbook >/dev/null 2>&1; then
  echo "ansible-playbook is not installed on this deployment machine." >&2
  exit 1
fi

check_required_files
readonly saved_plan
load_env_file
selection_file=""
workload_pool=""
if [[ -n "$protection_dir" ]]; then
  if [[ "$plan_only" == false && "$terraform_only" == false && "$destroy" == false ]]; then
    retire_guest_handoff
  fi
  if [[ "$ansible_only" == false && -L "$protection_dir/applied.json" ]]; then
    echo "The applied receipt must not be a symbolic link." >&2
    exit 1
  fi
  if [[ "$ansible_only" == false && "$destroy" == false ]]; then
    selection_file="$protection_dir/selection.json"
    if [[ ! -f "$selection_file" || -L "$selection_file" ]]; then
      echo "Provide a reviewed, tier-local selection at $selection_file before planning or applying." >&2
      exit 1
    fi
    for key in "${!TF_CLI_ARGS@}"; do
      if [[ -n "${!key}" ]]; then
        echo "Unset $key. Protected capacity requires a complete, refreshed plan." >&2
        exit 1
      fi
    done
  fi
fi
if [[ "$ansible_only" == false ]]; then
  if [[ "$destroy" == false ]]; then
    configure_workload_pool "$repo_root" "$automation_root" "$setup_name" "$deployment_env"
  fi
  # Keep this small guard aligned with Kubernetes and standalone template publication.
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
export ANSIBLE_CONFIG="$ansible_dir/ansible.cfg"
export ANSIBLE_ROLES_PATH="$ansible_dir/roles:$automation_root/ansible/roles${ANSIBLE_ROLES_PATH:+:$ANSIBLE_ROLES_PATH}"
map_provider_env
run_control_node_precheck

if [[ "$ansible_only" == false ]]; then
  check_provider_env
  run_terraform
fi

if [[ "$plan_only" == true || "$terraform_only" == true ]]; then
  if [[ -n "$saved_plan" && "$plan_only" != true ]]; then
    rm -f -- "$saved_plan.applied.context"
  fi
  if [[ "$plan_only" == false && "$destroy" == false ]]; then
    print_deployment_record "$repo_root" "$setup_name ($deployment_env)" infrastructure
  fi
  exit 0
fi

if [[ "$destroy" == true ]]; then
  exit 0
fi

if [[ -n "$protection_dir" ]] && ! require_guest_handoff; then
  echo "Guest configuration held for $setup_name ($deployment_env). Check the selection and applied receipt." >&2
  echo "Record fresh Proxmox and guest observations in $protection_dir/guests.json." >&2
  if [[ -n "$saved_plan" ]]; then
    echo "Resume with the same --plan-file invocation. The applied checkpoint prevents reapplying Terraform." >&2
  else
    echo "After a successful apply, resume with --ansible-only and the same environment, inventory and variables." >&2
  fi
  exit 1
fi

reset_known_host_entries
run_ansible_playbooks
if [[ -n "$saved_plan" ]]; then
  rm -f -- "$saved_plan.applied.context"
fi
if [[ "$recipe" == deployment && "$playbook_override" != maintenance/* ]]; then
  print_deployment_record "$repo_root" "$setup_name ($deployment_env)"
fi
