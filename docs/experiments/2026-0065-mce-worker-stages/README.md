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
   of everything the parent held, a database handle included. The cause under them all is the clone's teardown, which
   a stage can't reach: it's in everything the program holds. `once_per`
   passed all 11 on Windows, and `t/after.t` and most of
   `t/in_workers.t` passed in some runs.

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
  point Windows users to 2026-0064's stages for I/O.

- Is 71 µs a value acceptable, or is it worth a channel for each
  worker, so the parent knows which value each has (finding 2) and
  could wait on them without polling (finding 4)?
- Should `in_workers` take MCE's options, such as the serialiser, or
  keep MCE out of its interface?
- After a stop, should a worker still working be killed, where the
  platform allows, rather than let finish (finding 3)?
