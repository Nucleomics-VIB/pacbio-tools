#!/usr/bin/env bash
# test_rundata2tgz_bamcopy.sh
#
# Checks the subreads.bam copy (option -b) of smrtlink-tools/rundata2tgz.sh,
# issue #7:
#  - shellcheck reports no SC2320 ($? read after an echo);
#  - a good copy prints the real name of the copy, and the copy exists;
#  - a failed copy prints the error line and the script exits non-zero.
#
# The script runs on fake run data in a temporary folder. A fake pigz
# (gzip) is put on PATH. For the failed copy, a fake cp fails only for
# the .subreads.bam file.
#
# Usage: bash tests/test_rundata2tgz_bamcopy.sh
# Needs: shellcheck, tar, gzip, md5sum. Prints one PASS or FAIL line per check.
#
# Stephane Plaisance - VIB Nucleomics Core - 2026-12-17 v1.0

set -u

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
script="${repo}/smrtlink-tools/rundata2tgz.sh"

for tool in shellcheck tar gzip md5sum; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} is not installed" >&2
    exit 2
  fi
done

fails=0
pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; fails=$((fails + 1)); }

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT

# fake run data: one run folder with one flow-cell folder
mkdir -p "${work}/data/run1/1_A01" "${work}/bin" "${work}/badcp"
echo "bam" > "${work}/data/run1/1_A01/m1.subreads.bam"
echo "<x/>" > "${work}/data/run1/1_A01/m1.x.run.metadata.xml"

# fake pigz: the script asks for pigz, gzip does the same work here
printf '#!/bin/sh\nexec gzip -c\n' > "${work}/bin/pigz"
chmod 755 "${work}/bin/pigz"

# fake cp: fails for the subreads.bam file, else runs the real cp
real_cp=$(command -v cp)
cat > "${work}/badcp/cp" <<EOF
#!/bin/sh
case "\$1" in
  *.subreads.bam) echo "cp: fake failure" >&2; exit 1 ;;
esac
exec "${real_cp}" "\$@"
EOF
chmod 755 "${work}/badcp/cp"

# run the script with -b; $1 = extra PATH folders, $2 = output folder
run() {
  mkdir -p "$2"
  PATH="$1:${PATH}" bash "${script}" -S "${work}/data" -i run1 -o "$2" -b 2>&1
}

# check 1: no SC2320
n=$(shellcheck -f gcc "${script}" 2>/dev/null | grep -c "\[SC2320\]$")
if [ "${n}" -eq 0 ]; then
  pass "shellcheck reports no SC2320"
else
  fail "shellcheck reports SC2320 in ${n} places"
fi

# check 2: a good copy
out="${work}/good"
log=$(run "${work}/bin" "${out}")
copy="${out}/run1-1_A01_m1.subreads.bam"
if grep -qF "# subreads.bam file saved as ${copy}" <<<"${log}" && [ -f "${copy}" ]; then
  pass "a good copy prints the real name ${copy##*/}"
else
  fail "a good copy: no 'saved as ${copy}' line, or no copy"
fi

# check 3: a failed copy
out="${work}/bad"
log=$(run "${work}/bin:${work}/badcp" "${out}")
rc=$?
if [ "${rc}" -ne 0 ] \
  && grep -qF "something went wrong while copying subreads.bam" <<<"${log}" \
  && ! grep -qF "subreads.bam file saved as" <<<"${log}"; then
  pass "a failed copy prints the error line and exits ${rc}"
else
  fail "a failed copy: exit ${rc}, and no error line or a 'saved as' line"
fi

if [ "${fails}" -eq 0 ]; then
  echo "All checks passed."
else
  echo "${fails} check(s) failed."
  exit 1
fi
