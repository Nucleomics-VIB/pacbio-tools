#!/usr/bin/env bash
# test_botthom_findings.sh
#
# Checks the Bot'Thom Code risks Findings of issue #5:
#  - the 3 real shellcheck Findings (SC2068, SC1101, SC2070) do not come back;
#  - each verdict in .botthom/verdicts.yaml still matches its number of places.
#
# Usage: bash tests/test_botthom_findings.sh
# Needs: shellcheck. Prints one PASS or FAIL line per check.
#
# Stephane Plaisance - VIB Nucleomics Core - 2026-12-16 v1.0

set -u

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "${repo}" || exit 2

if ! command -v shellcheck >/dev/null 2>&1; then
  echo "shellcheck is not installed" >&2
  exit 2
fi

fails=0

# count the places of one shellcheck rule in one file
places() {
  local rule="$1" file="$2"
  shellcheck -f gcc "${file}" 2>/dev/null | grep -c "\[${rule}\]$"
}

check() {
  local label="$1" want="$2" got="$3"
  if [ "${got}" -eq "${want}" ]; then
    echo "PASS ${label} (${got} places)"
  else
    echo "FAIL ${label}: want ${want} places, got ${got}"
    fails=$((fails + 1))
  fi
}

# the 3 real Findings: no place left
check "SC2068 pbcromwell_scripts/run_pbcromwell_pb_mv_ccs.sh" 0 \
  "$(places SC2068 pbcromwell_scripts/run_pbcromwell_pb_mv_ccs.sh)"
check "SC1101 smrtlink-tools/copy_ccs-demux_results.sh" 0 \
  "$(places SC1101 smrtlink-tools/copy_ccs-demux_results.sh)"
check "SC2070 smrtlink-tools/rundata2tgz.sh" 0 \
  "$(places SC2070 smrtlink-tools/rundata2tgz.sh)"

# the verdict file: each rule, path and places entry matches shellcheck
verdicts=.botthom/verdicts.yaml
n=0
rule="" path=""
while IFS= read -r line; do
  case "${line}" in
    *"- rule: "*) rule=$(sed -E 's/.*rule: "?([^"]*)"?.*/\1/' <<<"${line}") ;;
    *"path: "*) path=$(sed -E 's/.*path: "?([^"]*)"?.*/\1/' <<<"${line}") ;;
    *"places: "*)
      want=$(sed -E 's/.*places: ([0-9]+).*/\1/' <<<"${line}")
      if [ ! -f "${path}" ]; then
        echo "FAIL verdict ${rule} ${path}: file not found"
        fails=$((fails + 1))
      else
        check "verdict ${rule} ${path}" "${want}" "$(places "${rule}" "${path}")"
      fi
      n=$((n + 1))
      ;;
  esac
done < "${verdicts}"
check "verdict entries in ${verdicts}" 3 "${n}"

if [ "${fails}" -eq 0 ]; then
  echo "All checks passed."
else
  echo "${fails} check(s) failed."
  exit 1
fi
