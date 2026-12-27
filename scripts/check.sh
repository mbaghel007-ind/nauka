#!/usr/bin/env bash
# Every quality gate, run side by side. The laptop and the pipelines use this same
# file. Changes nothing in AWS and needs no AWS access.
# shellcheck disable=SC2329 # The functions are called through check().
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

# infra/cluster/draft is not checked: it reads gitops/ files that do not exist yet.
layers=(access foundation cluster)

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
names=()
pids=()

# A missing tool fails its check, so a gap can never look like a pass.
check() {
  local name="$1"
  shift
  names+=("$name")
  "$@" > "$logs/$name" 2>&1 &
  pids+=("$!")
}

validate_layer() {
  terraform -chdir="infra/$1" init -backend=false -input=false -lockfile=readonly -no-color &&
    terraform -chdir="infra/$1" validate -no-color &&
    terraform -chdir="infra/$1" test -no-color
}

lint_terraform() {
  local config="$PWD/.tflint.hcl" layer
  tflint --init --config="$config" || return 1
  for layer in "${layers[@]}"; do
    tflint --chdir="infra/$layer" --config="$config" || return 1
  done
}

scan_checkov() {
  checkov --directory . --config-file .checkov.yaml
}

scan_trivy() {
  local target failed=0
  for target in bootstrap "${layers[@]}"; do
    trivy config --quiet --exit-code 1 --severity MEDIUM,HIGH,CRITICAL \
      --ignorefile .trivyignore.yaml --skip-dirs '**/draft' "infra/$target" || failed=1
  done
  return "$failed"
}

scan_secrets() {
  gitleaks git --no-banner --redact . && gitleaks git --staged --no-banner --redact .
}

check format terraform fmt -check -diff -recursive infra
for layer in "${layers[@]}"; do check "validate-and-test-$layer" validate_layer "$layer"; done
check tflint lint_terraform
check checkov scan_checkov
check trivy scan_trivy
check gitleaks scan_secrets
check actionlint actionlint
check shellcheck shellcheck scripts/*.sh

failed=0
results=()
for i in "${!pids[@]}"; do
  if wait "${pids[$i]}"; then
    results+=("PASS  ${names[$i]}")
  else
    results+=("FAIL  ${names[$i]}")
    failed=1
    echo "----- ${names[$i]} -----"
    cat "$logs/${names[$i]}"
  fi
done

echo
printf '%s\n' "${results[@]}"
exit "$failed"
