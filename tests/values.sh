#!/usr/bin/env bash
# The Terraform stacks' helm_values output against the Custom Deployment page.
#
#   tests/values.sh            check
#   tests/values.sh --update   rewrite the expected files
#
# Both stacks print modules/helm-values' output. For each
# fixtures/<case>.vars.json (the module's inputs) it must produce
# fixtures/<case>.values.yaml exactly.
# The Custom Deployment page in the Hotdata app keeps copies of the same
# .values.yaml files, and its tests check that it writes them from the
# matching answers. These files are the source of truth: change a fixture
# here and in the page's copies at once, or the two drift apart.
#
# Needs terraform. Renders with `terraform console` in the module, which has
# no providers: no init, nothing applied.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
update=${1:-}
module=$here/../modules/helm-values
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail=0

for vars in "$here"/fixtures/*.vars.json; do
  case=$(basename "$vars" .vars.json)
  want=$here/fixtures/$case.values.yaml
  # jsonencode, so the console prints one JSON string and no heredoc framing.
  if ! got=$(terraform -chdir="$module" console -var-file="$vars" <<<'jsonencode(local.yaml)' 2>&1); then
    echo "FAIL $case: $got" >&2
    fail=1
    continue
  fi
  python3 -c 'import json, sys; sys.stdout.write(json.loads(json.loads(sys.stdin.read())))' \
    <<<"$got" >"$work/$case.yaml"
  if [[ $update == --update ]]; then
    cp "$work/$case.yaml" "$want"
    echo "wrote $want"
  elif ! diff -u "$want" "$work/$case.yaml"; then
    echo "FAIL $case: helm_values differs from $want (diff above)" >&2
    fail=1
  else
    echo "ok   $case"
  fi
done

# Both stacks must print the module's output, not values of their own.
for stack in examples/eks examples/ec2; do
  if ! grep -qF 'source = "../../modules/helm-values"' "$here/../$stack/outputs.tf" ||
    ! grep -qF 'value       = module.helm_values.yaml' "$here/../$stack/outputs.tf"; then
    echo "FAIL $stack/outputs.tf: helm_values must be module.helm_values.yaml" >&2
    fail=1
  fi
done

exit $fail
