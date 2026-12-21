#!/bin/bash
# Runs every scenario in a private session: behave and look for both themes, and the two variants.
# Needs a few minutes. Screenshots and logs go to OUTDIR (default: a folder made for the run).
#   tests/all.sh [OUTDIR]
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
out=${1:-$(mktemp -d "${TMPDIR:-/tmp}/omatosh-tests.XXXXXX")}
failed=0
for theme in glassy glassy-light; do
  echo "== behave $theme"
  mkdir -p "$out"
  "$here/session.sh" "$theme" "$here/behave.sh" "$out/behave-$theme" >"$out/behave-$theme.txt" 2>&1 || failed=1
  echo "$(grep -c '^PASS' "$out/behave-$theme.txt") passed, $(grep -c '^FAIL' "$out/behave-$theme.txt") failed"
  grep '^FAIL' "$out/behave-$theme.txt"
  "$here/session.sh" "$theme" "$here/look.sh" "$out/look-$theme" >/dev/null || failed=1
done
for variant in renamed noplugin; do
  echo "== variant $variant"
  OMATOSH_VARIANT=$variant "$here/session.sh" glassy "$here/variant.sh" "$out/variant-$variant" || failed=1
done
echo "screenshots and logs: $out"
exit "$failed"
