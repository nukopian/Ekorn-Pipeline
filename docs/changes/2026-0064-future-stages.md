# 2026-0064. Stages that wait on Futures and promises, for concurrent I/O

**Status:** shipped in Ekorn-Pipeline-Futures v0.1.0

**Decisions:** D1 settled: whatever `await` takes, through its
`AWAIT_` methods. D2 settled: not inside a running loop, croaking, for
programs that run none; amended with a second message for what's
still waiting after its wait. D3 settled: the block reads its context before
its first `await`, as a rule in the docs. D4 settled: `$n` counts what's
pending, results held for their turn included. D5 settled: limits to a
host are the HTTP client's; amended: the docs use Mojo::UserAgent, as
Net::Async::HTTP 0.50 leaves a request a round late. D6 settled: its own repository,
Ekorn-Pipeline-Futures. D7 settled: each how-to recipe runs alone, as
it stands, on Linux, macOS and Windows. D8 settled: the how-to holds
the reader's hand, each recipe in the same steps. D9 settled: friction
the recipes find is fixed as it's found. D10 settled: DBIx::Squirrel
only outside the loop, as a source or a sink. D11 settled: a pipeline
of I/O and CPU work goes in the guide its workload fits, with why.
D12 settled: both stages exported by default. D13 settled:
`in_futures_any` renamed `in_futures_as_ready`. D14 settled: `main`
protected by a ruleset, before it exists.

**Started:** 2026-11-28, in Ekorn-Pipeline-Futures
877b94be6b9b1ebb87799efd7f138cce5fdd90c8

**Origin:** roadmap, added 2026-11-28, split from 2026-0059, whose
forked workers Windows can't run (Ekorn-Pipeline
695d3640900ed050d4011cdeb4d16735d994b309)

## Background

2026-0059 prototyped stages running each value in forked workers. On
Windows, Perl's `fork` makes a thread in the same process: `select`
works only on sockets, `kill` can leave locks held, and `POSIX::_exit`
would end the parent too. So Iain dropped the forks, on 2026-11-28,
and split what they were for: concurrent I/O here, and blocking
libraries and CPU work on MCE's workers, as 2026-0065.

The prototype is on the branch `experiment/2026-0064-future-stages`, at
25ef61e44a0a5d252057188887818ed84487d0fb, archived as the tag
`archive/2026-0064-future-stages` on 2026-11-29, after the release, under
`docs/experiments/2026-0064-future-stages/`, whose README has the
design, the tests, the measurements and what was found.
`in_futures($n, $block)` calls a block for each value, in the stage;
the block returns something to await, usually from an `async sub`, and
up to `$n` are pending at once, their results passed on in order.
`in_futures_any` passes them on as they're ready. It holds values back,
so says where each result came from, with 2026-0060's `kept_origin`
and `gives`, and runs on Ekorn v0.5.0 as it is.

Its 24 tests pass on Perl 5.36 and 5.44 on macOS, and on 5.36 and 5.42
on Linux and Windows, with Strawberry Perl (run 46170323322): timers on
IO::Async's loop; real HTTP through Net::Async::HTTP, to a server on
the same loop; and real HTTP through Mojo::UserAgent, to a Mojolicious
app on Mojo's. Forty requests of 100 ms took 4.22 s one at a time,
0.66 s twenty at a time through Net::Async::HTTP, given
`max_connections_per_host => 0`, and 0.23 s through Mojo::UserAgent.
The stage costs about 6 µs a value with what it awaits already done,
and 20 µs with a round of the loop.

## Decisions

Iain took the recommendations for D1 to D5 on 2026-11-28, as they
were put to him in the chat, and settled D6 as recommended the same
day.

- [x] **D1.** What may the block give the stage to wait on: Futures,
  named classes, or anything? Whatever Future::AsyncAwait's `await`
  takes, by the methods `await` itself uses (`AWAIT_IS_READY`,
  `AWAIT_ON_READY`, `AWAIT_GET`, `AWAIT_WAIT`, `AWAIT_CLONE`,
  `AWAIT_DONE`), documented in Future::AsyncAwait::Awaitable; anything
  else the block gives is its results. Settled on 2026-11-28. It's
  exactly what a caller's `async sub` can give, so a Future, such as
  IO::Async::Future or Future::Mojo, and a Mojo::Promise, from
  Mojo::UserAgent's `get_p` or Mojo's own `async`, work with nothing
  between; naming classes would add dependencies and leave out loops
  nobody has tried. The one thing it knows of a class is D2's check of
  a Mojo::Promise's loop, by duck typing. It promises every value its
  results, in its turn: tried by the prototype's tests with drops,
  several results, failures, stops before and after an `await`, a stop
  after the stage, and the stage nested in itself; still to try, as
  2026-0062 asks, beside stages that hold values back, such as `batch`
  and `take_last`, and in `xt/agreement.t`'s ways of running.
- [x] **D2.** What happens in a program whose loop is already running,
  such as a Mojolicious app's request handler? The stages are for
  programs that run no loop of their own: scripts, batch jobs,
  scrapers, command-line tools. The docs say not to run them inside a
  running loop, for every loop alike, and the stage croaks "Can't wait
  for a result: its event loop is already running, and a pipeline runs
  synchronously inside it" where it can tell: a Mojo::Promise's loop is
  asked first, and anything still waiting after its wait croaks the
  same. Settled on 2026-11-28. Mojo's loop can't run inside itself, and
  a Mojo::Promise returned at once, still waiting, so the run would
  have spun; IO::Async's runs again inside itself, and the run gets its
  results, but other callbacks of the program run in the middle of the
  pipeline, which isn't something to promise. A run that gives a
  promise for its results, so a handler could `await` a pipeline, would
  change Ekorn's core, whose stops, `ending` and context are all
  synchronous; it's not opened unless a user asks.

  Amended on 2026-11-28, by Iain, as recommended: one message for one
  case. A loop known to be running, as a Mojo::Promise's can say, keeps
  the message above. What's still waiting after the stage waited on it,
  for which the stage can't tell why, croaks "Can't wait for a result:
  it was still waiting after its wait, as no event loop ran for it, or
  its loop was already running": a plain Future no one will make ready,
  for one, which the first message misdescribed. A Future::Mojo inside
  Mojo's running loop gets the second, as only a Mojo::Promise's loop
  is asked (D1); asking every Future's loop would make IO::Async's,
  which can say too, croak where it runs again.
- [x] **D3.** The block sees its value's context only until its first
  `await`, and after it wherever the run has got to: give it the
  context, or say so? A rule in the docs: read `result_original`,
  `result_number` and the run's context before the first `await`.
  Settled on 2026-11-28. Passing the context in adds to the block's
  arguments for what the rule covers; the prototype's test shows both.
- [x] **D4.** Should `$n` count only what's in flight, holding finished
  results apart, with a window, as 2026-0059's workers had? No: `$n`
  counts what's pending, not yet passed on, results held for their turn
  included. Settled on 2026-11-28. It's simple, and bounds what's kept;
  one slow value leaves the rest of `$n` idle, ordered, and
  `in_futures_any` goes round it. A window comes only if a measurement
  shows the need.
- [x] **D5.** Should the stage limit requests to each host? No, that's
  the HTTP client's. Settled on 2026-11-28. Net::Async::HTTP opens one
  connection to a host by default, pipelining every request on it, so
  twenty in flight were no faster than one; the docs warn of it, with
  `max_connections_per_host => 0` in the first example. Mojo::UserAgent
  needs nothing.

  Amended on 2026-11-29, by Iain, as recommended: the docs' examples,
  the synopses and the how-to's web requests use Mojo::UserAgent, not
  Net::Async::HTTP. Its version 0.50, the newest, leaves a request
  waiting a round for a busy connection even with
  `max_connections_per_host => 0`: four requests of a second each took
  two seconds, against one with Mojo::UserAgent, and four by its
  default. The prototype's test sent forty requests of 100 ms, which
  one extra round barely changes, so it passed. A patched copy in CI,
  or a patch in the docs, was weighed and not taken: it would prove our
  copy, not what readers install, and leave them a patch to remove.
  Limits to a host stay the client's. The how-to has a note saying
  why, with the times and versions; 2026-0066 reports it upstream, and
  brings Net::Async::HTTP's recipes back once a release fixes it.
- [x] **D6.** Where does it live, and what's it called? Its own
  repository and distribution, Ekorn-Pipeline-Futures, with
  the module Ekorn::Pipeline::Futures and the stages `in_futures` and
  `in_futures_any`, to match 2026-0065's `in_workers`. It requires
  Ekorn::Pipeline `>= v0.5.0, < v0.6.0`, for `kept_origin`, and Future,
  for the results it wraps, and nothing else to run: Future::AsyncAwait,
  IO::Async, Net::Async::HTTP and Mojolicious are what callers bring,
  so only its tests recommend them. It would keep Ekorn's practice,
  with a `ROADMAP.md`, records and a `TODO.md`, and Ekorn's protocols
  and v0.5.0 rule would apply to it as they do to DBIx-Squirrel.
  Settled on 2026-11-28, as 2026-0065's D6 was. Iain made the
  repository, https://github.com/nukopian/Ekorn-Pipeline-Futures,
  public and empty, the same day, and has this session keep control of
  it, and of the distribution, until it can stand alone with its own
  roadmap; until then its decisions stay here.

D7 to D11 are about the how-to, `docs/HOWTO.md`, which `TODO.md`'s
task for the documentation asks for. Iain settled them on 2026-11-29,
in the chat, before any of it was written. Ekorn-Pipeline-Workers'
how-to follows the same, as 2026-0065's record will say when its
how-to starts.

- [x] **D7.** How are the how-to's recipes tested? Each runs alone, as
  it stands, in a fresh perl, with every `use` it needs and nothing
  added by the test, and prints what its comments say; an error a
  recipe shows is caught and printed, so its message is checked too.
  Waiting is shown with timers, such as IO::Async's `delay_future`
  and `Mojo::Promise->timer`, standing in for requests; a recipe about
  an HTTP client starts a server of its own, in the recipe, marked as
  the part to leave out for real URLs. What the recipes use, the
  loops, clients and async subs, is required `on develop` in
  `cpanfile`, so `xt/` fails without it rather than skipping. `xt/`
  runs in CI on Linux, macOS and Windows. Settled on 2026-11-29. Ekorn's
  `xt/howto.t` runs its how-to as one program, each example after the
  first, which would let a recipe missing a `use` pass on an earlier
  one's; timers need nothing and give the same output every run; and a
  guide promising every recipe runs everywhere needs CI to show it.
- [x] **D8.** What shape is the how-to? It holds the reader's hand,
  leaving nothing to guess, as packages telling half the story don't.
  Every recipe takes the same steps: the problem; what to install, as a
  command; the whole program; exactly what it prints; how it works,
  line by line where it matters; what can go wrong, with the message
  and the fix; and where next. Beside the recipes: a primer on
  Futures, promises and loops, for readers who've used none; one
  problem solved three ways, an ordinary stage, Futures and Workers,
  timed, so the reader sees why the work is split between two
  distributions; troubleshooting by message, a recipe making each
  DIAGNOSTICS entry; and what differs on Windows, where it does. Its
  recipes build on Ekorn-Pipeline's sources, stages, sinks,
  composition and functions taking stages, to show the parts solving
  problems together. Settled on 2026-11-29. Portability and the split
  of workloads were built for good reasons; the docs are where users
  see them, and accessible docs raise what the code is worth.
- [x] **D9.** What happens to friction a recipe finds? It's fixed as
  it's found, before the next recipe, in its own commit, with a
  decision here where it needs one. Whether to export the stages by
  default is one, decided by how often the recipes need the import,
  not beforehand. Settled on 2026-11-29. The recipes are the first
  real use of the stages, so they're where awkwardness shows.
- [x] **D10.** Does DBIx::Squirrel belong in Futures' how-to? Only
  outside the loop: as the source of the values, or the sink of the
  results, never inside a block, with the caveats said in the recipe.
  A DBI call in a block runs with the loop stopped, holding up every
  request in flight, and that's Workers' work. DBIx::Squirrel and
  DBD::SQLite are then required `on develop`. Settled on 2026-11-29, by
  Iain: database work isn't Futures' kind of workload.
- [x] **D11.** Where does a pipeline doing I/O and then work for the
  CPU go: Futures' how-to or Workers'? The guide whose workload it
  most fits, saying why, and the other links to it. Settled on
  2026-11-29. Which that is gets decided, with the reasons, when its
  recipe is written.
- [x] **D12.** Should the stages be exported by default, as D9 left to
  the recipes? Yes, both `in_futures` and `in_futures_any`, as
  Ekorn's Stop and `gather` are; `use Ekorn::Pipeline::Futures ()`
  keeps them out, and the how-to's recipes still name what each uses,
  so the reader sees where every name comes from.
  Ekorn-Pipeline-Workers' `in_workers`, `in_workers_any` and
  `once_per` follow, when its how-to starts (2026-0065). Settled on 2026-11-29, by Iain, as recommended, after
  chapter 1: every recipe needed the import, the module's whole
  purpose is its two stages, which Ekorn's rule for a default export
  names, and nothing released depends on it.
- [x] **D13.** Is `in_futures_any` the right name? No: it's
  `in_futures_as_ready`, and Workers' `in_workers_any` is
  `in_workers_as_ready` with it (2026-0065's D8), so the two pairs
  still match, as D6 had them. Settled on 2026-11-29, by Iain, as
  recommended, after he asked how married the names were and offered
  `ordered_futures` and `unordered_futures`, or `futures_in_order` and
  `futures_any_order`. `_any` read like Future's `needs_any` and
  `wait_any`, which finish at the first, and the how-to had to say
  twice that it doesn't, as `TODO.md`'s correction 2 asked; in Future's
  own terms, a future is ready when it's done, failed or cancelled,
  which is when this stage passes its result on, failures included,
  where `as_done` would mislead. `in_futures` keeps its short name, as
  the ordered stage is the default, and reads as where the work runs,
  as `in_workers` does; names that are nouns, such as
  `ordered_futures`, read as a collection rather than as what's done
  with each value, and put the order on the futures, not the results.
  Nothing is released, so nothing outside these repositories called
  the old name (Ekorn-Pipeline-Futures
  32b3ccb516bf9fdebfd507697d45f65a830cb236).
- [x] **D14.** How is `main` protected, when it doesn't exist until the
  first release? By a ruleset on `refs/heads/main`, with the rules
  Ekorn-Pipeline's classic branch protection has: signed commits, a
  linear history, every CI job passing, by name, from GitHub Actions,
  and no force-push or deletion, with no one able to bypass it.
  Settled on 2026-11-29, by Iain, as recommended. Classic protection
  needs the branch, so it would match Ekorn-Pipeline's only from just
  after the first release, leaving that push unchecked; making `main`
  now would move it before a release. A ruleset holds before the
  branch exists, so the first release's push is checked too. It's a
  different mechanism from Ekorn-Pipeline's, so the distribution's
  `docs/MAINTAINING.md` says how to read it and change its checks
  (Ekorn-Pipeline-Futures 5038ecc15ea63680feae05481d500c6483725476). Workers' is the same (2026-0065's D9).

D15 to D17 come from probes of the code against its POD, made as the
reference started, at Ekorn-Pipeline-Futures
329eb30385c0d37c603dede4f22b75451a3ab2ab, as Workers' found 2026-0065's
D17 to D20. Iain settled all three on 2026-11-29, in the chat, as
Workers' were, and they were done the same day, with tests and the POD
(Ekorn-Pipeline-Futures 8e581526ec1b1787754387cf582bc194a45eb28d).

- [x] **D15.** A stop from the block, met while the stage flushes, lost
  the results the flush had already taken: four values, the fourth
  stopping while the rest still waited, gave `1, 'stop'`, not
  `1, 2, 3, 'stop'`. Fix it, as 2026-0065's D17 did: the flush's takes
  share what's taken, and a stop carries all of it; an error still
  loses it, as a flush can't pass values on and then die.
- [x] **D16.** A stop that isn't an array, such as a hash blessed into
  Ekorn::Pipeline::Stop, which Ekorn takes as a stop carrying nothing,
  died "Not an ARRAY reference". It carries nothing, as 2026-0065's
  D18 has it; and a subclass of Stop, thrown again as an
  Ekorn::Pipeline::Stop, is documented, not changed.
- [x] **D17.** The stages took options they didn't know without a word,
  and `ordered => 0`, which `in_futures_as_ready` is made on, worked
  but wasn't documented. They take no options at all: any croaks,
  "Expected no option %s", as the stage is made, and
  `in_futures_as_ready` is the one way to have results as they're
  ready, as 2026-0065's D19 and D20 have it for Workers.
- [x] **D18.** Where should Ekorn-Pipeline's own docs mention the two
  distributions, before either is released? Wherever they say Ekorn
  does no concurrency itself: the README's "When to use something
  else" and its section for readers who know transducers, the how-to's
  question "Does it run stages in parallel, or asynchronously?" and its
  "falls short on concurrency", the reference's "Stages that hold
  values back" and "Delivering parts for Ekorn", and Ekorn::Pipeline's
  SEE ALSO. Written now, on `develop`, and Ekorn's next release waits
  for Futures' and Workers' first releases, so its links aren't dead
  on CPAN; they need only Ekorn v0.5.1, already released, so they can
  go first. Settled on 2026-11-29, by Iain, as recommended, over
  writing them after the releases, or in fewer places.

## The plan

**What:** Ekorn-Pipeline-Futures, a distribution of its own, in
https://github.com/nukopian/Ekorn-Pipeline-Futures, with the module
Ekorn::Pipeline::Futures and its stages `in_futures` and
`in_futures_any`, as D1 to D6 settled, run from this session until Iain
says it stands alone.

**Why:** concurrent I/O beside a call, pages, REST calls and
asynchronous drivers, in one process, on any loop `await` knows,
Windows included, with nothing of the function changed.

**Steps:**

1. Set the repository up from the prototype: its `CLAUDE.md` importing
   the shared practice, Minilla's files, `cpanfile`, `Changes`,
   `README.pod`, the module with its POD, the tests, and CI on Linux,
   Windows, without the recommended modules, style and secrets.
2. Add the tests D1 names: the stages beside ones that hold values
   back, split, stop, die and nest, read every way.
3. Get every CI job green, Windows included.
4. Coverage, with floors, as Ekorn's.
5. A wash-up, then a first release, which Iain agrees, after
   `minil dist` and the tarball read.

**Done when:** Ekorn-Pipeline-Futures v0.1.0 is on CPAN, with every CI
job green, and this item leaves the roadmap.

## What happened

- **Set up, 2026-11-28** (Ekorn-Pipeline-Futures
  877b94be6b9b1ebb87799efd7f138cce5fdd90c8): steps 1 and 2 in its first
  commit. Its `CLAUDE.md` imports the practice, as Iain asked, and says
  how it's run from here; its `TODO.md` holds the steps before a first
  release. The working copy signs with SSH, as Ekorn's does, set in its
  local git config.
- **A bug the prototype had,** found by step 2's new `t/00-plain.t`,
  which needs nothing but Future: Future's `AWAIT_ON_READY` doesn't call
  back for a Future already ready, as `await` asks it only of what's
  pending, so `in_futures_any` given one waited forever, then croaked.
  A ready one now goes straight on. The prototype's tests missed it, as
  every Future they gave became ready later.
- **D2's message:** a plain Future tied to no loop, still waiting after
  its wait, croaked "its event loop is already running", which wasn't
  why. Iain amended D2 with a second message for it, in
  Ekorn-Pipeline-Futures a18d7f3c7549b9c98bcaa263ed9556d492e972d3,
  with a test of a Future no one makes ready. Its first CI run, on
  877b94b, passed every job, Windows included (run 46184128401).
- **Steps 2 to 4, 2026-11-28** (Ekorn-Pipeline-Futures
  352570cc4a6c99a628aa8b5822ae5007ba0734f2). Coverage with floors at
  100% on every criterion, in CI, which took four more tests, among
  them a failure met in the flush, whose results are lost with the run,
  as any flush's are (2026-0061), which the POD now says. The tarball
  built and read: `scripts/` left out; Minilla's spelling test failed on
  "roadmap" while `minil dist` still exited 0, so the same check now
  runs in CI; and, built from Iain's new
  `perl-*@ekorn-pipeline-futures` libraries, all five release tests run
  and pass. The tests pass on all five Perls with none skipped. Iain had
  `TODO.md` removed, the next steps being this plan.
- **The how-to's scaffolding, 2026-11-29** (Ekorn-Pipeline-Futures
  ce8e6345d977074bfccf1e68a3153a741003b2ba), as D7 and D8 settled:
  `scripts/manuals` and `xt/manuals.t`, from Ekorn's, `xt/howto.t`
  running each recipe alone, and a CI job running it on Linux, macOS
  and Windows, which passed on all three first time (run 46254990448).
- **What chapter 1's recipes found,** 2026-11-29, by D9:
  - A missing import, `qw(in_futures)` left off, fails only when the
    stage is made, with "Undefined subroutine". The first data point on
    the default export, which D9 leaves to the recipes.
  - `$_` after a block's first `await` is another value's, with no
    warning: every result of a block reading it there named the last
    value. The stage can't put it right, as the block resumes inside
    the loop's callbacks, unknown to it, so it's a rule in the docs, as
    D3's is for the context, with a recipe showing the mistake.
  - The examples' helper, `xt/lib/Examples.pm`, didn't read `printf`
    as printing, so it expected nothing of a recipe timing its runs.
    It does now, here and in Ekorn's copy, whose examples' tests pass
    as before.
- **D12, 2026-11-29** (Ekorn-Pipeline-Futures
  9a2be0d3f6d83e554bc562574e3320e22a71226e): both stages exported by
  default, with `t/40-exports.t`; the how-to's first mistake is now
  `sleep` in place of `await`.
- **What chapter 2 found,** 2026-11-29, by D9:
  - Net::Async::HTTP 0.50 leaves a request a round late, which D5's
    amendment and 2026-0066 take up.
  - Probing Mojo for the later chapters before switching, as Iain
    asked whether it too might fail us: a stop with rejections after
    it, a real connection failure, the user agent's own timeout, a race
    against a timer, 200 requests 50 at a time, and exiting with
    requests in flight all ran without warnings. Mojo's one limit, a
    promise that can't be cancelled, is known, documented and tested.
  - A failure that's a string, as Mojo's "Connection refused" is, named
    the stage's own line, as Future and Mojo::Promise croak it from
    `AWAIT_GET`. The stage now takes that off, matching the file by its
    name's end (Ekorn-Pipeline-Futures
    2eb8de605e2f672da9931e71faeeb735a1407c7d).
  - `scripts/coverage` covered a stale `blib/`, left by the install
    from the working copy, as Devel::Cover puts `blib/lib` first; it
    now refuses to run with one there, and the install step removes it.
  - `use Mojo::Base` turns every warning back on, so
    `use experimental qw(try)` must come after it; and a Mojo
    rejection's string takes the line of the reader's `await`. The
    recipes say both.
  - The README said a stop cancels what's in flight, which a
    Mojo::Promise can't be; it now says where it can be, as the POD did.
- **Chapter 2 and the synopses, 2026-11-29** (Ekorn-Pipeline-Futures
  8ea9ab6ada90541bda91b332c8ade4551d99a58d and
  67b45b7cfef79f980165fa2808958c6c216fadff): six recipes on
  Mojo::UserAgent, and the note on Net::Async::HTTP.
- **Chapters 3 to 6, 2026-11-29** (Ekorn-Pipeline-Futures
  aaf5b5ef27fcb4794942fd277405e56c2c4d1e66,
  483be5f834a73a2f4c649ef2845ce60b8d12c3b7,
  b70c9a75a5e20d670334c8463d457850f8cc75c6 and
  d3bddc1418261be8c48569353fca900e5a266fdd): Ekorn's sources, its
  stages before and after, its sinks, and order and originals, 26
  recipes, each with Ekorn's parts beside the stage, unchanged. What
  they found, by D9:
  - `from_csv` needs Text::CSV, which Ekorn only recommends, so Futures
    required it on develop and its CI installed it by name, as
    DBIx-Squirrel's `cpanfile` already recommends it itself: Iain made
    it 2026-0068, a requirement of Ekorn's.
  - Links into Ekorn's own how-to went to anchors on MetaCPAN that
    nothing checks; they name the section in words now. If such links
    grow common, `scripts/manuals` could resolve them against the
    installed manual, a change for every copy of it.
  - The examples' helper reads a program's output only from comments
    after a line that prints, so the `dump_to` recipe writes its dump
    to a string and prints that, as Ekorn's own does.
  - Read after an `await`, `result_original` gave a later value's
    original mid-run, and none in the flush, which Perl warns of, as
    D3 says it would; the recipe shows it.
  - Futures loads Ekorn::Pipeline by name now, as Workers does, rather
    than through Ekorn's modules (Ekorn-Pipeline-Futures
    41491c2f20aad78427216d426a374c8ef841dbad).
  - Iain asked that examples scan easily: a pipeline's stages one to a
    line, indented, each with a trailing comma, and a `|` chain a part
    to a line (Ekorn-Pipeline-Futures
    769ac45b003e1a3b2ae77683edf67bf7b159b554); Workers' how-to does the
    same from the start.
- **Chapters 7 to 10, and an appendix, 2026-11-29**
  (Ekorn-Pipeline-Futures b2b89e5d32c66a81fb89aff0e68a32b75b73f155,
  ce043653b71997057bf3679d898ff1f1494bbd5c,
  d67e24e2828cc0d346cec13458d46b535966e262,
  9204902446640667999f9978cdd2cf593f85d823 and
  6f9a6fe47956aa2ce9a14c27b5247b836022e30f): failures, building on
  the stage, whole problems, among them one filling in database rows
  with DBIx::Squirrel as D10 allows, and limits with every message,
  as D8 asked; then, as Iain asked, an appendix for readers, matching
  each promise to the recipes that show it, and listing what writing
  them found. Long lists of values went one to a line too, at Iain's
  word (Ekorn-Pipeline-Futures
  986f40f00a93d00fb44c57e9e2a654b4cc1c5c2a). What they found, by D9:
  - A pipeline run inside a block runs synchronously, so the outer
    stage takes one value at a time: three albums took three seconds,
    not one. Before the block's first `await` it works, slowly; after
    it, on Mojo, it croaks, as D2 says. Two stages in a row is the
    recipe.
  - Mojo::Promise's `map`, with `concurrency`, is what a Mojolicious
    app's handler should use instead. A blocking request from outside
    the app, `$ua->get`, beside the handler's own non-blocking ones on
    the same user agent, broke the connection now and then, as Mojo
    runs blocking requests on a loop of its own: the recipe asks with
    `get_p` and `->wait`, and passed eight runs of eight.
  - `$c->ua` can't reach an app served from inside the program by
    another user agent; the recipe uses the program's own.
  - Installing DBIx::Squirrel v4.3.0 from CPAN, with Iain's go-ahead,
    kept Ekorn v0.5.0, as its range is Futures' own; CI installs it
    and DBD::SQLite on Windows too.
  - Removing Workers' alias failed its `dbix-squirrel-checks` job, as
    that job pins DBIx-Squirrel to a commit, which still had the old
    test; pinned to DBIx-Squirrel's new commit, it passes
    (Ekorn-Pipeline-Workers 915c1f298ebb9e81962e2287a41d25f5f4b1d680).
  - Chapter 7's programs with `try` use Future::AsyncAwait, where the
    order of the `use` lines doesn't matter, so 2026-0067's trap bit no
    more: twice in all, in chapter 2.
- **A primer, questions, and where to start, 2026-11-29**
  (Ekorn-Pipeline-Futures af8f342d90bd5160978bd88b4ddd0c7f3e52f382 and
  d519accd0dc50ea94dc35332e5791804916a5f2c): the primer D8 asked for,
  chapter 11's questions, with the stage's own cost measured at about
  6 microseconds a value on an Apple M2, and, from the review Iain had
  made of the how-to, learning paths near its start. Iain chose to
  write Workers' how-to next, before either reference; `TODO.md` has
  how to start it cold.
- **`main` protected, 2026-11-29** (Ekorn-Pipeline-Futures
  5038ecc15ea63680feae05481d500c6483725476): D14's ruleset, made that day, requiring the 14 jobs that ran
  on `develop`'s tip, the how-to's three among them.
- **The reference, 2026-11-29** (Ekorn-Pipeline-Futures
  922561156d2a9fa6ac808855c4126a9ffab26c34): `docs/REFERENCE.md`, made
  into Ekorn::Pipeline::Futures::Manual::Reference, as the
  documentation's task below asks: "not inside a running loop" as a
  warning at its top (D2), then each stage, what a block may give and
  sees, how the stage waits, order, failures and stops, the
  running-loop rule at length, the three corrections as "What the
  stages don't do", a Guarantees table linking each promise to the
  how-to's recipes, and every message. Its examples run in
  `xt/examples.t`, copied from Workers' with `xt/lib/Programs.pm`, in
  CI's `how-to` job on Linux, macOS and Windows. Probes of the code
  against its POD, first, found D15 to D17, done before it
  (8e581526ec1b1787754387cf582bc194a45eb28d). What writing it found:
  - As in Workers, once the values run out the stage's flush waits for
    everything it holds before passing any on, so a stop after the
    stage then cancels nothing; the reference and the POD say so.
  - A block giving several values, a Future among them, isn't awaited:
    they're its results as they are. The POD says so.
  - Output comments after a callback that prints aren't read, as
    `xt/lib/Examples.pm` reads only lines after a statement that
    prints; the running-loop example prints on one line instead.
- **The decision tree, 2026-11-29** (Ekorn-Pipeline-Futures
  eb082a321ad3d6b8749ef5cd2e933bf4f5d25df0 and Ekorn-Pipeline-Workers
  d2d2349b1930aa36aa7774e9b906f96c7bb46b6a): at the top of both
  READMEs, "This, Workers, or neither?" and "This, Futures, or
  neither?", and of Futures' how-to, "Is this the guide you need?", as
  Workers' had it, each pointing to the other. Both READMEs now name
  their two manuals, and Workers' its measured start-up costs; and
  `xt/examples.t` compiles each README's examples, as Ekorn's does,
  which needed the examples to declare what they use. Then D18's
  mentions in Ekorn-Pipeline's own docs.
- **The wash-up, 2026-11-29** (Ekorn-Pipeline-Futures
  9d55e773e6997cbf853cf8e76db7291448ea00c1): an audit of everything,
  as there's no tag yet, as 2026-0065's was, with the tests and
  coverage saved first and each finding reproduced. Checked, and
  sound: every message raised is in DIAGNOSTICS, and every entry
  raised, each read beside its condition; coverage 100% on every
  measure; tests twice on 5.36 and once on 5.44; and the stage's own
  cost, 6.6 µs a value, as the how-to's "about 6" says. Found and
  fixed, ranked:
  1. Three recipes raced on a slow runner, failing CI's macOS how-to
     job on a commit that changed only the README: pages 0.1 s apart
     through a server whose first connection can take longer; a feed
     whose third look-up beat the second by only 0.1 s; and two runs,
     of about 1 s and 1.6 s, printed rounded to the nearest. Their
     waits are wider, so each order and time holds with room.
  2. Seven recipes printed seconds rounded to the nearest; each waits
     whole seconds, so they round down, with `%d`, as Workers' do.
  3. The how-to twice said the Net::Async::HTTP issue had been reported
     to its author, with a fix; it hasn't yet, and it says so, as Iain
     pointed out. 2026-0066 is the report.
  4. The reference said a Future tied to Mojo's loop croaks inside it,
     not which message: it's the one for what's still waiting.
  5. `use Ekorn::Pipeline`, in Futures.pm, used only by its POD.
  Noted, not changed: a stage whose blocks give Futures of two loops,
  some IO::Async's and some Mojo's, waits as ready by a clone of the
  oldest's kind, so runs only that one's loop while it waits; no recipe
  or caller does so, and none is documented as working.
- **Released, 2026-11-29:** Ekorn-Pipeline-Futures v0.1.0, as Iain
  asked, from its `main`, made at
  d38cc21228208c774274c4f1f868a18bec9d4918, with a signed tag and a
  GitHub release, every one of `main`'s 14 required jobs passing on it,
  and the tarball's release tests passing before the tag and from it.
  On CPAN that night, MetaCPAN showing it about half an hour after
  PAUSE's email. The experiment branch became the tag
  `archive/2026-0064-future-stages`. Ekorn-Pipeline's next release,
  v0.5.2, carries D18's mentions. Iain makes the PDFs himself, with
  `scripts/readme-pdf.sh`, when he wants them.
- **After the release, 2026-11-30:** a block with `local $_ = $_` that
  really waits at an `await` aborts the whole program, by
  Future::AsyncAwait 0.71's panic, on Perl 5.36 to 5.44; so does a
  `local` of another package variable, or of an element of one, but not
  one whose scope ends before the `await`. The POD's rules for a block,
  the reference and the how-to say so (Ekorn-Pipeline-Futures
  63b7a2fb111172a990574c4da360759c20a85aba), for a v0.1.1.
  `xt/local.t` tests it in child processes. `TODO.md`'s task put the test
  in `t/`, but there a Future::AsyncAwait that keeps a `local` over an
  `await` would stop users installing Futures.

## The documentation of Ekorn-Pipeline-Futures and Ekorn-Pipeline-Workers

Moved here from `TODO.md` on 2026-11-29, word for word, so that the
file could go before v0.5.1's release; the task is this item's and
2026-0065's, and is done here.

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

**Where it stands, 2026-11-29, evening:** both how-tos are written.
Futures' (Ekorn-Pipeline-Futures d519accd0dc50ea94dc35332e5791804916a5f2c):
a primer, eleven chapters of recipes, 63 in all, learning paths, and an
appendix of what the recipes prove and what writing them found; Iain is
having it reviewed, and review comments go into it, recipes re-run
after each. Workers' (Ekorn-Pipeline-Workers
edb180d8d442c3b8a39f1621d20a70c5303ba126), by the steps below: a
primer, twelve chapters, 55 recipes of 66 programs and 58 modules,
learning paths, and an appendix; its progress and findings are in
2026-0065's What happened. Every program in both is tested alone on
Linux, macOS and Windows by `xt/howto.t`. Futures' guide points to
Workers' three ways, and its Futures feeding Workers, which D11 placed
there (Ekorn-Pipeline-Futures db7dcdb49bbc9cacd12b5bad73c0f26c1cf58bf9).
Both references are written too: Workers' (Ekorn-Pipeline-Workers
a5785b737f5bce270f096422ab6dcd850a10c537) and Futures'
(Ekorn-Pipeline-Futures 922561156d2a9fa6ac808855c4126a9ffab26c34), each
with its examples tested on Linux, macOS and Windows by
`xt/examples.t`; what they found is in each item's What happened, and
their probes' decisions are 2026-0065's D17 to D20 and this item's D15
to D17. The decision tree is at the top of both READMEs and both
how-tos, and Ekorn-Pipeline's own docs mention the two (D18), as What
happened says, and both wash-ups are done. **Next:** the first
releases, before Ekorn's next; Iain makes the PDFs himself, when he
wants them.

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
