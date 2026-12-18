#!/usr/bin/env bash
# Shared by the tier guest and Kubernetes wrappers. The caller sets pipefail and umask 077.

configure_workload_pool() {
  local repo="$1" shared_root="$2" setup="$3" environment="$4" key
  local directory="$repo/.terraform/protection/$setup/$environment"
  workload_pool=""
  workload_selection=""
  if [[ "$setup" != kubernetes && ( -e "$directory/selection.json" || -L "$directory/selection.json" ) ]]; then
    workload_selection="$directory/selection.json"
    if [[ ! -f "$workload_selection" || -L "$workload_selection" ]]; then
      echo "Expected a regular local guest selection: $workload_selection" >&2
      return 1
    fi
  fi
  if [[ ! -e "$directory/pool.json" && ! -L "$directory/pool.json" ]]; then
    if [[ -n "$workload_selection" ]]; then
      python3 -c 'import json, sys
with open(sys.argv[1], "rb") as stream:
    if "topology" in json.load(stream):
        sys.exit("The guest selection requires pool.json alongside selection.json.")' "$workload_selection" || return 1
    fi
    return 0
  fi

  workload_pool="$directory/pool.json"
  if [[ ! -f "$workload_pool" || "$(realpath -e -- "$workload_pool")" != "$workload_pool" ]]; then
    echo "Expected a regular tier-local pool: $workload_pool" >&2
    return 1
  fi
  if [[ ! "${repo##*/}" =~ (^|-)tier-([012])$ ]]; then
    echo "Cannot identify the owning tier of $repo for the workload check." >&2
    return 1
  fi
  workload_root="tier-${BASH_REMATCH[2]}/$setup"
  workload_environment="$environment"
  workload_checker="$shared_root/scripts/check_workload.py"
  for key in "${!TF_CLI_ARGS@}"; do
    if [[ -n "${!key}" ]]; then
      echo "Unset $key. Workload review requires a complete, refreshed plan." >&2
      return 1
    fi
  done
}

check_workload_plan() {
  local mode="$1" plan="$2" receipt="$2.pool.json"
  shift 2
  if [[ -z "$workload_pool" ]]; then
    if [[ -e "$receipt" || -L "$receipt" ]]; then
      echo "Missing pool.json for the saved workload review. Review a new plan." >&2
      return 1
    fi
    return 0
  fi
  if [[ ! -f "$plan" || -L "$plan" || ! -f "$workload_pool" || -L "$workload_pool" \
      || -L "$receipt" || ( "$mode" == verify && ( ! -f "$receipt" || ! -s "$receipt" ) ) ]]; then
    echo "Missing or unsafe workload review inputs. Review a new plan." >&2
    return 1
  fi
  local -a options=(--root "$workload_root" --environment "$workload_environment"
                    --plan-file "$plan" --pool "$workload_pool" --output "$receipt")
  if [[ -n "$workload_selection" ]]; then
    options+=(--selection "$workload_selection")
  fi
  # Never persist raw plan JSON. A failing producer invalidates even a complete JSON document.
  if ! terraform "$@" show -json "$plan" | python3 "$workload_checker" "$mode" "${options[@]}" \
      || [[ ! -f "$receipt" || ! -s "$receipt" || -L "$receipt" ]]; then
    echo "Workload $mode check failed. Refusing this plan." >&2
    return 1
  fi
  if [[ "$mode" == verify ]]; then
    verified_workload_digest="$(sha256sum < "$receipt")" || return 1
  fi
}

# Once a provider write starts, even a failed operation may have changed placement.
retire_workload_receipt() {
  local receipt="$1/applied.pool.json"
  if [[ -e "$receipt" || -L "$receipt" ]]; then
    if [[ ! -f "$receipt" || "$(realpath -e -- "$receipt")" != "$receipt" ]]; then
      echo "Unsafe workload receipt: $receipt" >&2
      return 1
    fi
    mv -fT -- "$receipt" "$1/previous-applied.pool.json"
  fi
}

record_workload_receipt() {
  [[ -n "$workload_pool" ]] || return 0
  # A temporary plan is removed at exit. Keep only the reviewed, scoped receipt.
  local directory="${workload_pool%/*}" temporary
  temporary="$(mktemp "$directory/.applied.pool.XXXXXXXX")" || return 1
  if [[ ! -f "$1.pool.json" || -L "$1.pool.json" ]] || ! cat -- "$1.pool.json" > "$temporary" || \
      [[ "$(sha256sum < "$temporary")" != "$verified_workload_digest" ]] || \
      ! mv -fT -- "$temporary" "$directory/applied.pool.json"; then
    rm -f -- "$temporary"
    echo "Provider applied but the workload receipt could not be recorded. Reconcile before retrying." >&2
    return 1
  fi
}
