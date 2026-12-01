# 2026-0070. A Workers recipe that fails on a busy computer

**Status:** shipped, unreleased

**Decisions:** None.

**Origin:** roadmap, added 2026-12-01, from Ekorn-Pipeline-Workers' CI
(run 46607485779, attempt 2)

**Started:** 2026-12-01

**Finished:** 2026-12-01

## Background

`xt/howto.t` runs each recipe and compares what it prints with its
comments. "Crunch numbers on several cores" printed "2 workers were
faster: yes", and on a macOS runner printed "no", so the job failed.
The recipe's own text says that on a busy computer two workers may be
little faster than one.

## The plan

**What:** the recipe prints the time one worker took and two took, with
`...` for each time in its comments.

**Why:** a recipe shouldn't promise what a reader's computer may not
do, nor fail CI for it. Timing the fastest of three runs, as "one
problem, three ways" does, was considered: it would triple the recipe's
run, and still fail with no second core free. That recipe still shows
that workers compute faster.

**Steps:** the how-to, its manual and `Changes`, in
Ekorn-Pipeline-Workers.

**Done when:** the recipe passes with every core busy, and Workers' CI
is green.

## What happened

- **Two recipes, not one:** run with twice as many busy processes as
  the Mac has cores, "Crunch numbers on several cores" passed once
  changed, and "Fetch, then compute" failed, saying it wasn't faster
  than one at a time. It prints its time too, now.
- **Outcome:** Done when is met. All the how-to's recipes passed three
  times so, and Workers' CI passed every job (Ekorn-Pipeline-Workers
  6b7c1980c12833ff3360a1dd5ef79e797f51d845). It ships in Workers' next
  release.
- **Left as they are:** the how-to's other recipes that say which way is
  faster passed all four busy runs.
