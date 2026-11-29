# Roadmap

What Ekorn-Pipeline means to do, and why. [Changes](Changes) says what
each release did, and the [README](README.md) what it is now.

Last id: 2026-0068.

Items come in four groups:

- **Now:** being worked on, each with a paragraph and a link to its
  [change record](docs/changes/README.md); never more than three, so
  that it stays a queue;
- **Next:** decided, but not started: what, why, and when it's done;
- **Later:** meant to be done, but not yet planned, in a line or two;
- **Ideas:** might be done, or never; kept so they aren't lost, in a
  line or two, newest last.

Now, Next and Later put the most useful first.

Each item has an id, its year and a serial, such as 2026-0001. The year
is when the item was added, and the serial counts from 0001, starting
again each year. An id is given when the item is added, whichever group
it goes in, and is kept as the item moves, so that 2026-0001 means the
same item in a commit message years later. It names the item's change
record, its line in Changes ("(roadmap 2026-0001)") and any branch for
it. The line above gives the last id allocated.

Each item has a size too, a guess at how much work it is, as a T-shirt
size and its story points: XS 1, S 2, M 3 and L 5. Sizes compare items
with each other; they aren't a measure of time. An item bigger than L
is split into items that aren't, each saying what it was split from.
An item that can't be done before another says so ("Depends on:"), and
is never in a group ahead of it.

An item whose questions aren't all settled says so, and its record
lists them. Work on it starts only once each is settled, or moved to
another item or task.

When an item ships, it leaves here for Changes. An item that's
dropped is deleted, and the commit that drops it names its id.

## Now

### 2026-0064. Stages that wait on Futures, for concurrent I/O

Added 2026-11-28. **Size:** L (5). Split from 2026-0059, whose stages
forked their workers, which Windows can't do as Unix does.

A stage whose block returns a Future or a promise, such as an `async
sub` made with Future::AsyncAwait, keeping up to `$n` in flight and
passing their results on in the order the values came, or as they
finish, while it drives an event loop: many requests at once, in one
process, for pages, REST calls and asynchronous database drivers. Its
own distribution, on Ekorn's protocols; the run stays synchronous. It
holds values back, so says where each came from (2026-0060), and
would give results as they're ready with 2026-0061. Prototyped on the
branch `experiment/2026-0064-future-stages`, on IO::Async and Mojo,
Windows included, and now a distribution of its own,
[Ekorn-Pipeline-Futures](https://github.com/nukopian/Ekorn-Pipeline-Futures),
run from this session; [its record](docs/changes/2026-0064-future-stages.md)
has the decisions and the plan.

**Decisions:** D1 to D14 settled: whatever `await` takes; not inside
a running loop, with a message for what's still waiting; context read
before the first `await`; `$n` counts what's pending; limits to a host
are the client's, the docs using Mojo::UserAgent; its own repository,
Ekorn-Pipeline-Futures; the how-to's recipes run alone, on three
systems, holding the reader's hand, with friction fixed as found;
DBIx::Squirrel only outside the loop; I/O and CPU in the guide that
fits; both stages exported by default; `in_futures_any` renamed
`in_futures_as_ready`; `main` protected by a ruleset before it exists.

### 2026-0065. Stages that run each value in a worker process

Added 2026-11-28. **Size:** M (3). Split from 2026-0059.

`in_workers`, `in_workers_as_ready` and `once_per`, as 2026-0059 had them,
running each value in a pool of workers that are fresh perls, on every
platform, Windows included, each talking to the parent on a socket of
its own: for blocking libraries, such as the DBI, and work for the CPU.
The block is a named function, `'Module::function'`, never a closure.
Its own distribution,
[Ekorn-Pipeline-Workers](https://github.com/nukopian/Ekorn-Pipeline-Workers),
run from this session, needing nothing beyond Ekorn. Prototyped on the
branch `experiment/2026-0065-mce-worker-stages`, where an MCE pool was
tried first and dropped, as Windows tears its workers down;
DBIx-Squirrel's checks of its rows pass through it, on Windows too.
[Its record](docs/changes/2026-0065-mce-worker-stages.md) has the
decisions.

**Decisions:** D1 to D9 settled: workers start at a run's first value;
`init` and `done`, named; a pool for each run; a worker connects for
itself; proved on Windows; its own repository, Ekorn-Pipeline-Workers;
fresh perls on every platform, blocks named or code references to
named subs; `in_workers_any` renamed `in_workers_as_ready`; `main`
protected by a ruleset before it exists.

### 2026-0068. Text::CSV required, not recommended

Added 2026-11-29. **Size:** S (2).

Text::CSV in `cpanfile`'s `requires`, as JSON::MaybeXS is, so that
the distributions built on Ekorn, and their readers, no longer install
it for themselves: DBIx-Squirrel recommends it itself, and
Ekorn-Pipeline-Futures' CI installs it by name. It supersedes
2026-0049's D1, and ships as v0.5.1.
Shipped in v0.5.1; left are the message to DBIx-Squirrel, and
Futures' and Workers' own Text::CSV lines dropped.
[Its record](docs/changes/2026-0068-text-csv-required.md) has the plan.

**Decisions:** D1 settled: required, as JSON::MaybeXS is.

## Next

None.

## Later

### 2026-0066. Net::Async::HTTP's connections, reported upstream

Added 2026-11-29. **Size:** S (2). **Depends on:** a release of
Net::Async::HTTP that fixes it.

Net::Async::HTTP 0.50 leaves a request waiting for a busy connection,
one round late, even with `max_connections_per_host => 0`, so
Ekorn-Pipeline-Futures' how-to uses Mojo::UserAgent for HTTP. Iain
reports it, with a reproduction and a fix; once a release fixes it,
the how-to gets its recipes back.
[Its record](docs/changes/2026-0066-net-async-http-connections.md)
has the report, the patch and the steps.

## Ideas

An idea is a numbered heading, the date it was added, its size, and a
line or two on what and why. Each is kept, promoted to Later or Next
with its id, or dropped, as Iain decides.

### 2026-0061. A stage given the chance to act between its inputs

Added 2026-11-27. **Size:** M (3).

A stage that holds values back gives them only when it's given a value
or flushed, so it can't give what's ready between inputs, such as
results back from workers or a batch by time, and a flush that has
given values can't then die without losing them. One answer would
serve both: a stage that says so is asked for what's ready between
inputs, and again as its input runs out, before its flush. Out of
2026-0060's D18, with DBIx-Squirrel's two conditions: something a
stage declares, so a feed's push of nothing still runs nothing for
other stages, and the error's message kept.

### 2026-0067. Import tags for Futures' `async` and `await`

Added 2026-11-29. **Size:** S (2).

`use Ekorn::Pipeline::Futures qw(:mojo_async)` or `qw(:io_async)`,
importing both stages and Future::AsyncAwait's `async` and `await`,
with Mojo::Promise as the future class for `:mojo_async`, as Mojo::Base
does through `import_into`. It would save a line in each program, and
the trap of `use Mojo::Base` turning warnings back on after
`use experimental qw(try)`, at the cost of naming classes the stage
doesn't (2026-0064's D1) and of hiding where `async` comes from. Weigh
it again after the how-to's chapter on failures, by how often that
trap bites.
