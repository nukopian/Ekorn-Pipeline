# 2026-0064. Stages that wait on Futures and promises, for concurrent I/O

**Status:** in progress

**Decisions:** D1 settled: whatever `await` takes, through its
`AWAIT_` methods. D2 settled: not inside a running loop, croaking, for
programs that run none; amended with a second message for what's
still waiting after its wait. D3 settled: the block reads its context before
its first `await`, as a rule in the docs. D4 settled: `$n` counts what's
pending, results held for their turn included. D5 settled: limits to a
host are the HTTP client's. D6 settled: its own repository,
Ekorn-Pipeline-Futures.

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
25ef61e44a0a5d252057188887818ed84487d0fb, under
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
- **Left:** branch protection on `main`, Iain's; a wash-up; and the
  first release, which Iain agrees.
