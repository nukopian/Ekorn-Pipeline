# Stages that wait on Futures (roadmap 2026-0064)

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
  stage, as a map would; the block returns a Future, as an `async sub`
  made with Future::AsyncAwait does, or else its results. Up to `$n`
  are pending, not yet passed on, at once. Results go on in the order
  the values came.
- **`in_futures_any($n, $block)`:** the same, passing results on as
  their Futures are ready.

The stage names no event loop. It waits by awaiting a Future, which a
Future tied to a loop, such as IO::Async::Future, does by running that
loop; the run itself stays synchronous. A failed Future is thrown in
its turn, after the results before it, as a stop in the block is, with
its values; an error or a stop thrown before the block returns a Future
takes its turn the same way. A stop after the stage, or a run ended
from outside, cancels what's in flight. Each result says where it came
from (2026-0060's `kept_origin` and `gives`).

## Running it

From this directory, with the modules from CPAN in a library of their
own, so Ekorn's are untouched (on Perl 5.44, another directory, as
Future::AsyncAwait is built for the Perl it's installed with):

```sh
perlbrew exec --with perl-5.36.3@ekorn-pipeline cpanm -n -L local Future Future::AsyncAwait IO::Async Net::Async::HTTP Net::Async::HTTP::Server
perlbrew exec --with perl-5.36.3@ekorn-pipeline prove -Ilocal/lib/perl5 -Ilib -I../../../lib t
perlbrew exec --with perl-5.36.3@ekorn-pipeline perl -Ilocal/lib/perl5 -Ilib -I../../../lib probe.pl
```

`.github/workflows/experiment.yml`, on this branch only, runs `t/` on
Linux and Windows, with Strawberry Perl, on Perl 5.36 and 5.42, on
every push to it.

## The tests

`t/in_futures.t` (12), with timers on IO::Async's loop for the I/O:
order, and order ignored; speed; never more than `$n` in flight; drops,
several results, and a block giving plain results; errors and stops in
their turn, thrown before or after an `await`; a stop after the stage
cancelling what's in flight, its source told `stopped`; each result's
own `result_original`, ordered and not; the block's context before and
after an `await`; nested in itself; read with `next` and `all`.

`t/http.t` (3): real HTTP, through Net::Async::HTTP, to a server on the
same loop, in the same process (Net::Async::HTTP::Server), so it needs
no fork and runs as it is on Windows: forty pages at once, in order;
how many connections the client opens; unordered, and cut short by a
`take`.

Each passes on Perl 5.36 and 5.44 on macOS, and on 5.36 and 5.42 on
Linux and on Windows, with Strawberry Perl (run 46169431771, on
009410d88b055741066a92592272b84f88b23150), with Future 0.54,
Future::AsyncAwait 0.71, IO::Async 0.805, Net::Async::HTTP 0.50 and
Net::Async::HTTP::Server 0.15. On Windows, forty pages of 100 ms took
0.37 s, and fifty timers of 100 ms, ten at a time, 0.52 s: the stage,
the loop and the server need nothing Windows lacks.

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

The stage costs about 5.5 µs a value with Futures already done, against
0.67 µs for a map, and about 20 µs with a round of the loop: it pays
for anything of a millisecond or more.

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
5. **Test servers need a backlog.** HTTP::Daemon listens with 5, and
   IO::Async with 3: twenty connections at once were reset until both
   were given 128.

## Open questions

- Should the stage take a Mojo::Promise, or anything with a `then`, as
  well as a Future, so that Mojolicious's users needn't bridge it with
  Future::Mojo?
- What should happen in a program whose loop is already running, such
  as a Mojolicious app or an IO::Async daemon: does awaiting inside it
  work, block it, or croak, and on which loops?
- Should the block be given the context it was called with, so it can
  read it after an `await` (finding 2), or is that a rule in the docs?
- Should `$n` count only what's in flight (finding 4), the stage
  holding finished results apart, with a window as the worker stages
  had?
- Is there anything for the stage to do about limits to a host
  (finding 1), or is that the client's alone?
