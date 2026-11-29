# Change records

How each planned change to Ekorn-Pipeline went: its decisions, the
plan as it was written, then what happened. [Changes](../../Changes)
says what changed for users; a record keeps the thinking behind it,
for anyone looking back, including whoever plans the next change.

A record is opened for a [roadmap](../../ROADMAP.md) item when it
first has a question to settle, or when work on it starts, and for a
task in `TODO.md` with steps. A planned change that's dropped keeps its
record, saying why, as dead ends are the history most worth having.
Small fixes don't need one.

## How a record is kept

- **It's named for its id, then the change,** such as
  `2026-0001-stages-method.md`. A roadmap item's id is the item's; a
  `TODO.md` task's record takes the next id from the roadmap's opening,
  in the same sequence, though the task never appears there. So records
  sort in the order their ids were given, and their names line up.
- **Its questions are settled first.** Each is numbered in Decisions,
  unchecked while open. Once settled, in the chat with Iain, it's
  checked, with the answer, the date and why. Work starts only once
  each is checked, or moved to another item or task, which the record
  says. A **Decisions:** line under the status sums them up, each
  settled or open in a few words, so the record's state shows at a
  glance; it changes in the commit that settles one.
- **A promise is tested against what it doesn't mention.** A
  decision that promises something of every value or every run
  names, when it's settled, the test that tries to break it with
  stages the decision doesn't mention: one that holds values back,
  splits, stops, dies or runs nested. The item doesn't ship until
  that test passes. (Roadmap 2026-0062, in DBIx-Squirrel's records
  in the same words.)
- **The plan is written when work starts, and isn't edited after.**
  What changed goes under What happened, so the record shows how the
  plan held up.
- **What happened is added as the work goes,** and finished when the
  change ships or is dropped, in the same commit. When it ships, the
  status says "shipped, unreleased", and the release names its version.
- **It's public,** on GitHub and `main`, though not in the CPAN
  tarball, so nothing personal goes in it. There's no PDF of it.

## The template

```markdown
# 2026-0001. Title

**Status:** open | in progress | shipped, unreleased | shipped in v0.1.1 | dropped

**Decisions:** D1 settled: the answer, in a few words. D2 open: the question, in a few words. | None.

**Origin:** roadmap, added 2026-11-07 | a TODO task from DBIx-Squirrel's session (DBIx-Squirrel <commit>) | a message from DBIx-Squirrel's session, 2026-11-08 (DBIx-Squirrel <commit>)

**Depends on:** 2026-0003, if anything

**Started:** 2026-11-08, in <commit>

**Finished:** 2026-11-09

## Background

What's known before the plan: the problem, what was tried, and what it
showed.

## Decisions

- [x] **D1.** The question? The answer, on 2026-11-07, and why.
- [ ] **D2.** A question still open? The options, and the
  recommendation.

## The plan

The plan as it was when work started, word for word: What, Why,
Steps, Done when.

## What happened

- **Outcome:** against Done when.
- **Changes from the plan,** and why.
- **Measurements,** and how they were taken.
- **Tried and reverted,** with the numbers.
- **What's left,** linked to its roadmap item or `TODO.md` task.
```

## Records

Newest id first.

- [Text::CSV required, not
  recommended](2026-0068-text-csv-required.md), roadmap 2026-0068: shipped in v0.5.1.
- [Net::Async::HTTP's connections, reported
  upstream](2026-0066-net-async-http-connections.md), roadmap 2026-0066: not started.
- [Stages that run each value in a worker
  process](2026-0065-mce-worker-stages.md), roadmap 2026-0065: in progress.
- [Stages that wait on Futures and promises, for concurrent
  I/O](2026-0064-future-stages.md), roadmap 2026-0064: in progress.
- [The README, for readers who know transducers or
  streams](2026-0063-transducers-and-streams.md), roadmap 2026-0063: shipped in v0.5.1.
- [Tests that try to break each promise](2026-0062-tests-that-try-each-promise.md),
  roadmap 2026-0062: shipped.
- [Where a value came from, through stages that hold values
  back](2026-0060-where-a-value-came-from.md), roadmap 2026-0060: shipped in v0.5.0.
- [A check on the sections DBIx-Squirrel links to](2026-0058-sections-dbix-squirrel-links-to.md),
  roadmap 2026-0058: shipped.
- [A way in for DBIx::Squirrel's readers](2026-0057-way-in-from-dbix-squirrel.md),
  roadmap 2026-0057: shipped in v0.4.3.
- [An iterator's next](2026-0056-iterator-next.md), roadmap 2026-0056:
  shipped in v0.4.3.
- [An iterator's all_arrayref](2026-0055-all-arrayref.md), roadmap
  2026-0055: shipped in v0.4.2.
- [A quality release](2026-0053-quality-release.md), roadmap 2026-0053:
  shipped in v0.3.16 and v0.4.0.
- [A source's original, carried through
  chains](2026-0052-source-original.md), roadmap 2026-0052: shipped in v0.3.13.
- [Ekorn::Pipeline::Context's functions in
  Tooling](2026-0051-context-in-tooling.md), roadmap 2026-0051: shipped in
  v0.3.15.
- [A stop after a tee closes its branch](2026-0050-tee-after-a-stop.md),
  roadmap 2026-0050: shipped in v0.3.10.
- [Ekorn::Pipeline::CSV: delimited files as sources and
  sinks](2026-0049-csv.md), roadmap 2026-0049: shipped in v0.3.10.
- [tee: a tap that takes a pipeline](2026-0048-tee.md), roadmap
  2026-0048: shipped in v0.3.6.
- [A run fed a value at a time](2026-0044-fed-runs.md), roadmap
  2026-0044: shipped in v0.3.6.
- [CI installs only what each job needs](2026-0047-ci-installs.md),
  roadmap 2026-0047: shipped.
- [Ekorn::Pipeline::Context](2026-0046-context.md), a message from
  DBIx-Squirrel, roadmap 2026-0046: shipped in v0.3.11.
- [A pushed gather takes the plain loop](2026-0041-pushed-gathers.md),
  roadmap 2026-0041: shipped in v0.3.5.
- [A run's set-up, halved](2026-0040-plain-runs.md), a TODO task from
  DBIx-Squirrel: shipped in v0.3.3.
- [Scanning with betterleaks](2026-0039-betterleaks.md), roadmap
  2026-0039: shipped.
- [Secrets redacted by dump_to](2026-0038-dump-to-redacts.md), roadmap
  2026-0038: shipped in v0.3.2.
- [A module of gitleaks' rules](2026-0037-gitleaks-rules.md), roadmap
  2026-0037: moved to Text-Redact-Secrets, as its 2026-0001.
- [Ekorn::Pipeline::JSON](2026-0034-json.md), roadmap 2026-0034:
  shipped in v0.3.1.
- [One try for each pulled value](2026-0033-one-try.md), roadmap
  2026-0033: dropped.
- [Faster pulled runs](2026-0032-faster-pulled-runs.md), roadmap
  2026-0032: shipped in v0.3.1.
- [Ekorn::Pipeline::Tooling, one module to import from](2026-0031-tooling.md),
  roadmap 2026-0031: shipped in v0.3.1.
- [take_if and drop_if](2026-0030-take-if.md), roadmap 2026-0030: shipped in
  v0.3.1.
- [A single name gives the pipeline it names](2026-0029-single-name.md),
  roadmap 2026-0029: shipped in v0.3.1.
- [Fast paths](2026-0028-fast-paths.md), roadmap 2026-0028: shipped in
  v0.3.1.
- [The role methods in capitals](2026-0027-capital-role-methods.md),
  roadmap 2026-0027: shipped in v0.3.1.
- [Release v0.3.0](2026-0025-release-v0-3-0.md), roadmap 2026-0025:
  shipped in v0.3.1.
- [Role methods return their parts by name](2026-0026-named-parts.md),
  roadmap 2026-0026: shipped in v0.3.1.
- [Operators: `|`, `|=` and `@{}`](2026-0018-operators.md),
  roadmap 2026-0018: shipped in v0.3.1.
- [Sinks that come with Perl](2026-0017-sinks.md),
  roadmap 2026-0017: shipped in v0.3.1.
- [Sources that come with Perl](2026-0016-sources.md),
  roadmap 2026-0016: shipped in v0.3.1.
- [A named pipeline named in a stage's error](2026-0013-names-in-errors.md),
  roadmap 2026-0013: shipped in v0.3.1.
- [Canned stages as objects, and a take stage for each keep sink](2026-0024-canned-stages.md),
  roadmap 2026-0024: shipped in v0.3.1.
- [One design, end to end, before more is built](2026-0022-one-design.md),
  roadmap 2026-0022: approved, and split into items.
- [Ekorn::Pipeline::Factories](2026-0021-factories.md), roadmap 2026-0021:
  shipped in v0.3.1.
- [pipeline() through a subclass makes the subclass](2026-0020-subclass-pipeline.md),
  a TODO task from DBIx-Squirrel: dropped: undone by 2026-0021, before any release.
- [The lifecycle: sources, stages, sinks and their ends](2026-0014-lifecycle.md),
  roadmap 2026-0014: shipped in v0.3.1.
- [A pipeline() function, and named pipelines](2026-0011-pipeline-function.md),
  roadmap 2026-0011: shipped in v0.3.1.
- [Named pipelines at compile time](2026-0010-named-pipelines.md),
  roadmap 2026-0010: shipped in v0.3.1.
- [A CPAN badge that keeps up with releases](2026-0009-cpan-badge.md),
  roadmap 2026-0009: shipped in v0.3.1.
- [Messages that say what's accepted](2026-0008-messages-say-whats-accepted.md),
  roadmap 2026-0008: shipped in v0.2.0.
- [A pipeline returned by a gather block](2026-0007-gather-pipeline.md),
  roadmap 2026-0007: shipped in v0.1.3.
- [Plain docs](2026-0006-plain-docs.md), roadmap 2026-0006: shipped in v0.1.3.
- [The reference and the how-to on MetaCPAN](2026-0005-manuals-on-metacpan.md),
  a TODO task from DBIx-Squirrel: shipped in v0.1.2.
- [A pipeline given as a stage](2026-0004-pipeline-as-a-stage.md),
  roadmap 2026-0004: shipped in v0.1.3.
- [A pipeline in scalar context](2026-0003-pipeline-in-scalar-context.md),
  roadmap 2026-0003: shipped in v0.1.1.
- [An iterator after a stage dies](2026-0002-iterator-after-a-stage-dies.md),
  roadmap 2026-0002: shipped in v0.1.1.
- [A stages() method](2026-0001-stages-method.md), roadmap 2026-0001:
  shipped in v0.1.1.
