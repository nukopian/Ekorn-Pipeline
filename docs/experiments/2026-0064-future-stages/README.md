# Stages that wait on Futures and promises (roadmap 2026-0064)

A prototype, kept so its findings needn't be found again. Nothing here
is part of Ekorn-Pipeline: this directory lives only on the branch
`experiment/2026-0064-future-stages`, made from `develop` at
695d3640900ed050d4011cdeb4d16735d994b309, and Minilla leaves `docs/`
out of the distribution in any case. It runs against Ekorn v0.5.0's
core, unpatched.

## What it is

`lib/Ekorn/Pipeline/Futures.pm` has two stages, each a `gather` that
holds values back:

- **`in_futures($n, $block)`:** calls `$block` for each value, in the
  stage, as a map would; the block returns something to await, or else
  its results. Up to `$n` are pending, not yet passed on, at once.
  Results go on in the order the values came.
- **`in_futures_any($n, $block)`:** the same, passing results on as
  they're ready.

The stage names no event loop, and no one class. It takes whatever
Future::AsyncAwait's `await` takes, through the methods `await` itself
uses (`AWAIT_IS_READY`, `AWAIT_ON_READY`, `AWAIT_GET`, `AWAIT_WAIT`,
`AWAIT_CLONE`, `AWAIT_DONE`): a Future, such as IO::Async::Future or
Future::Mojo, and a Mojo::Promise, as Mojo::UserAgent's `get_p` and
Mojo's own `async` subs give it, with nothing between. It waits by
`AWAIT_WAIT`, which runs the loop the thing is tied to; the run itself
stays synchronous. Waiting for any, it makes a new one of the oldest's
kind (`AWAIT_CLONE`), made ready by the first of those pending to be.

A failure is thrown in its turn, after the results before it, as a
stop in the block is, with its values; an error or a stop thrown before
the block returns anything takes its turn the same way. A stop after
the stage, or a run ended from outside, cancels what's in flight where
it can be: a Future, not a Mojo::Promise. Each result says where it
came from (2026-0060's `kept_origin` and `gives`).

## Running it

From this directory, with the modules from CPAN in a library of their
own, so Ekorn's are untouched (on Perl 5.44, another directory, as
Future::AsyncAwait is built for the Perl it's installed with):

```sh
perlbrew exec --with perl-5.36.3@ekorn-pipeline cpanm -n -L local Future Future::AsyncAwait IO::Async Net::Async::HTTP Net::Async::HTTP::Server Mojolicious Future::Mojo
perlbrew exec --with perl-5.36.3@ekorn-pipeline prove -Ilocal/lib/perl5 -Ilib -I../../../lib t
perlbrew exec --with perl-5.36.3@ekorn-pipeline perl -Ilocal/lib/perl5 -Ilib -I../../../lib probe.pl
```

`.github/workflows/experiment.yml`, on this branch only, runs `t/` on
Linux and Windows, with Strawberry Perl, on Perl 5.36 and 5.42, on
every push to it.

## The tests

`t/in_futures.t` (13), with timers on IO::Async's loop for the I/O:
order, and order ignored; speed; never more than `$n` in flight; drops,
several results, and a block giving plain results; errors and stops in
their turn, thrown before or after an `await`; a stop after the stage
cancelling what's in flight, its source told `stopped`; each result's
own `result_original`, ordered and not; the block's context before and
after an `await`; nested in itself; read with `next` and `all`; and
run from inside a callback of IO::Async's running loop.

`t/http.t` (3): real HTTP, through Net::Async::HTTP, to a server on the
same loop, in the same process (Net::Async::HTTP::Server), so it needs
no fork and runs as it is on Windows: forty pages at once, in order;
how many connections the client opens; unordered, and cut short by a
`take`.

`t/mojo.t` (8): real HTTP through Mojo::UserAgent, to a Mojolicious
app its own server runs on Mojo's loop, in the same process: forty
pages, `get_p`'s promises given as they are; Mojo's own `async` and
`await`; through Future::Mojo; unordered; a rejection in its turn; each
result's own original; cut short, leaving promises to settle; and a
pipeline run inside Mojo's running loop, which croaks.

The first two files passed on Perl 5.36 and 5.44 on macOS, and on 5.36 and 5.42 on
Linux and on Windows, with Strawberry Perl (run 46169431771, on
009410d88b055741066a92592272b84f88b23150), with Future 0.54,
Future::AsyncAwait 0.71, IO::Async 0.805, Net::Async::HTTP 0.50 and
Net::Async::HTTP::Server 0.15. On Windows, forty pages of 100 ms took
0.37 s, and fifty timers of 100 ms, ten at a time, 0.52 s: the stage,
the loop and the server need nothing Windows lacks. With Mojolicious
9.54 and Future::Mojo 1.003, all three pass on Perl 5.36 and 5.44 on
macOS, and on 5.36 and 5.42 on Linux and Windows (run 46170323322, on
1409a8c0924814c1b5f8d935aa39aaf44c5b31fb): on Windows, forty pages
through Mojo::UserAgent took 0.24 s.

## Measured, on Perl 5.36

`probe.pl`, 40 requests of 100 ms, to a local HTTP::Daemon that forks
a child for each connection, which answers that connection's requests
one at a time, as most servers do:

| | Time |
|---|---|
| `n = 1` | 4.22 s |
| `n = 20`, Net::Async::HTTP as it comes | 4.12 s |
| `n = 20`, `max_connections_per_host => 0` | 0.66 s |
| `n = 40`, `max_connections_per_host => 0` | 0.57 s |

Through Mojo::UserAgent, `n = 20`, to its own server: 0.23 s for the
forty, a connection each, with no setting.

The stage costs about 6 µs a value with Futures already done (5.5 µs
when it called Future's own methods, 6.2 µs through the `AWAIT_`
ones), against 0.6 µs for a map, and about 20 µs with a round of the
loop: it pays for anything of a millisecond or more.

## What it found

1. **Net::Async::HTTP opens one connection to a host, by default, and
   pipelines every request on it.** A server answering a connection's
   requests one at a time, as most do, then answers them one at a time
   however many the stage has in flight: `n = 20` was no faster than
   `n = 1`. `max_connections_per_host => 0` lifts it. `t/http.t`'s
   server answers pipelined requests at once, so it counts the
   connections rather than timing them. A limit to a host is the
   client's, then, and the stage's `$n` the limit overall.
2. **The block sees its value's context only until its first
   `await`.** Called in the stage, it sees the run as a map would;
   once it's waited, it resumes inside whatever the stage is doing
   then, and `result_original`, `result_number` and the context are
   where the run has got to. A block must read them first.
3. **What's in flight moves only while the stage waits.** Between its
   steps, while the source reads or other stages run, nothing runs the
   loop. 2026-0061, a stage acting between its inputs, bears on it.
4. **`$n` counts results held for their turn as well as those in
   flight.** Ordered, one slow value leaves the rest of `$n` idle once
   it's full, as the worker stages' window did; `in_futures_any` goes
   round it.
5. **A Mojo::Promise needs no bridge.** Mojo::Promise implements the
   methods Future::AsyncAwait awaits through, as Future does, so the
   stage takes either, and Mojo's own `async` subs, which give
   promises, as they are. Future::Mojo works too, but isn't needed.
6. **A loop already running: IO::Async runs again, Mojo can't.**
   Called from inside a callback of IO::Async's running loop, the
   stage's wait runs the loop again, inside it, and the run gets every
   result. Mojo's loop can't be run from inside: Future::Mojo croaks,
   and a Mojo::Promise's `AWAIT_WAIT` returns at once, warning, still
   waiting, so the run would spin. The stage asks a Mojo::Promise's
   loop first, croaking "Can't wait for a result: its event loop is
   already running, and a pipeline runs synchronously inside it", as it
   does for anything else still waiting after its wait. In a
   Mojolicious app, then, a request's handler can't run these stages;
   in an IO::Async program, it can, blocking only what runs the loop
   that called it.
7. **A Mojo::Promise can't be cancelled.** A stop after the stage
   leaves what's in flight to finish, unheeded, when Mojo's loop next
   runs; Futures are cancelled.
8. **A callback giving a Future to a Mojo::Promise's `then` is taken
   as a promise to follow:** relaying into Future::Mojo, return nothing
   from the callbacks, or Future warns of `then` in void context.
9. **Test servers need a backlog.** HTTP::Daemon listens with 5, and
   IO::Async with 3: twenty connections at once were reset until both
   were given 128.

## Open questions

- Is taking whatever `await` takes, through its `AWAIT_` methods, the
  right contract (finding 5), or should the stage name the classes it
  knows? The methods are Future::AsyncAwait's protocol, documented in
  Future::AsyncAwait::Awaitable, not Future's own.
- In a Mojolicious app, a request's handler can't run these stages
  (finding 6). Is croaking enough, said in the docs, or should the
  stages, or another, give a promise for the run's results, so a
  handler can `await` the pipeline itself? That is a run that isn't
  synchronous, which Ekorn doesn't have.
- Should the stage say which loop's Mojo check it makes, or ask any
  awaitable whether its loop is running, by a method of its own?
- Should the block be given the context it was called with, so it can
  read it after an `await` (finding 2), or is that a rule in the docs?
- Should `$n` count only what's in flight (finding 4), the stage
  holding finished results apart, with a window as the worker stages
  had?
- Is there anything for the stage to do about limits to a host
  (finding 1), or is that the client's alone?
