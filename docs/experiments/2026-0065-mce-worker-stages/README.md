# Stages that run each value in an MCE worker (roadmap 2026-0065)

A prototype, kept so its findings needn't be found again. Nothing here
is part of Ekorn-Pipeline: this directory lives only on the branch
`experiment/2026-0065-mce-worker-stages`, made from `develop` at
9a644ad58d3f88625480b1531c42e38a7f36ba15, and Minilla leaves `docs/`
out of the distribution in any case. It runs against Ekorn v0.5.0's
core, unpatched. Its record, `docs/changes/2026-0065-mce-worker-stages.md`
on `develop`, has the decisions it was built to.

## What it is

2026-0059's stages, `in_workers`, `in_workers_any` and `once_per`
(`experiment/2026-0059-worker-stages`, its
`where-values-came-from/workers/`), with their pool rebuilt on MCE in
place of `fork`, pipes and `select`. What the stages do is unchanged:
order, the window, stops and errors crossing back, the block's context
replayed in a one-value run of its own, and where each result came
from.

The pool, `Ekorn::Pipeline::Workers::Pool`, starts `$n` workers with
MCE::Child as the first value is sent (D1), and talks to them on one
MCE::Channel: values go out with `send`, to whichever worker is free,
and replies come back with `send2`. MCE serialises both ways. As the
run ends, the channel's ended, each worker leaves once what was sent is
done, and the replies still coming are read and dropped.

Each worker is set up as D2 settled:

```perl
in_workers(4, sub ($row, $dbh) { ... },
    init      => sub ($dsn) { DBI->connect($dsn, ...) },
    init_args => [$dsn],
    done      => sub ($dbh) { $dbh->disconnect });
```

`init` runs once in each worker as it starts, given `init_args`; what
it returns follows the value in each call of the block, and is given to
`done` as the worker leaves. A failed `init` is the run's error, "in_workers'
worker couldn't be set up: ...". `once_per` takes the same.

## Running it

From this directory, with MCE in a library of its own, so Ekorn's are
untouched:

```sh
perlbrew exec --with perl-5.36.3@ekorn-pipeline cpanm -n -L local MCE
perlbrew exec --with perl-5.36.3@ekorn-pipeline prove -Ilocal/lib/perl5 -Ilib -I../../../lib t
perlbrew exec --with perl-5.36.3@ekorn-pipeline perl -Ilocal/lib/perl5 -Ilib -I../../../lib probe.pl
```

`.github/workflows/experiment.yml`, on this branch only, runs `t/` and
`probe.pl` on Linux and Windows, with Strawberry Perl, on Perl 5.36
and 5.42, on every push to it (D5).

## The tests

2026-0059's, with two changed and two added. `t/in_workers.t` (26),
`t/once_per.t` (11) and `t/after.t` (4): order; speed; drops and
several results; no workers for a run without values; a stop after the
stage, its source told; errors and stops in the block; a worker that
dies hard; values that can't cross; an iterator let go; fed; nested in
itself; two runs at once; the block's context against the same block
in a stage; unordered; `once_per`'s keys, joins, `hold` and context;
and each result's own original after each stage.

- **Changed:** a worker that dies hard. The fork prototype gave each
  worker its own pipe, so knew which value a dead one had; here any
  free worker takes the next value, so the error says how many were in
  flight, not which. Both tests load POSIX themselves, which the module
  no longer does.
- **Added:** workers start at the first value, after what the run
  makes as it starts: a class made by the source as the run starts has
  its methods in the workers, as DBIx-Squirrel's row classes would
  (D1). And each worker set up once, given `init_args`, its state given
  to the block and to `done`, in the worker `init` ran in; a failed
  `init`, the run's error; `init` that isn't code, croaked as the stage
  is made (D2).

Each passes on Perl 5.36 and 5.44 on macOS, three times running, with
MCE 1.904, and on 5.36 and 5.42 on Linux. **On Windows they don't
pass yet:** see finding 6.

## Measured, on Perl 5.36

| Workers | 32 jobs of 100 ms |
|---|---|
| 1 | 3.27 s |
| 2 | 1.64 s |
| 4 | 0.83 s |
| 8 | 0.44 s |
| 16 | 0.25 s |

The same as the fork prototype's, within a hundredth of a second.

The stage costs about 64 µs a value with a block that does nothing, on
4 workers (71 µs before the pool froze its own messages), against 18
to 20 µs with forks and pipes: it pays for work
of several milliseconds or more, as a query or a request is. A run of
one value, starting and ending 4 workers, takes 11 ms.

## What it found

1. **The stages needn't change.** 2026-0059's pool knew nothing of
   order or keys, so only it was rebuilt; 37 of its 39 tests passed
   unchanged against MCE, and the other two only for what's in finding
   2.
2. **A dead worker's value isn't known.** Workers take values from one
   channel, so a worker that exits without replying is found by
   polling whether each is running, and is an error naming how many
   values were in flight. Telling which would take a message from the
   worker as it takes each value.
3. **What's sent can't be taken back.** A worker waiting in `recv`
   holds the channel's lock, so the parent's `recv_nb`, to take back
   values not yet started after a stop, waits for it, and the run
   hangs. So after a stop each worker finishes what was sent, which
   the window bounds, as the forks ran what they'd been sent; no
   worker is killed. The first draft hung here.
4. **The parent polls.** There's no blocking `recv2` that also notices
   a dead worker, so the parent tries `recv2_nb`, sleeping half a
   millisecond, doubling to 4 ms, between tries. That, MCE's locking,
   and serialising, are the 64 µs.
5. **A class made as the run starts reaches the workers,** as they
   start at its first value: on Unix, and on Windows, where the test
   passed.
6. **On Windows, a worker is a clone of the whole program, taken
   mid-run, and it ends with `CORE::exit`.** MCE::Child ignores its
   `posix_exit` option there, so each worker runs END blocks and
   destructors as it leaves, on its copies of everything the parent
   had: the Ekorn run, the pool, the channel, open files, the test
   harness. Four runs on GitHub's Windows runners, with Strawberry
   Perl 5.36 and 5.42, found, one at a time:
   - its copy of the parent's run ended the parent's pool from the
     worker, which MCE refused 140 times: fixed, the pool ending only
     in the process that started it;
   - `POSIX::_exit` in a worker ended the whole test program, as
     predicted: the two tests of it skip on Windows;
   - appends to one log file from several workers lost lines: the
     tests' workers each write their own;
   - a code reference given to MCE's channel to freeze ended the whole
     program, with status 5 and no message: fixed, the pool freezing
     each message itself with Storable;
   - and then, on the same commit (1ea53a5), 5.36 hung in `t/after.t`,
     which had passed on Windows the run before, until the job's ten
     minutes ran out, and 5.42 ended with status 5, no message, after
     23 of `t/in_workers.t`'s 26, in a test whose block dies while
     other workers are busy.
   Each fix moved the failure on; the last run's are flaky, not the
   same twice.

   Then the pool set `posix_exit => 1`, as DBIx-Squirrel's session
   asked, and loaded `threads` on Windows, so that MCE::Child ends a
   worker there with `threads->exit` (fbd7de4, run 46175808412). A
   test makes an object before the run whose `DESTROY` logs the
   process destroying it. On Linux, no worker destroyed it, and the
   parent did, once. On Windows, on both Perls, each of the three
   workers destroyed it as it left (pids -4960, -7092 and -7108), and
   the parent a fourth time; 5.36 then ended with status 5, and 5.42
   hung until the job's ten minutes ran out. So `threads->exit` doesn't
   spare the clone its teardown: on Windows, a worker destroys its copy
   of everything the parent held, a database handle included.

   The cause under them all is the clone's teardown, which a stage
   can't reach: it's in everything the program holds. `once_per`
   passed all 11 on Windows, and `t/after.t` and most of
   `t/in_workers.t` passed in some runs.

## fresh-perls/: workers that are new perls

The same three stages, on a pool whose workers are new perls, started
fresh, never clones, so there's nothing in a worker to tear down: the
answer to finding 6, and the one that's passed on Windows.

- **Started fresh.** Each worker is `$^X`, given the parent's `@INC`,
  running `Ekorn::Pipeline::Workers::_worker()`: by `fork` and `exec`
  on Unix, so nothing of the parent outlives the `exec`, and by
  `system 1` on Windows, which makes a process of its own.
- **A socket each.** The parent listens on the loopback, on a port the
  system gives; each worker connects back with a random token only it
  was given, and its pid. Messages are frozen by Storable, framed by
  length. `select` waits on the sockets, as it can on Windows, where it
  can't on pipes; nothing polls.
- **Named, not closures.** A fresh perl reaches no closure in this one,
  so the block, `init` and `done` are names, `'Module::function'`,
  which each worker loads; the parent loads them too, so a wrong name
  croaks as the stage is made, and code croaks, saying why. What a
  function needs comes in `init_args`.
- **Set up before the first value:** the pool starts its workers, sends
  each its setup, and waits for each to say it's ready, so a failed
  `init` is the run's error before any value is sent.
- **Ended** by closing each socket, so an idle worker runs `done` and
  exits; one still working, after a stop or an error, is killed, as the
  fork prototype's were. `%Ekorn::Pipeline::Workers::REAPED` keeps
  `waitpid`'s answer for each, for the tests: `kill 0` can't say on
  Windows, where a pid is soon another process's.

`t/workers.t` (16), with the functions it names in `t/lib/Work.pm`:
names, never code; order, drops and several results; in new perls, not
this one; speed; nothing started for a run without values; a stop
after the stage, its source told; errors and stops in their turn; a
worker that dies hard, named by its value; what can't cross; `init`,
`init_args` and `done`, and a failed `init`; the block's context and
original; unordered; each result's own original after the stage;
`once_per`; nested in itself; iterated, and let go. It needs nothing
from CPAN.

They pass on Perl 5.36 and 5.44 on macOS, and on 5.36 and 5.42 on
Linux. On Windows, with Strawberry Perl 5.36 and 5.42 (run
46180239269, on 924d39954f790404e01858afcf2d20ab7eb79d8f), every check
of what the stages do passed, alike on both, with no hang and no
silent exit: all but three of "every worker reaped", which asked
`kill 0`, and which 8f0e2bb55bd26692d478dd0b2bdf447d4140fc50 now asks
of `waitpid`'s answer instead.

| | fresh perls | MCE |
|---|---|---|
| 32 jobs of 100 ms, 1 worker | 3.41 s | 3.27 s |
| 32 jobs of 100 ms, 16 workers | 0.34 s | 0.25 s |
| a value, a block doing nothing, 4 workers | 32 µs | 64 µs |
| a run of one value, starting and ending 4 workers | 52 ms | 11 ms |
| a dead worker's value | named | not known |
| on Windows | passes | doesn't |

**Windows passes** (run 46181951904, on
4c322da02e8680b9721568e041f19ce1a51d32f4): all 16 on Strawberry Perl
5.36 and 5.42, and DBIx-Squirrel's checks of its rows, on SQLite, its
`STORABLE_thaw` hook included (DBIx-Squirrel
8b45181caff9c60c90a6e26f142547c7ab94d56d, in a job of this branch's
workflow). The last two runs before it failed only "every worker
reaped": `waitpid` answers -1 on Windows for a worker the pool has
killed, as Perl's `kill` there has collected it, so the pool now puts a
worker it killed down as reaped when `waitpid` has nothing of it.

Windows costs more to start a perl, on GitHub's runners:

| | Windows, 5.36 | Windows, 5.42 | macOS, 5.36 |
|---|---|---|---|
| a run of one value, starting and ending 4 workers | 444 ms | 262 ms | 52 ms |
| a value, a block doing nothing | 150 µs | 89 µs | 32 µs |
| 32 jobs of 100 ms, 1 worker | 3.60 s | 3.51 s | 3.41 s |
| 32 jobs of 100 ms, 4 workers | 1.22 s | 1.13 s | 0.90 s |
| 32 jobs of 100 ms, 16 workers | 1.79 s | 1.21 s | 0.34 s |

With 16 workers on Windows, starting them outweighs the work, on a
runner of few cores. DBIx-Squirrel's one-row runs with 4 workers, with
DBIx::Squirrel loaded and each connecting, took 400 to 472 ms there.

So a value costs half what it did on MCE, as nothing polls and nothing
locks, and a run pays about 13 ms a worker to start, a perl loading
Ekorn and the block's module; with modules of the caller's, more. The
fork prototype's 18 to 20 µs a value is still the least.

What it changes for callers: a block can't be a closure, on any
platform, so it's the same everywhere; nothing the parent made is in a
worker, so D1's "what the run makes as it starts is in the workers"
no longer holds, and a class made at run time, such as DBIx-Squirrel's
row classes, has to be made in the worker, by `init` or as a row
thaws; and nothing is inherited, so no worker can destroy the parent's
database handle, `posix_exit` or not. DBIx-Squirrel's session has been
asked to try its rows through it (DBIx-Squirrel
d0010e5a541efc7739c05eb6a9e27ed92daca3d3).

## Open questions

- **Windows (finding 6), for Iain.** Workers that are clones taken
  mid-run, and torn down by `CORE::exit`, look unreliable for anything
  the program holds. The ways on: start the workers before any run, so
  less is cloned (against D1, and the test harness is still cloned);
  load `threads`, which MCE::Child's exit uses on Windows if it's
  loaded, and see whether that skips the teardown (tried, and it
  doesn't: finding 6); start workers on
  Windows as new perls, not clones, which takes closures away from the
  block there; or say Windows isn't supported for these stages, and
  point Windows users to 2026-0064's stages for I/O. The third is
  `fresh-perls/`, above, which passes on Windows: so the choice is
  between it, on every platform, and not supporting Windows. On
  Windows it pays a quarter to half a second a run to start 4 workers.
- **If fresh perls:** does D1 still stand, now that nothing the parent
  made reaches a worker, and does D3, a pool for each run, given what
  a fresh perl costs to start? Should a block's module be loaded by the
  worker from its name, as now, or named in a `modules` option?

- Is 71 µs a value acceptable, or is it worth a channel for each
  worker, so the parent knows which value each has (finding 2) and
  could wait on them without polling (finding 4)?
- Should `in_workers` take MCE's options, such as the serialiser, or
  keep MCE out of its interface?
- After a stop, should a worker still working be killed, where the
  platform allows, rather than let finish (finding 3)?
