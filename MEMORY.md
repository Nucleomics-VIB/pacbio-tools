# MEMORY.md — pacbio-tools

## Now / Next

- Issue Pilot Work session runs on Nucleomics-VIB/pacbio-tools#12: another session does not continue it.
  **Done** (2026-12-20): the check passes, no code change. Bot'Thom ran a full Repo scan of
  `8cc1336` (merge of PR #13) on 2026-12-17. `botthom_open_findings.sh --code-risks` (ai-skills)
  prints "OK: no open HIGH or MEDIUM Code risks Finding" and exits 0. The 6
  `InputOutput::ProhibitTwoArgOpen` Findings are resolved; the 3 Findings of
  `.botthom/verdicts.yaml` still show as False positive. No steps after the merge, so no
  follow-up issue.
- Issue Pilot Work session runs on Nucleomics-VIB/pacbio-tools#6: another session does not continue it.
  **Done** (2026-12-17): PR #13 merged. The Bot'Thom scan of `9ede092` showed the 3 verdict Findings
  as False positive, but 6 MEDIUM perlcritic `InputOutput::ProhibitTwoArgOpen` Findings were open.
  PR #13 changes them to three-argument `open` (pipes to samtools in list form). Check:
  `bash tests/test_perl_open.sh` prints "All checks passed.". Step after the merge: #12 (check the
  next Repo scan of main with ai-skills `scripts/botthom_open_findings.sh --code-risks`). Bot'Thom
  scans each new commit of main by itself.
- Issue Pilot Work session runs on Nucleomics-VIB/pacbio-tools#7: another session does not continue it.
  **Done** (2026-12-17): PR #11 merged. `rundata2tgz.sh -b` now tests the `cp` directly and
  prints the real copy name (v1.1.7). Check: `bash tests/test_rundata2tgz_bamcopy.sh` prints
  "All checks passed.". No steps after the merge, so no follow-up issue.
- Issue Pilot Work session runs on Nucleomics-VIB/pacbio-tools#5: another session does not continue it.
  **Done** (2026-12-16): PR #8 merged. It fixes 3 shellcheck Findings (SC2068, SC1101, SC2070),
  adds `.botthom/verdicts.yaml` (3 false Findings) and `tests/test_botthom_findings.sh`. Check:
  `bash tests/test_botthom_findings.sh` prints "All checks passed.". Step after the merge: #6
  (new Bot'Thom Repo scan). Separate bug: #7 (rundata2tgz.sh `$?` after `echo`).
- Issue #2 (`qc-tools/countfasta.py`) is done: PR #3 merged on 2026-08-28. Check:
  `python3 qc-tools/test_countfasta.py` (22 tests). The facts below are about that work.

## Key decisions (this session)

- **Language = Python**, decided on measurements, not taste. On a 491 MB synthetic assembly:
  C++ 0.83 s / Perl 2.13 s / numpy 2.38 s / **shipped Python 4.37 s** / naive Python 10.34 s.
  C++ was rejected: only ~5x, and it needs a build step in a repo that has none. Perl was
  rejected on *licensing*, not speed — same language + same task + same output makes
  accidental convergence on the original's expression likely and hard to defend.
- **Histogram bins stay 1-based** (`1:100`, `101:200`; length 100 -> first bin). The original
  was 0-based (`0:99`, `100:199`). Documented in README, pinned by a test. This is the one
  change an external parser would notice.
- **Clean-room wall kept intact.** The implementing agent never read the Perl. A separate
  walled subagent read it and emitted a behaviour-only manifest (no code, syntax, identifiers
  or algorithm description). The user chose this over a direct read.
- Original's reported quantities are a **strict subset** of the replacement's — the extractor
  looked specifically for extras and found none.
- **No callsites ever existed.** Searched every revision, every path, case-insensitively,
  plus `strings` on the wiki PDFs: only `NOTICE.md` has ever mentioned `countFasta`. The
  "swap" is therefore additive only — nothing to rewire.

## Original's bugs deliberately NOT reproduced

Recorded because they will make our numbers differ from the old output, legitimately:

- byte-identical FASTA headers were **merged** into one sequence of summed length
- CRLF (Windows) FASTA: every sequence line dropped -> reported **all zeros**
- empty input: fatal division-by-zero part-way through the report, no `GC %` line
- N25/50/75 count was the *rank* of the threshold sequence, contradicting its own printed
  sentence ("the N sequences >= L"); ours counts all sequences at or above the threshold
- no gzip, no stdin, no `-h`, no `--version`; invalid `-i` silently defaulted (ours warns)

## Verification method (reproducible)

```bash
python3 qc-tools/test_countfasta.py     # 22 tests, stdlib only -> OK
```

Also done, in the (ephemeral) scratchpad: a naive line-based oracle and a naive whole-file
verifier written from the manifest definitions, both structurally unlike the shipped block
scanner. 10/10 edge-case agreement and full agreement on a 491 MB file across 9 configs.
Worth rebuilding if the implementation changes shape again.

**Perf trap already hit once, do not reintroduce:** searching for the legacy `\n;` comment
marker once per *record* costs a full scan of the remaining block every time (9.25 s -> 4.37 s
when hoisted to once per *block* via `has_comment`). Profile before optimising: the first
"optimisation" attempt (bytes instead of str) changed nothing because the real cost was the
per-line Python loop, not the character counting.

## Blocked / needs the user

- **Merge PR #3.** `gh pr merge 3 --rebase --delete-branch` was blocked by the auto-mode
  classifier; it is the last step and has to come from the user. Nothing else is outstanding.
- Resolved 2026-08-28: the earlier block on `git show d3a9125^:qc-tools/countFasta.pl` and on
  running `perl` no longer applies, so the head-to-head ran inside the session after all.
