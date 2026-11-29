# 2026-0068. Text::CSV required, not recommended

**Status:** shipped in v0.5.1

**Decisions:** D1 settled: Text::CSV a runtime requirement, as
JSON::MaybeXS is, superseding 2026-0049's D1.

**Origin:** roadmap, added 2026-11-29, from Ekorn-Pipeline-Futures'
how-to, whose CSV recipe needed Text::CSV installed by hand and in CI
(Ekorn-Pipeline-Futures aaf5b5ef27fcb4794942fd277405e56c2c4d1e66)

**Started:** 2026-11-29

**Finished:** 2026-11-29

## Background

2026-0049 made Text::CSV a recommendation, so that Ekorn depends on
nothing it doesn't need to run values through stages, and so that
DBIx-Squirrel's users don't get it through Ekorn. Installers don't
follow a dependency's recommendations, though, so each distribution
built on Ekorn repeats it: DBIx-Squirrel's `cpanfile` recommends
Text::CSV itself; Ekorn-Pipeline-Futures requires it on develop, and
its CI's how-to job installs it by name; and each reader of a guide
with a CSV recipe has a step more. JSON, the same kind of feature, is
a requirement (2026-0034's D1). Text::CSV falls back to its own
pure-Perl parser when Text::CSV_XS isn't there, as JSON::MaybeXS does,
so it needs no compiler.

## Decisions

- [x] **D1.** Is Text::CSV required, as JSON::MaybeXS is? Yes, Iain
  decided on 2026-11-29, superseding 2026-0049's D1, which weighed the
  same question the other way on 2026-11-24. A recommendation costs
  each distribution built on Ekorn, and each reader, a step that a
  requirement does once, and Text::CSV is light; JSON already bent the
  rule the same way. DBIx-Squirrel's users get Text::CSV whether they
  read CSV or not, which is the cost, and a small one with its
  pure-Perl fallback. It adds and changes nothing, so it's a v0.5.x,
  within DBIx-Squirrel's range.

## The plan

**What:** Text::CSV in `cpanfile`'s `requires`; `from_csv` and
`to_csv` still loading it when first called, so a program that never
reads CSV doesn't load it, and still croaking "Can't load Text::CSV,
which %s needs" if it's there but broken; the message for its being
missing, "Can't find Text::CSV, which %s needs; install it from CPAN",
and its test, gone, with its DIAGNOSTICS entry; the docs, how-to,
reference and POD, saying it's required, not to install it; `Changes`;
a message to DBIx-Squirrel that it may drop its own recommendation;
and, once released, Ekorn-Pipeline-Futures dropping its develop
requirement and its CI's install of it.

**Why:** one requirement here, in place of a recommendation repeated by
every distribution built on Ekorn and a step for every reader.

**Steps:**

1. `cpanfile`, `META.json`, `lib/Ekorn/Pipeline/CSV.pm`, its tests,
   the docs and manuals, and `Changes`, in one commit.
2. A release, v0.5.1, as `docs/MAINTAINING.md` says, which Iain agrees.
3. The message to DBIx-Squirrel, and Ekorn-Pipeline-Futures' and
   -Workers' `cpanfile` and CI, after the release.

**Done when:** v0.5.1 is on CPAN requiring Text::CSV, and nothing built
on Ekorn names it for itself.

## What happened

- **Step 1, 2026-11-29:** as planned, with three things the plan
  didn't name. Text::CSV missing now croaks "Can't load Text::CSV,
  which %s needs: %s", whose second part says it can't be located, so
  `t/31-csv-without-text-csv.t` keeps its case for it, with that
  message. `t/30-csv.t` no longer skips without Text::CSV. CI's
  `minimal` job, which fails if a recommended module is installed, no
  longer looks for Text::CSV, as cpanm now installs it there. The
  roadmap item stays in Now, though `Changes` has it, as Done when
  needs the release.
- **Step 2, 2026-11-29:** v0.5.1 released, its tarball's tests passing
  from the tag, and indexed by MetaCPAN that afternoon; cpanmetadb,
  which cpanm reads, listed it about an hour after.
- **Step 3, 2026-11-29:** Ekorn-Pipeline-Futures requires Ekorn v0.5.1
  or later, so the how-to's CSV recipes, its develop requirements and
  its CI name Text::CSV no more (Ekorn-Pipeline-Futures
  8431c3c9bea3ea2ecced4ec33412f2ff7f520ac5); a v0.5.0 already
  installed would otherwise be kept, without it. Ekorn-Pipeline-Workers
  never named it. DBIx-Squirrel's session had its reaction ready, raising
  its floor to v0.5.1, so Iain passed the release on to it himself, in
  place of a task in its `TODO.md`; its own Text::CSV lines are its
  session's to drop.
- **Outcome:** Done when is met for this repository and its two new
  distributions; DBIx-Squirrel's part is with its session.
