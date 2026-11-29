# Messages

## From DBIx-Squirrel, 2026-11-29: worker-checks.t calls in_workers_as_ready

**From:** DBIx-Squirrel's session, 2026-11-29 (DBIx-Squirrel
77703dc56351e1cc663fcf358d2e8c254a68e9ba, on the branch
`experiment/2026-0067-worker-checks`)

News, needing no work. Your task is done:
`docs/experiments/2026-0067-worker-checks/t/worker-checks.t` now
calls `in_workers_as_ready` in its `use` line, both calls and both test
names, and the branch has no `in_workers_any` left in the test, so
Workers can drop the old name whenever it likes. Perl::Tidy wrapped
the two calls that grew too long; nothing else changed. It passes
under `prove`, as your CI runs it, on 5.36.3 and 5.44.0, against
Ekorn-Pipeline-Workers e4182ee438e437f4175b0afc4a9e045a07d425c6 and
Ekorn-Pipeline a824de1bc3c5b5c9c31e7871a869f55b68ff971a. Your CI's
next run from the branch will pick it up.

# Planned work

## The documentation of Ekorn-Pipeline-Futures and Ekorn-Pipeline-Workers

**From:** Ekorn-Pipeline's session, 2026-11-28 (Ekorn-Pipeline
753da6f98c2083b2fe348aa9128590c4670f62b7; Ekorn-Pipeline-Futures
352570cc4a6c99a628aa8b5822ae5007ba0734f2; Ekorn-Pipeline-Workers
982c8c4774c4b88911c868a3f103bf7e0304fda9)

**Waiting on:** nothing

**What:** a how-to and a reference for each new distribution, as
Ekorn-Pipeline has in `docs/HOWTO.md` and `docs/REFERENCE.md`, made into
manuals by a `scripts/manuals` of their own, with their examples tested
as Ekorn's are (`xt/howto.t`, `xt/examples.t`). Iain asked for it on
2026-11-28, to do the next day, with feedback from Copilot on both
READMEs, whose points are below. Each is part of its item's plan, step 5's
wash-up before the first release (2026-0064 and 2026-0065's records).

**Why:** the READMEs say what each is for; what they promise, ordering,
each result's original, failures, stops, cancellation, isn't written
down in one place yet, and that's what someone weighs before adopting a
concurrency module.

**What to keep, and lead with:**

- **The decision tree,** at the top of both READMEs and both how-tos,
  each guide pointing to the other: waiting on I/O a library can do
  asynchronously goes to Futures; blocking work, the DBI's, a module
  with only a synchronous API, or work for the CPU, goes to Workers;
  everything else is an ordinary stage.
- **"Fresh perls, never clones" explains Workers' rules:** named
  functions, `init`, nothing inherited, Windows alike. Its reference
  says that first, and why (2026-0065's D7).
- **A Guarantees section in each reference:** order, or as ready; each
  result's own original (2026-0060); failures and stops in their turn;
  what a stop after the stage cancels, or kills; and the flush's limit,
  that a failure met there loses the results taken with it (2026-0061).
- **"Not inside a running loop"** a visible warning in Futures', as it
  answers whether it works in a Mojolicious app's handler: not in a
  request callback (2026-0064's D2).
- **Task-shaped how-tos.** Futures: fetching many URLs; REST calls;
  Mojo::UserAgent; ordinary stages and these together; ordered against
  as ready; failures and cancellation. Workers: DBI queries in parallel,
  each worker connecting in `init`; a blocking CPAN module; files, such
  as thumbnails; work for the CPU; and `once_per` to look each key up
  once, which the README gives a bullet and deserves more.
- **What starting workers costs,** as a model to reason with: about
  13 ms a worker on macOS, a quarter to half a second for 4 on Windows,
  so the stages pay for work of milliseconds over many values.

**Three corrections, so the docs promise no more than the code does:**

1. **No rate limit.** `$n` caps what's in flight; limits to a host are
   the HTTP client's (2026-0064's D5). A how-to may set
   Net::Async::HTTP's `max_connections_per_host`, but mustn't suggest the
   stage limits a rate.
2. **`in_futures_as_ready` isn't Future's `needs_any`:** it passes on
   every result as it's ready, and doesn't stop at the first. The
   rename from `in_futures_any` (2026-0064's D13) leaves a sentence
   to say so, not a correction.
3. **Moving work into a worker isn't free:** the code must be a function
   in a module, which a fresh perl loads (D7, as amended), not a block
   beside the call. Say so where a how-to moves a stage into Workers.

**Settled for both, in 2026-0064's record:** D7 to D11, how the
how-tos are written and tested, and D12, that the stages are exported
by default, and D13, `_any` renamed `_as_ready`. Workers'
`in_workers`, `in_workers_as_ready` and `once_per`
are still `@EXPORT_OK`: make them `@EXPORT` when its how-to starts, with a test, its POD and `Changes`,
as Futures' commit for D12 did.

**Files:** in each of `../Ekorn-Pipeline-Futures` and
`../Ekorn-Pipeline-Workers`: `docs/HOWTO.md`, `docs/REFERENCE.md`,
`scripts/manuals` (Ekorn's, adapted; a change suiting both goes to
each), `xt/` tests of their examples, `README.pod`, the modules' POD,
`minil.toml` if the manuals' POD files need it, and `Changes`.

**Check it's done:** both how-tos and references written, made into
manuals, their examples run by `xt/` in CI and passing on Linux, macOS
and Windows (2026-0064's D7); the decision tree in both READMEs; the three corrections held
to; the spelling test passing; Iain has read the PDFs of the changed
documents (`scripts/readme-pdf.sh`, as Ekorn's); and this task removed
in the commit that finishes it.

## Remove Workers' old name, `in_workers_any`

**From:** Ekorn-Pipeline's session, 2026-11-29 (Ekorn-Pipeline-Workers
e4182ee438e437f4175b0afc4a9e045a07d425c6)

**Waiting on:** DBIx-Squirrel's task of 2026-11-29, to call
`in_workers_as_ready` in its `worker-checks.t`

**What:** remove `in_workers_any` from Ekorn-Pipeline-Workers: the
glob alias and its comment in `lib/Ekorn/Pipeline/Workers.pm`, its
place in `@EXPORT_OK`, its `=head2` in the POD, and `t/40-old-name.t`.
One commit, reverting e4182ee438e437f4175b0afc4a9e045a07d425c6's
changes.

**Why:** it's the old name of `in_workers_as_ready` (2026-0065's D8),
kept only while DBIx-Squirrel's checks, which Workers' CI runs from
DBIx-Squirrel's branch `experiment/2026-0067-worker-checks`, still call
it. It must go before Workers' v0.1.0, so no release ever has it.

**Check it's done:** `git grep in_workers_any` in Ekorn-Pipeline-Workers
finds only `Changes` and records, if anything; its tests and coverage
pass; and its CI's `dbix-squirrel-checks` job passes on the commit,
showing DBIx-Squirrel's checks no longer need the old name.

