#!/usr/bin/env bash
# EC2 accepts only these characters in a security group's or rule's
# description, and refuses the whole resource otherwise, at apply time:
#   a-z A-Z 0-9 space . _ - : / ( ) # , @ [ ] + = & ; { } ! $ *
# Neither terraform validate nor tflint checks this, so this does.
#
#   tests/sg-descriptions.sh
set -euo pipefail
cd "$(dirname "$0")/.."
allowed='^[][a-zA-Z0-9 ._:/()#,@+=&;{}!$*-]*$'
fail=0
for f in examples/*/*.tf; do
  # Descriptions inside aws_security_group* and aws_vpc_security_group_*
  # resources, by brace depth from the resource line.
  while IFS=: read -r line desc; do
    if [[ ! $desc =~ $allowed ]] || ((${#desc} > 255)); then
      echo "FAIL $f:$line: description EC2 refuses: \"$desc\"" >&2
      fail=1
    fi
  done < <(awk '
    /^resource "aws_(vpc_)?security_group/ { inside = 1; depth = 0 }
    inside {
      if ($1 == "description" && $2 == "=" && match($0, /"[^"]*"/))
        print NR ":" substr($0, RSTART + 1, RLENGTH - 2)
      depth += gsub(/\{/, "{") - gsub(/\}/, "}")
      if (depth == 0 && /\}/) inside = 0
    }' "$f")
done
if ((fail == 0)); then echo "ok   security group descriptions"; fi
exit $fail
