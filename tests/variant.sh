# Scenario for OMATOSH_VARIANT sessions (renamed, noplugin): Omarchy changed under Glassy.
# Glassy must stay silent: no config errors at load or reload, and Omarchy's own behaviour.
# shellcheck shell=bash
# Sourced by session.sh.
failed=0
echo "variant: ${OMATOSH_VARIANT:-none}"
report() { # report WHAT: PASS when there are no config errors
  local errors
  errors=$(hc configerrors)
  if [[ -z $errors ]]; then echo "PASS: no config errors $1"; else echo "FAIL: config errors $1: $errors"; failed=1; fi
}
report "at load"
hc reload >/dev/null; sleep 2
report "after reload"
launch foot -T "Variant" sh -c 'exec sleep 600'
sleep 3
echo "buttons alignment: $(hc getoption plugin:hyprbars:bar_buttons_alignment | head -1)"
echo "bar height: $(hc getoption plugin:hyprbars:bar_height | head -1)"
echo "windows: $(hc -j clients | jq length), bar plugin loaded: $(hc plugin list | head -1)"
shot "variant-${OMATOSH_VARIANT:-none}"
exit "$failed"
