#!/usr/bin/env bash
# Each example must re-export every output of its module, under the same
# name and with the same sensitive flag: the Custom Deployment page in the
# Hotdata app runs `terraform output -raw <name>` in examples/<variant>.
#
#   tests/outputs.sh
set -euo pipefail
cd "$(dirname "$0")/.."

# One line per output: <name> <sensitive>.
outputs() {
  awk '
    /^output "/ { if (name) print name, s; name = $2; gsub(/"/, "", name); s = "false" }
    name && /^  sensitive += true/ { s = "true" }
    END { if (name) print name, s }' "$1"
}

fail=0
for variant in eks ec2; do
  if ! diff -u <(outputs "modules/$variant/outputs.tf") <(outputs "examples/$variant/outputs.tf"); then
    echo "FAIL examples/$variant: outputs differ from modules/$variant (diff above)" >&2
    fail=1
  fi
  # And each one's value is the module's output of that name.
  bad=$(awk '
    /^output "/ { name = $2; gsub(/"/, "", name) }
    name && /^  value +=/ && $3 != "module.hotdata." name { print name }' "examples/$variant/outputs.tf")
  for name in $bad; do
    echo "FAIL examples/$variant: output $name is not module.hotdata.$name" >&2
    fail=1
  done
done
if ((fail == 0)); then echo "ok   example outputs"; fi
exit $fail
