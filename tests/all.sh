#!/bin/bash
# Runs every scenario in a private session: behave, look, settings, bar and terminals for both themes, and the two variants.
# Takes under a minute. Screenshots and logs go to OUTDIR (default: a folder made for the run).
#   tests/all.sh [OUTDIR]
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
out=${1:-$(mktemp -d "${TMPDIR:-/tmp}/omatosh-tests.XXXXXX")}
mkdir -p "$out"

# Every session is private, so they all run at once. Each line: name, theme, scenario, variant.
jobs=(
  "behave-glassy glassy behave" "behave-glassy-light glassy-light behave"
  "look-glassy glassy look" "look-glassy-light glassy-light look"
  "settings-glassy glassy settings" "settings-glassy-light glassy-light settings"
  "bar-glassy glassy bar" "bar-glassy-light glassy-light bar"
  "terminals-glassy glassy terminals" "terminals-glassy-light glassy-light terminals"
  "variant-renamed glassy variant renamed" "variant-noplugin glassy variant noplugin"
)
pids=()
for job in "${jobs[@]}"; do
  read -r name theme scenario variant <<<"$job"
  OMATOSH_VARIANT=$variant "$here/session.sh" "$theme" "$here/$scenario.sh" "$out/$name" >"$out/$name.txt" 2>&1 &
  pids+=("$!")
done

failed=0
for i in "${!jobs[@]}"; do
  read -r name _ <<<"${jobs[$i]}"
  if wait "${pids[$i]}" && ! grep -q '^FAIL' "$out/$name.txt"; then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    cat "$out/$name.txt"
    failed=1
  fi
done
echo "screenshots and logs: $out"
exit "$failed"
