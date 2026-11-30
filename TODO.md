# Planned work

## Workers: take Futures from CPAN, not from git

**From:** Ekorn-Pipeline's session, 2026-11-30 (a follow-up to
2026-0065's D11, found at Ekorn-Pipeline-Workers v0.1.1's release)

**Waiting on:** nothing. Ekorn-Pipeline-Futures has been on CPAN since
v0.1.0, on 2026-11-29.

**What:** four changes to Ekorn-Pipeline-Workers:

1. **`cpanfile`:** require `Ekorn::Pipeline::Futures` on develop, and
   drop the comment there that says CI installs it from git. Run
   `minil build`, and commit what it changes in `META.json`.
2. **`.github/workflows/test.yml`:** in the `howto` job, remove the step
   "Ekorn::Pipeline::Futures, from git", and add
   `Ekorn::Pipeline::Futures` to `install-modules`. In the `coverage`
   job, remove the step too: it installs `--with-develop`, so the
   `cpanfile` covers it. Correct the comments above both jobs and keep
   the jobs' names, which `main`'s ruleset requires.
3. **`docs/MAINTAINING.md`:** "The recipes need
   Ekorn::Pipeline::Futures" says it isn't on CPAN: say that it's a
   develop requirement, and drop the install from its working copy.
4. **`docs/MAINTAINING.md`, "Installed in other libraries",** says to
   reinstall from the working copy until the first release, which has
   been. Futures' `docs/MAINTAINING.md` has the same paragraph. Correct
   or drop both.

**Why:** D11 took Futures from its git `develop`, with `cpanfile` to
name it once v0.1.0 was out. Until it does, Workers' CI tests its
recipes against unreleased Futures rather than what users get, and
installs a fixed Ekorn v0.5.1 by its path, though v0.5.3 is out. That
path was there because cpanmetadb didn't find the range on v0.5.1's
release day.

**Files:** in Ekorn-Pipeline-Workers, `cpanfile`, `META.json`,
`.github/workflows/test.yml` and `docs/MAINTAINING.md`; in
Ekorn-Pipeline-Futures, `docs/MAINTAINING.md`. Note in 2026-0065's
record, under What happened, that D11's last part is done.

**Check it's done:** `grep -rn 'git@develop\|v0.5.1.tar.gz'
.github/workflows/test.yml` in Workers finds nothing; CI is green on
every job, the how-to's on Linux, macOS and Windows included; and the
how-to job's log shows Futures v0.1.1 or later, and Ekorn v0.5.3 or
later, installed from CPAN. Then remove this task, and the file with
it, in the commit that does it.
