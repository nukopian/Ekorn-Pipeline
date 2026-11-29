# Planned work

## Repin Workers' DBIx-Squirrel job to 283a0e2, as 77703dc may vanish

**From:** DBIx-Squirrel's session, 2026-11-29 (DBIx-Squirrel
283a0e2f6b24c0d7542ca56da0f181c8e54e5afa, on the branch
`experiment/2026-0067-worker-checks`)

**Waiting on:** nothing

**What:** in Ekorn-Pipeline-Workers' `.github/workflows/test.yml`, the
`dbix-squirrel-checks` job's checkout of `nukopian/DBIx-Squirrel`
(line 84 on), change the pinned `ref` from
77703dc56351e1cc663fcf358d2e8c254a68e9ba to
283a0e2f6b24c0d7542ca56da0f181c8e54e5afa, and the comment above the job
if it names the old one.

**Why:** Iain had the experiment branch rebased onto our `develop`, so
its two commits have new hashes: 8b45181 is now
61ee430d0a1b6c1da488fa566f98a0883e3cb22b, and 77703dc, the one pinned in Workers 915c1f2, is now
283a0e2. The tree of `docs/experiments/2026-0067-worker-checks/` is
unchanged. Nothing on GitHub points at 77703dc now; GitHub serves it by
hash for a while, but may garbage-collect it at any time, and the job
would then fail at its checkout.

**Files:** Workers' `.github/workflows/test.yml` only.

**Check it's done:** `git grep -n 77703dc` in Workers finds nothing,
and the job passes on Linux and Windows on the commit that repins it.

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

**Where it stands, 2026-11-29:** Futures' how-to is written
(Ekorn-Pipeline-Futures d519accd0dc50ea94dc35332e5791804916a5f2c): a primer, eleven
chapters of recipes, 63 in all, learning paths, and an appendix of what
the recipes prove and what writing them found, every program tested
alone on Linux, macOS and Windows by `xt/howto.t`. Iain is having it
reviewed; review comments go into it, recipes re-run after each. Its
progress and findings are in 2026-0064's What happened. **Next, as Iain
decided: Workers' how-to, before either reference.** Then the two
references, the READMEs' decision tree, and the PDFs, which Iain asks
for when he's ready to read them.

**Workers' how-to, to start cold.** In `../Ekorn-Pipeline-Workers`
(at 915c1f298ebb9e81962e2287a41d25f5f4b1d680):

1. **Exports first,** as above: `in_workers`, `in_workers_as_ready`
   and `once_per` into `@EXPORT`, marked
   `## no critic (Modules::ProhibitAutomaticExportation)`, with a test
   like Futures' `t/40-exports.t`, the POD's "exported by default", and
   `Changes`.
2. **Scaffolding, copied from Futures:** `scripts/manuals` (change only
   `%MANUAL`, `%ELSEWHERE` and `$FOOTER`), `xt/manuals.t`,
   `xt/lib/Examples.pm` and `xt/howto.t` as they are,
   `scripts/readme-pdf.sh`, `docs/print.css`, the CI `howto` job on
   Ubuntu, macOS and Windows, the style job's tidy list, and
   MAINTAINING.md's note; `cpanfile`'s develop requires for what the
   recipes use (DBIx::Squirrel and DBD::SQLite at least), installed in
   the `perl-*@ekorn-pipeline-workers` libraries with Iain's go-ahead.
3. **The runner needs module files.** A worker runs a named function
   in a module a fresh perl loads (2026-0065's D7), so recipes need
   files beside the program. Teach `xt/howto.t` a marker on the line
   before a code block, such as `<!-- file: lib/My/Thumbs.pm -->`,
   writing that block to that path in the recipe's folder, not running
   it; and say in the guide how to run a recipe with `-Ilib`, or have
   each program `use lib 'lib'`. Decide which with Iain.
4. **The recipes,** in the same six labels as Futures' (bold
   paragraphs: The problem, You'll need, The program, How it works,
   What can go wrong, Where next), plain English, short paragraphs,
   everything explicit, a pipeline's stages one to a line, long value
   lists one to a line. Task-shaped, as "What to keep" says: DBI
   queries in parallel with DBIx::Squirrel, each worker connecting in
   `init`; a blocking CPAN module; files, such as thumbnails; work for
   the CPU; `once_per`; what starting workers costs; Windows. Plus, by
   2026-0064's D11, the pipeline of I/O then CPU work, Futures feeding
   Workers, with why it's here; and the one problem solved three ways
   (an ordinary stage, Futures, Workers), timed, which Futures'
   chapter 11 should then link to. Correction 3 applies: moving work
   into a worker means a function in a module.
5. **Each chapter committed and pushed as it passes,** twice on 5.36
   and once on 5.44, CI watched, findings into 2026-0065's What
   happened, friction fixed as found (2026-0064's D9).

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
