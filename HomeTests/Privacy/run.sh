#!/usr/bin/env bash
# No account, keys, device or traffic required.
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc -std=gnu11 -Wall -Wextra -Werror HomeTests/Privacy/policy.c -o "$work/policy"
"$work/policy"
python3 HomeTests/Privacy/regression.py
