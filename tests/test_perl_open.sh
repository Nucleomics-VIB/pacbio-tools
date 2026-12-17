#!/usr/bin/env bash
# test_perl_open.sh
#
# Checks the open calls of the Perl scripts, issue #6 (Bot'Thom Finding
# perlcritic InputOutput::ProhibitTwoArgOpen):
#  - each Perl file of the repo passes "perl -c";
#  - no Perl file has a two-argument open (the mode is always a separate
#    argument: '<', '>', '>>', '-|' or '|-');
#  - the scripts that read or write through samtools give the file name to
#    samtools as one argument, with no shell: a name with a space and a ";"
#    reaches samtools unchanged, and the shell code in it does not run.
#
# A fake samtools is put on PATH. It writes its arguments to a log file, one
# per line. With "-o FILE" it copies its input to FILE, else it prints a
# small SAM file (one read pair, sorted by read name).
#
# Usage: bash tests/test_perl_open.sh
# Needs: perl, git. Prints one PASS or FAIL line per check.
#
# Stephane Plaisance - VIB Nucleomics Core - 2026-12-17 v1.0

set -u

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

for tool in perl git; do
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

mapfile -t perl_files < <(git -C "${repo}" ls-files '*.pl' '*.pm')
if [ "${#perl_files[@]}" -eq 0 ]; then
  fail "no Perl file found in the repo"
fi

# check 1: perl -c
for f in "${perl_files[@]}"; do
  if perl -c "${repo}/${f}" >/dev/null 2>&1; then
    pass "perl -c ${f}"
  else
    fail "perl -c ${f}"
  fi
done

# check 2: no two-argument open. An open statement starts a line, or comes
# after "(", ";" or "&&". Comment lines are skipped.
for f in "${perl_files[@]}"; do
  bad=$(perl -ne '
    next if /^\s*#/;
    while (/(?:^|[;(]|&&)\s*\(?\s*open\b\s*\(?\s*(?:my\s+)?[\$\w]+\s*,\s*(.*)/g) {
      my $rest = $1;
      print "$.\n" unless $rest =~ /^([\x27"])(?:<|>|>>|\+<|\+>|-\||\|-)\1\s*,/;
    }' "${repo}/${f}" | paste -sd, -)
  if [ -z "${bad}" ]; then
    pass "no two-argument open in ${f}"
  else
    fail "two-argument open in ${f}, line(s) ${bad}"
  fi
done

# fake samtools
mkdir -p "${work}/bin" "${work}/run"
cat > "${work}/bin/samtools" <<'EOF'
#!/bin/sh
for a in "$@"; do printf '%s\n' "$a"; done >> "${SAMTOOLS_LOG}"
echo "--" >> "${SAMTOOLS_LOG}"
out=""
prev=""
for a in "$@"; do
  [ "${prev}" = "-o" ] && out="${a}"
  prev="${a}"
done
if [ -n "${out}" ]; then
  cat > "${out}"
  exit 0
fi
printf '@HD\tVN:1.6\tSO:queryname\n'
printf 'r1\t65\tchr1\t100\t60\t4M\t=\t200\t0\tACGT\t!!!!\n'
printf 'r1\t129\tchr1\t200\t60\t4M\t=\t100\t0\tACGT\t!!!!\n'
EOF
chmod 755 "${work}/bin/samtools"

# the input name: a space and shell code. The file need not exist: the fake
# samtools does not read it.
name='in put;touch pwned.bam'
printf 'r1\n' > "${work}/run/names.txt"
export SAMTOOLS_LOG="${work}/samtools.log"

# $1 = label; the rest = the command. Runs in ${work}/run with the fake
# samtools first on PATH, then checks the log and the pwned file.
check_pipe() {
  local label="$1"
  shift
  rm -f "${SAMTOOLS_LOG}" "${work}/run/pwned.bam"
  (cd "${work}/run" && PATH="${work}/bin:${PATH}" "$@") >"${work}/out.txt" 2>&1
  local rc=$?
  if [ "${rc}" -ne 0 ]; then
    fail "${label}: exit ${rc}: $(head -c 300 "${work}/out.txt")"
  elif ! grep -qxF "${name}" "${SAMTOOLS_LOG}" 2>/dev/null; then
    fail "${label}: samtools did not get the file name as one argument"
  elif [ -e "${work}/run/pwned.bam" ]; then
    fail "${label}: the shell code in the file name ran"
  else
    pass "${label}: samtools gets the file name as one argument, no shell"
  fi
}

check_pipe "SamKeepReadNames.pl" \
  perl "${repo}/bam-utils/SamKeepReadNames.pl" "${name}" names.txt
if grep -q "^r1	" "${work}/out.txt"; then
  pass "SamKeepReadNames.pl: prints the read that is in the list"
else
  fail "SamKeepReadNames.pl: does not print the read that is in the list"
fi

check_pipe "filtermappings.pl" \
  perl "${repo}/bam-utils/filtermappings.pl" "${name}" chr1
if grep -q "^r1	65	" "${work}/out.txt"; then
  pass "filtermappings.pl: prints the read pair on chr1"
else
  fail "filtermappings.pl: does not print the read pair on chr1"
fi

check_pipe "bam_size-filter.pl -b" \
  perl "${repo}/bam-utils/bam_size-filter.pl" -i "${name}" -m 1 -x 1000 -b
bam_out="${work}/run/in put;touch pwned_gt1_lt1000.bam"
if grep -qxF -- "-o" "${SAMTOOLS_LOG}" && [ -s "${bam_out}" ] \
    && grep -q "^r1	" "${bam_out}"; then
  pass "bam_size-filter.pl -b: samtools writes the BAM file with -o"
else
  fail "bam_size-filter.pl -b: no BAM file written with -o"
fi

if [ "${fails}" -eq 0 ]; then
  echo "All checks passed."
  exit 0
fi
echo "${fails} check(s) failed."
exit 1
