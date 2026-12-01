# 2026-0065. Stages that run each value in a worker process

**Status:** shipped in Ekorn-Pipeline-Workers v0.1.0

**Decisions:** D1 settled again: workers start at a run's first value,
so an empty run starts none. D2 settled: `init`, with arguments from
the parent, and `done`, named. D3 settled again: a pool for each run.
D4 settled: a worker connects for
itself, never with the parent's handle. D5 settled: proved on Windows
by a workflow on its experiment branch first; it was. D6 settled: its
own repository, Ekorn-Pipeline-Workers. D7 settled: workers are fresh
perls on every platform, their blocks named, or code references to
named subs in modules. D8 settled: `in_workers_any` renamed
`in_workers_as_ready`. D9 settled: `main` protected by a ruleset,
before it exists. D10 settled: the how-to's modules are files beside
each program, found with FindBin. D11 settled: Futures installed from
its git `develop` until it's on CPAN. D12 settled: the how-to's files
and CPU work use Perl's own modules. D13 settled: an error object
crosses as it was. D14 settled: the messages say "the function", not
"block". D15 settled: the messages count values from 1. D16 settled:
a worker's token in its environment, not its command line, from
`/dev/urandom` where there is one.

**Started:** 2026-11-28, in Ekorn-Pipeline-Workers
709bd6b037ba3243cd53817a13a905c2547dbee6

**Origin:** roadmap, added 2026-11-28, split from 2026-0059, whose
forked workers Windows can't run (Ekorn-Pipeline
695d3640900ed050d4011cdeb4d16735d994b309); and a message from
DBIx-Squirrel's session, 2026-11-28, on how its rows cross to workers
(Ekorn-Pipeline 2d259382d4af42f9cbe791eb8b6e95335fd64059)

## Background

2026-0059 prototyped `in_workers`, `in_workers_any` and `once_per`,
running a caller's block for each value in a pool of forked workers,
with `fork`, pipes and Storable: order, a window, stops and errors
crossing back, the block's context replayed, and, with v0.5.0, where
each result came from. On Windows, Perl's `fork` makes a thread in the
same process, where `select` works only on sockets, `kill` can leave
locks held, and `POSIX::_exit` would end the parent too, so Iain
dropped the forks on 2026-11-28. This item keeps the design and puts
it on MCE's workers and channels, which run on Windows, for blocking
libraries, such as the DBI, and work for the CPU; concurrent I/O went
to 2026-0064.

The prototype is on the branch `experiment/2026-0059-worker-stages`, at
cb5f8adb21f836c0946a8b81fa7f1c37fe694985, archived as the tag
`archive/2026-0059-worker-stages` on 2026-11-29, under
`docs/experiments/2026-0059-worker-stages/`, whose README has what was
found: its `where-values-came-from/workers/` is the version on
v0.5.0's `kept_origin`. Its open questions include setting up each
worker, which D2 takes.

### What DBIx-Squirrel said

Asked (DBIx-Squirrel d9d281fc15762317547827be7aa593bfaa1e95c6) whether
its rows survive being frozen and thawed, its session tried them
against Ekorn v0.5.0 on Perl 5.36 and answered, on 2026-11-28:

- **Rows from `iterate`** are plain arrays, or hashes with
  `ekorn_slice`, and cross as they are. No row links back to its
  statement or handle.
- **Rows from `results`** are arrays blessed into a class it makes at
  run time, named from a SHA-1 of the column names. Thawed in a process
  that never ran the query, a row kept its values and its class's name,
  but the class had no methods, and `isa('DBIx::Squirrel::Result')` was
  false. One call in the worker,
  `DBIx::Squirrel::Result->class_for([qw(id name)])`, made the class
  again, so a worker needs the base class and the column names, never
  a handle.
- **The class is made as a run starts,** before its first row. A
  worker forked after that, or a thread cloned after it on Windows,
  has it already; one started before, or kept for a later query with
  other columns, doesn't.
- **It asks** that the workers start at a run's first value, not when
  the pipeline's made (D1), and that each worker's setup take arguments
  from the parent (D2), so that, if workers outlive a run, it can give
  a call making its row classes in a worker: its feature, designed in
  its session, with nothing of its classes known here.
- **It warns** that a forked worker destroying a database handle it
  inherited can close the parent's connection, as it exits or a value
  is freed; it would set `AutoInactiveDestroy`, or `InactiveDestroy`
  in the worker, when it designs lookups (D4).
- **`once_per`'s join** of each key's results back onto its row suits
  it: the caller's code reads the key, so blessed arrays work as well
  as hashes, and the joined row should keep its class.

Lookups in workers, and reads split by key range, stay DBIx-Squirrel's
ideas, to be designed in its session once this item's interface
settles.

### What DBIx-Squirrel's check found

Iain had DBIx-Squirrel's session run its rows through the MCE
prototype, on the branch `experiment/2026-0065-mce-worker-stages`,
archived as the tag `archive/2026-0065-mce-worker-stages` on
2026-11-29 (the task, DBIx-Squirrel 07817a337e8c8f57ee699bfa5b788093ac43ce03). It
answered on 2026-11-28 (Ekorn-Pipeline
588f2ec544d1bd8bcef8abab099b9178827c531d), having run it against
d40cd221bd33b7ce0047292fd76a616f90e8e95a and
1ea53a566fd2fa33e7bcb0cb8154088c888f9420, with MCE 1.904 on Perl
5.36.3, on macOS, on SQLite, PostgreSQL 18 and MySQL 8.4, each with
and without `AutoInactiveDestroy` on the parent's handle: 41
assertions each, all passing.

- **`in_workers`:** every row of a `results` query had its class in
  the workers, with nothing more, as D1 meant; a custom result class
  kept its methods; a row sent back came back a row object.
- **`in_workers_any` and `once_per`:** the same. `once_per` sends only
  the key, and joins in the parent, so the joined row never crosses.
- **Lookups:** each worker connected in `init`, from the DSN in
  `init_args`, and disconnected in `done`; the parent's handle
  answered after each run, and mid-run, its statement still being read.
- **A stop and an error:** each ended the run cleanly, the error
  wrapped as a plain stage's is, with every worker gone.
- **What surprised it:** the parent's handle was safe only because MCE
  turns `posix_exit` on by itself when a package's first worker starts
  inside an `eval`, as the pool's does; with it off, each worker's exit
  destroyed its inherited handle, and closed the parent's connection,
  on PostgreSQL and MySQL. It asked that the pool set `posix_exit => 1`
  itself, which the prototype now does
  (fbd7de495c2c25e4ac90bf2a897e541ad9f6a72d), with a test that no
  worker destroys what the parent held. On Windows MCE ignores
  `posix_exit`; what its exit does to a cloned handle there belongs
  with D5.

It offered its checks, a Test2 file, for the workflow.

### Workers that are new perls, and DBIx-Squirrel's rows through them

On Windows, MCE's workers are clones of the program, taken mid-run,
and torn down as they leave, `posix_exit` or not: each destroyed its
copy of an object the parent held. Threads loaded didn't change it. So
the branch has a second pool, `fresh-perls/`, whose workers are new
perls, each on a loopback socket of its own; a block, `init` and `done`
are named, as `'Module::function'`, as a fresh perl reaches no closure.
Its README has the rest. Every check of what its stages do passed on
Windows, with Strawberry Perl 5.36 and 5.42 (run 46180239269).

Iain had DBIx-Squirrel's session try its rows through it (the task,
DBIx-Squirrel d0010e5a541efc7739c05eb6a9e27ed92daca3d3). It answered on
2026-11-28 (Ekorn-Pipeline cc08d3e660911521ade2a9228e051d53e0de9474),
against 8f0e2bb55bd26692d478dd0b2bdf447d4140fc50, on Perl 5.36.3, on
macOS, on SQLite, PostgreSQL 18 and MySQL 8.4, each with and without
`AutoInactiveDestroy`: 57 assertions each, all passing.

- **A `results` row** arrives with its values and its class's name, but
  the class is empty in a fresh perl, as expected. Two ways mend it:
  `init` calling `class_for` for each base class and its columns,
  given in `init_args`, though a caller must know the columns before
  the run; or, with no `init`, a `STORABLE_thaw` hook on the row
  classes, with an `@INC` hook answering the `require` Storable makes
  of a class it can't find, so a row makes its class as it thaws. That
  adds about 4 µs to a row's freeze and thaw. It's a trial in
  DBIx-Squirrel's checks; whether DBIx::Squirrel takes it is its own
  decision, with its 2026-0067.
- **Rows from `iterate`** cross as they are, through all three stages;
  `once_per` sends only the key, so a joined row never crosses.
- **Lookups** connecting in `init` and disconnecting in `done` left the
  parent's handle answering, mid-run and after, on all three databases.
- **A stop and an error** ended the run cleanly, `%REAPED` holding
  `waitpid`'s answer for every worker.
- **Starting 4 workers** for a one-row run took 35 ms with Ekorn's
  modules alone, 50 ms with DBIx::Squirrel's, and 55, 64 or 92 ms with
  each connecting to SQLite, PostgreSQL or MySQL, against 0.1 ms
  without workers: they pay for queries whose rows take milliseconds.

Its checks are a Test2 file, runnable on SQLite alone, at DBIx-Squirrel
8b45181caff9c60c90a6e26f142547c7ab94d56d, under
`docs/experiments/2026-0067-worker-checks/`, for the branch's workflow
to run on Windows.

A job of the branch's workflow runs them, from that commit, beside the
fresh-perl pool's own tests. On run 46181951904 (Ekorn-Pipeline
4c322da02e8680b9721568e041f19ce1a51d32f4), both passed on Linux and on
Windows, with Strawberry Perl 5.36 and 5.42: DBIx-Squirrel's rows, its
thaw hook included, and every one of the pool's checks, once the pool
put down as reaped a worker it had killed, of which Windows leaves
`waitpid` nothing. Starting 4 workers on Windows cost 262 to 444 ms a
run, against 52 ms on macOS, and 400 to 472 ms for DBIx-Squirrel's
one-row runs, each worker connecting; 16 workers there gained less
than 4, starting outweighing the work. The MCE pool's jobs still fail
on Windows.

## Decisions

Iain settled D1 to D6 as recommended, on 2026-11-28, and D7 the same
day, once the prototypes had been tried on Windows. D7 reopened D1
and D3, which Iain settled again as recommended, and amends D2, D4 and
D6, each saying how.

- [x] **D1.** When do the workers start: when the pipeline is made, when
  a run starts, or at its first value? At a run's first value, as
  2026-0059's prototype forks them, settled on 2026-11-28: a run with no
  values starts none, and anything the run makes as it starts, such as
  DBIx-Squirrel's row classes, is in the workers already, as
  DBIx-Squirrel asked.

  Reopened on 2026-11-28 by D7: a fresh perl inherits nothing, so
  what the run makes as it starts is in no worker, whenever it starts,
  and DBIx-Squirrel's row classes are made there by `init`, or by a
  hook as a row thaws (Background). Recommended: still at a run's
  first value, as `fresh-perls/` has it, now only so that a run with
  no values starts none, and pays nothing to start perls. Settled again
  on 2026-11-28, by Iain, as recommended.
- [x] **D2.** How is each worker set up, and torn down? An `init`
  option, a code reference run once in each worker as it starts, given
  arguments the parent passes (an `init_args` option, or the run's
  context), and a `done` run as it leaves; a failed `init` is the run's
  error, naming the worker, not a value's. MCE's `user_begin` and
  `user_end`, with `user_args`, may be how; the prototype is to confirm
  it. `once_per` takes them too, as it shares the pool. Settled on
  2026-11-28: DBIx-Squirrel asked for setup taking arguments from the
  parent, and 2026-0059 asked the same, for a database handle that
  mustn't cross to a worker.

  Amended by D7: `init` and `done` are named functions, as
  `'Module::function'`, not code references, and MCE isn't used; the
  pool sends each worker its setup, and waits for it to be ready before
  the first value, so a failed `init` is the run's error.
- [x] **D3.** Do workers outlive a run? No, a pool for each run, ended
  by the stage's end, as the prototype has it, settled on 2026-11-28.
  Workers kept between runs would be faster to start, but would carry
  one run's state, such as row classes for other columns, into the next;
  that's for a later item, with D2's `init` as its answer, if a
  measurement shows the need.

  Reopened on 2026-11-28 by D7: a fresh perl costs more to start than a
  fork, about 13 ms a worker on macOS and 65 to 110 ms on Windows, so
  a run of 4 workers pays 52 ms on macOS and 262 to 444 ms on Windows
  before its first value. Recommended: still a pool for each run, as
  now, which carries nothing from one run into the next; a pool kept
  between runs is a later item, if a caller's measurements show the
  start matters, as it would for many short runs, which these stages
  don't suit in any case. Settled again on 2026-11-28, by Iain, as
  recommended.
- [x] **D4.** What do the docs say of database handles? A worker
  connects for itself, in `init`, from a DSN and options, and never uses
  a handle from the parent; on Unix, a forked worker that destroys an
  inherited handle can close the parent's connection, so the parent's
  handle wants `AutoInactiveDestroy`, which is the caller's, or
  DBIx-Squirrel's, to set; on Windows, the DBI refuses a handle in
  another thread. The stages know nothing of the DBI. Settled on
  2026-11-28.

  Amended by D7: a fresh perl inherits nothing, so no worker can
  destroy the parent's handle, and `AutoInactiveDestroy` isn't needed
  for it; the rule that a worker connects for itself, in `init`, stands.
- [x] **D5.** How is it shown to work on Windows? As 2026-0064 was, by a
  workflow on its experiment branch running its tests on Linux and on
  Windows, with Strawberry Perl, on Perl 5.36 and 5.42, before anything
  else is designed on MCE. How MCE starts workers there, and what
  crosses, is what the prototype finds. Settled on 2026-11-28: the forks
  failed on Windows by design, so it's tried there before anything is
  built on MCE.

  It was: MCE's workers failed on Windows (Background), and workers
  that are fresh perls passed, with DBIx-Squirrel's checks, on run
  46181951904. That settled D7.
- [x] **D6.** Where does it live, and what's it called? As 2026-0064's
  D6 recommends, its own repository and distribution,
  Ekorn-Pipeline-Workers, with the module Ekorn::Pipeline::Workers and
  the stages `in_workers`, `in_workers_any` and `once_per`, requiring
  Ekorn::Pipeline `>= v0.5.0, < v0.6.0` and MCE. Settled on 2026-11-28.
  Iain made the repository,
  https://github.com/nukopian/Ekorn-Pipeline-Workers, public and
  empty, the same day, and has this session keep control of it, and of
  the distribution, until it can stand alone with its own roadmap;
  until then its decisions stay here.

  Amended by D7: it needs nothing beyond Ekorn::Pipeline and Perl's own
  modules: not MCE.
- [x] **D7.** Are the workers clones of the program, by MCE, or fresh
  perls, started new? Fresh perls, on every platform, each talking to
  the parent on a loopback socket of its own; and so the block, `init`
  and `done` are named functions, `'Module::function'`, which each
  worker loads, never closures, which a fresh perl can't reach. Settled
  on 2026-11-28, by Iain: "it's a no brainer". On Windows, every clone
  is torn down as it leaves, MCE's `posix_exit` and `threads` or not,
  and destroyed its copy of what the parent held; fresh perls passed
  every check there, Ekorn's and DBIx-Squirrel's. They inherit nothing,
  so no worker can harm the parent's handles; a value costs half what
  it did on MCE (32 against 64 µs on macOS), as nothing polls; and a
  dead worker's value is known again. The costs: no closures, on any
  platform, so the rules are the same everywhere; nothing the parent
  made is in a worker; and starting perls (D3). The MCE pool is kept
  on the branch, as tried and dropped.

  Amended on 2026-11-28, by Iain, as recommended: a block, `init` or
  `done` may also be a code reference to a named sub in a module, as
  `\&Module::function`, whose name `Sub::Util::subname` gives, so what
  the pool sends a worker is still a name. An anonymous sub croaks, as
  it has no name a fresh perl could load, and may close over what's
  only in the parent; so does a sub of the program's script, in
  `main`, which is in no module a worker loads. Iain asked for the
  guard against an anonymous sub. A worker loads the module afresh, so
  what the parent changed in it at run time isn't there, as with a
  name. In Ekorn-Pipeline-Workers
  0204cc0cb8ca04e1021d16171666a52d37d70939, with tests of both forms
  through all three stages.
- [x] **D8.** Is `in_workers_any` the right name? No: it's
  `in_workers_as_ready`, renamed with Futures' `in_futures_any`, so the
  two pairs still match. Settled on 2026-11-29, by Iain, as
  recommended; the reasons are 2026-0064's D13. `in_workers` and
  `once_per` are unchanged, and nothing released called the old name
  (Ekorn-Pipeline-Workers ee0c4760fb1d09010a5c0b7c9ea1d52ce1ee79fa).
  DBIx-Squirrel's checks of its rows, which this distribution's CI runs
  from its experiment branch, call `in_workers_any`, and can't move
  first, so Iain chose to keep it as the same sub, documented as the old
  name, until they call the new one, and to remove it before v0.1.0
  (Ekorn-Pipeline-Workers e4182ee438e437f4175b0afc4a9e045a07d425c6),
  rather than hold the push or let that job fail meanwhile.
  DBIx-Squirrel's checks moved to the new name the same day
  (DBIx-Squirrel 77703dc56351e1cc663fcf358d2e8c254a68e9ba), and the
  alias went, so no release has it (Ekorn-Pipeline-Workers
  b0769529d598067dc7add26df37f806aa7f72681).
- [x] **D9.** How is `main` protected, when it doesn't exist until the
  first release? As Futures' is, by a ruleset on `refs/heads/main`.
  Settled on 2026-11-29, by Iain, as recommended; the rules and the
  reasons are 2026-0064's D14. DBIx-Squirrel's checks are among the
  required jobs, so the first release waits on them too
  (Ekorn-Pipeline-Workers e4eb8962639da3e6d78ca60b51ea1865f659f113).

D10 to D15 are about the how-to, `docs/HOWTO.md`, which follows
2026-0064's D7 to D11, and the friction its recipes found, by D9 there.
Iain settled them on 2026-11-29, in the chat, as the how-to started.

- [x] **D10.** A worker runs a function in a module (D7), so each recipe
  has files beside its program: how does the program find them, and how
  are they tested? Each program says `use FindBin; use lib
  "$FindBin::Bin/lib";`, and the guide says, in words, where to save
  each module; `xt/howto.t` writes a code block after a line
  `<!-- file: lib/My/Module.pm -->` to that path, in the folder of each
  program after it in the same recipe, rather than running it. Settled
  on 2026-11-29, by Iain, choosing FindBin over the recommended
  `use lib 'lib'`, which works only from the program's folder, and over
  `perl -Ilib`, with which no program would run as it stands. The pool
  gives each worker the program's `@INC`, so the workers find the
  module too. `scripts/manuals` drops the comment, so the POD's reader
  has the words.
- [x] **D11.** Two recipes, Futures feeding Workers and one problem
  solved three ways, need Ekorn::Pipeline::Futures, which isn't on
  CPAN yet: how do the libraries and CI get it? From its git `develop`,
  in the how-to's CI job and the coverage job, which runs `xt/`, and
  into Iain's `perl-*@ekorn-pipeline-workers` libraries from its
  working copy; `cpanfile` names it once v0.1.0 is released. Settled on
  2026-11-29, by Iain, as recommended. Named now, it would fail every
  job installing `--with-develop`, as cpanm can't find it.
- [x] **D12.** What do the recipes for files and for the CPU use?
  Perl's own modules, such as Digest::SHA and IO::Compress::Gzip, and
  arithmetic in Perl: nothing to install, so they run everywhere.
  Settled on 2026-11-29, by Iain, as recommended, over thumbnails with
  Imager, which would need image libraries on every runner, Windows
  included.
- [x] **D13.** An error object the function dies with reached the
  program as the string `HASH(0x...)`, with the stage's own line after
  it, as the worker sent every error as a string, though the POD said
  "as it was": object or string? The object, as Ekorn and Futures pass
  one on: the worker sends it as it is when Storable can freeze it, and
  its message, ending in a newline, when it can't, as when it holds a
  handle. Settled on 2026-11-29, by Iain, as recommended, after the
  how-to's probes found it. Its class must be one the program loads for
  its methods to work, as with any value that crosses.
- [x] **D14.** The messages named the function "block", as in "Expected
  block to be a named sub in a module", a word Workers' POD and guide
  don't use for it: rename it? Yes, "the function"; `init` and `done`
  keep their names, and the messages are reworded to read for all
  three. Settled on 2026-11-29, by Iain, as recommended. DBIx-Squirrel's
  checks match none of them.
- [x] **D15.** The messages numbered values from 0, the first being
  "value #0", where Ekorn's `result_number` and "Pipeline stage #1"
  count from 1: count from 1? Yes. Settled on 2026-11-29, by Iain, as
  recommended.

- [x] **D16.** How does a worker prove it's the program's own? Now,
  the pool makes a token of 32 hex digits from `rand`, and gives it to
  each worker on its command line, with the port; a connection is taken
  for a worker only if its first frame has the token and the pid of a
  process the pool started. The command line is public to every user
  of the computer, through `ps` or Windows' process list, so another
  user could read the token while the pool starts its workers, connect
  first with a pid taken from the same list, and be sent `init_args`,
  a DSN and password say, and values, or send back false results. The
  pid check doesn't stop it, as the pid is the connection's own claim.
  `rand` adds a weakness of its own, as it isn't made to be
  unguessable, but reading the command line is the easier way in.
  Found on 2026-11-29, writing the how-to's questions, which say only
  that the token keeps out stray connections, and isn't a secret from
  other users (Ekorn-Pipeline-Workers 8effcd6928cc75f318cb3d3522e8822ed328b4a2).

  Recommended: the token in the worker's environment, not its command
  line, as `EKORN_PIPELINE_WORKERS_TOKEN`, set in the child after `fork`
  and before `exec` on Unix, and with `local` around `system 1` on
  Windows; and, where the system has it, the token read from
  `/dev/urandom`, 16 bytes, with `rand` kept only where it hasn't, as on
  Windows. A process's environment can be read only by its own user and
  the administrator, on Linux (`/proc/PID/environ`), macOS and Windows,
  where its command line can be read by anyone, so the token is then a
  secret from other users. The worker deletes it from `%ENV` once read,
  so the function, and anything it starts, never sees it. The port
  stays on the command line, as it's no secret. Nothing callers see
  changes, so it can go in before v0.1.0, in the wash-up, with a test
  that a worker's command line has no token, and the how-to's answer
  then saying the token is a secret from other users. Against the same user,
  no design helps, as that user can already read and change the
  program's memory. Other ways weighed: the token on the worker's
  standard input, which `system 1` on Windows can't give without a pipe
  of its own; and a socket only the user can open, such as a Unix
  socket in a private folder, which Windows' Perls don't all have.

  Settled on 2026-11-29, by Iain, as recommended: "I can't come up
  with a better way". Done the same day, with the guide's answer put
  right (Ekorn-Pipeline-Workers b7838eb2a96fb2aece8ec35f085e16b56cb2ddb0).

D17 to D20 come from probes of the code against its POD, made as the
reference started, at Ekorn-Pipeline-Workers
edb180d8d442c3b8a39f1621d20a70c5303ba126. Iain settled all four on
2026-11-29, in the chat, as recommended, and they were done the same
day, with tests and the POD
(Ekorn-Pipeline-Workers 140a6a07069e6acedfcf9b00b0747b162c14582a).

- [x] **D17.** A stop from the function, met while the stage flushes,
  lost the results the flush had already taken: `in_workers(4, ...)`
  over 1 to 4, value 4 stopping while 1 to 3 still ran, gave
  `3, 'stop'`, not `1, 2, 3, 'stop'`, as each take in the flush
  threw only what it had taken itself; `once_per`'s flush did the
  same. In a step it was right. Fix it, or document it as a limit?
  Fix it: unlike an error, a stop carries values, so the flush's limit
  (Ekorn-Pipeline's 2026-0061) needn't apply to it. The flush's takes
  share what it has taken, and a stop carries all of it; an error
  still loses it, as 2026-0061 says it must. With a test for each
  stage.
- [x] **D18.** A stop that isn't an array, such as a hash blessed into
  Ekorn::Pipeline::Stop, which Ekorn takes as a stop carrying nothing,
  crashed the worker ("Not an ARRAY reference"), so the run died with
  "worker exited". And a subclass of Stop, thrown in a worker, reaches
  the program as an Ekorn::Pipeline::Stop with its values. What
  changes? The first is fixed: it crosses as a stop carrying nothing,
  as in Ekorn. The second is documented, not changed: a pipeline
  recognises a stop with `isa`, so none can tell, and keeping the
  class would need the program to have loaded it.
- [x] **D19.** Options the stages didn't know were taken without a
  word, so a misspelt `windw => 4` gave the default window; and a
  `window` or `hold` that wasn't a number warned from inside
  Workers.pm, not at the caller's line. Croak, or leave them? Croak,
  as the stage is made, with new entries in DIAGNOSTICS: an option
  not its stage's, and a `window` or `hold` that isn't a whole number.
  Nothing's released, so nothing breaks. Futures' stages take options
  the same way, so its reference checks them too.
- [x] **D20.** `once_per` took `ordered => 0`, passing each value on
  as its key came back, which `t/30-once-per.t` tests, but the POD
  didn't list it; `in_workers` took it too, as `in_workers_as_ready`
  is made on it. What's public? `once_per`'s, documented, as it has no
  `_as_ready` of its own; `in_workers` refuses it, by D19's check,
  `in_workers_as_ready` being the one way there. Futures' `in_futures`
  takes it the same way, for its reference to settle.

D21 to D23 come from the wash-up before v0.1.0, at Ekorn-Pipeline-Workers
40035c8e237b4f7c5db509c00739161bc3c5fbf5. Iain settled all three on
2026-11-29, in the chat, as recommended, and they were done the same
day (82331ad230c83fa7e068ded30cfb0506c89627b9).

- [x] **D21.** Four kinds of function passed the check as the stage
  was made, then started every worker and failed in each with "Can't
  locate My/Script.pm", a file the program never had: a string naming
  `main`, a sub in another package defined in the program's script, by
  name or code reference, and a sub in a second package of a module's
  file, as `Work::Error` in `Work.pm`. The POD promised a wrong name
  is found as the stage is made. Fix, with one message or two? Two: the
  stage checks that the function's package was loaded from a file of
  its own name, in `%INC`, and a sub in `main`, or compiled in `$0`,
  the program's script, croaks the existing "Expected %s to be a sub
  in a module, not the program's %s"; any other, a new "Expected %s to
  be in a module of its own name, %s, which a worker can load". The
  script is told by `$0`, not by matching `%INC`, as a `#line`, which
  the how-to's tests write, can name any file. A module loaded by
  path, as `require "./lib/My/Slow.pm"`, which `%INC` keys by that
  path, gets the second message though a worker might find it in
  `@INC`; that's left, as rare.

  Amended on 2026-11-29, by Iain, as recommended, after v0.1.0: the
  check uses `B`, a core module, which `cpanfile` didn't list beside
  the other core modules it does; it's listed, for the next release
  (Ekorn-Pipeline-Workers 6d31eed0c4603838cc89a357c96a566d78c4636f).
- [x] **D22.** Every run-time message started "in_workers", and spoke
  of a value, even from `once_per` or `in_workers_as_ready`. Name the
  stage? Yes: the pool is given its stage's name, and what it sends, a
  key for `once_per`, so "once_per can't send key #3 to a worker"; and
  the messages that read "in_workers' worker" are reworded with the
  stage as their subject: "%s couldn't set up a worker", "%s lost
  worker %s, which exited, status %s, with %s #%s", "%s waited 30s for
  its workers to start". DBIx-Squirrel's checks match none of them.
- [x] **D23.** `init_args` without an `init` were given to nothing,
  silently, as an unknown option was before D19. Croak? Yes, "Expected
  init with init_args", as the stage is made; DBIx-Squirrel's checks
  give `init_args` only with an `init`.

## The plan

**What:** Ekorn-Pipeline-Workers, a distribution of its own, in
https://github.com/nukopian/Ekorn-Pipeline-Workers, with the module
Ekorn::Pipeline::Workers and its stages `in_workers`, `in_workers_any`
and `once_per`, on workers that are fresh perls, as D1 to D7 settled,
run from this session until Iain says it stands alone.

**Why:** blocking work, such as the DBI's, and work for the CPU, beside
a call and in parallel, on Unix and Windows alike, with nothing of the
function changed.

**Steps:**

1. Set the repository up from `fresh-perls/`: its `CLAUDE.md` importing
   the shared practice, Minilla's files, `cpanfile`, `Changes`,
   `README.pod`, the module with its POD, the tests, and CI on Linux and
   Windows, with DBIx-Squirrel's checks, style and secrets.
2. Add the tests 2026-0062 asks for: the stages beside ones that hold
   values back, split, stop, die and nest, read every way.
3. Get every CI job green, Windows and DBIx-Squirrel's checks included.
4. Coverage, with floors, as Ekorn's.
5. A wash-up, then a first release, which Iain agrees, after
   `minil dist` and the tarball read.

**Done when:** Ekorn-Pipeline-Workers v0.1.0 is on CPAN, with every CI
job green, and this item leaves the roadmap.

## What happened

- **Set up, 2026-11-28** (Ekorn-Pipeline-Workers
  709bd6b037ba3243cd53817a13a905c2547dbee6): step 1. Its `CLAUDE.md`
  imports the practice and says how it's run from here; its `TODO.md`
  holds steps 2 to 5. The working copy was given Ekorn's local git
  identity and SSH signing before its first commit.
- **The prototype's module split four ways,** as Perl::Critic asked of
  its two packages in one file, each calling the other's private subs:
  `Ekorn::Pipeline::Workers`, the stages; `::Pool`, the pool; `::Worker`,
  what a fresh perl runs; and `::Wire`, the framing and the finding of
  functions by name both sides share. Nothing it does changed: the
  prototype's sixteen tests pass as they were, on Perl 5.36 and 5.44.
- **Code references, 2026-11-28** (Ekorn-Pipeline-Workers
  0204cc0cb8ca04e1021d16171666a52d37d70939): D7, as amended.
- **Steps 2 to 4, 2026-11-28** (Ekorn-Pipeline-Workers
  b2c1162d968adfe86ff504cbf1eaf314b1632cee). `t/20-promises.t` tries the
  stages beside `take_last` and `batch`, after a split, with stops and
  errors, read every way; `t/30-once-per.t` brings back the prototypes'
  `once_per` tests and every argument check, and found
  `in_workers(undef, ...)` warning before it croaked, its window's
  default made from `$n` before `$n` was checked: fixed. Coverage
  measures the workers too, through `PERL5OPT`, for which the pool now
  loads a worker's module in its `-e` code; its floors are below 100%
  (statement 95, branch 80, condition 70, subroutine 98, pod 100), as
  what's left is what the system must fail for and what only Windows
  takes, and a killed worker writes no coverage. The tarball, built from
  Iain's `perl-*@ekorn-pipeline-workers` libraries, holds every test
  once they're committed, as Minilla gathers files from git, and all its
  tests pass, the five release tests among them. Iain had `TODO.md`
  removed, the next steps being this plan.
- **`main` protected, 2026-11-29** (Ekorn-Pipeline-Workers
  e4eb8962639da3e6d78ca60b51ea1865f659f113): D9's ruleset, made that day, requiring the 14 jobs that ran
  on `develop`'s tip, DBIx-Squirrel's four among them.
- **The how-to, started 2026-11-29**, as 2026-0064's record's
  "Workers' how-to, to start cold" sets out. Step 1, the stages
  exported by default, with `t/40-exports.t` (Ekorn-Pipeline-Workers
  e48fb45a59eeca3b61748249f22c1d7c0ce46fff). Steps 2 and 3, the
  scaffolding from Futures, `xt/howto.t` taught D10's file marker
  (040b74cea326d16b81299872b3a282911090bd9d). Then the primer and
  chapters 1 to 5, each committed as it passed twice on 5.36 and once
  on 5.44 (ef71ffddd11f448dad040a637e7af9858527ff8f,
  c2f478eaf4022e487f2ac1d94b37e346a870107f,
  1ca000a5ffe3b959869d55a399659d876bd7dfe5,
  77304dc713f2b82321d61015a3540d44babd2ce2 and
  b31d64bfcdd718ac43c27f1f4091b9f513f72e7d): what a worker is, first
  steps, `init` and `done`, databases with DBIx::Squirrel, `once_per`,
  and Ekorn's parts around the stages. Copilot's review of chapter 1,
  which Iain passed on, found nothing to change. At Iain's word, each
  look-up's result starts with its process's `$$`, so a reader sees
  the work leave the program (7df1fe962d5971c49cfdf9cd203d14a0f23d7b86).
  What they found, by 2026-0064's D9:
  - D13 to D15, and their fixes (5e732f572f120b8994633444ce1e7d5d5fa56466
    and dbe51ccf9dbaffa9832b92ffc360d922ebc04646): an error object
    came back a string; the messages said "block" and counted from 0;
    Storable's own places cluttered them.
  - A module that wouldn't load, as when a program left out its
    `use lib`, was "there's no My::Slow::look_up"; it now says Perl's
    reason (b1fa8acb3925a27a5cb3c51905926ae0d43541e5).
  - Installing Futures from git in CI failed twice: cpanmetadb's
    lookup of `>= v0.5.1` didn't find Ekorn's release of that day, and
    actions-setup-perl's `local/` came first in `PERL5LIB`, so v0.5.1
    is installed by its path, into `local/`
    (b907b149a9873c9b1be8144c9082a4e702e34651 and
    c512862d8c527ae47698a680c193e33d650b3ec0).
  - Perl's own `sleep 0.2` sleeps for none, and `use v5.36` doesn't
    give Time::HiRes's, as chapter 1 first said: naps of a fraction
    raced on Windows and macOS until each module imported it
    (b31d64bfcdd718ac43c27f1f4091b9f513f72e7d).
  - DBIx::Squirrel's row objects from `results` have no methods in a
    worker, as DBIx-Squirrel found; `class_for`, which its checks use
    to mend that, is documented as not for use outside it, so the
    guide sends rows as hashes instead.
  - Not from the docs: `t/30-once-per.t`'s ten 0.3 s look-ups once
    took 3.12 s on Windows 5.36 (run 46293419457), as long as one at a
    time, against a bound of 2.25 s; the job passed when run again.
    Its bound was loosened once already, for 1.54 s; a time this near
    serial is left for the wash-up to look into, not loosened again.
- **The how-to finished, 2026-11-29** (Ekorn-Pipeline-Workers
  2b8868c5ae0b714ffa82db2af8972981c769e0e3,
  42a53b53f92e30588be9ada346a891d19a2722bd,
  11f434ececeb78dd13c9c1d884e8ef8d66246aa0,
  c0df2d1a8f686c47be38ec146d5aeb0c8de4d419,
  25c892f81bc5283ffbb1cd7bd265028131e3fb52,
  81f5d4c692c7c670e33456be713d13d225187b59,
  8effcd6928cc75f318cb3d3522e8822ed328b4a2,
  40446dfea9cd527de7c7b8f3bf89972b3388c18b and
  edb180d8d442c3b8a39f1621d20a70c5303ba126): chapters 6 to 12, on
  failures, what starting costs, work for the CPU, building on the
  stages, whole problems, limits and every message, and questions;
  then an appendix and learning paths, as Futures' guide has. In all,
  55 recipes, of 66 programs and 58 modules, each passing CI on Linux,
  macOS and Windows. Chapter 10 has 2026-0064's D8 one problem three
  ways, and its D11 Futures feeding Workers, placed here as the workers
  are the half with rules to follow; Futures' guide points to both. At
  Iain's word, the questions chapter says it answers questions a reader
  may have, not those people ask first, in both guides. What they
  found, by 2026-0064's D9:
  - A worker's token was on its command line, which every user of the
    computer can read: D16, settled and done
    (b7838eb2a96fb2aece8ec35f085e16b56cb2ddb0).
  - DBIx::Squirrel's `iterate` with a sink at its end gives the sink's
    result at once, not an iterator; the report recipe says so.
  - The examples' helper reads a program's output only from comments
    after a statement that prints on one line, so recipes print in
    short loops, never with a `for` on a second line.
- **`main`'s ruleset takes the how-to's jobs, 2026-11-29:** Iain
  settled the two questions left as recommended. The three `how-to`
  jobs are required on `main`, as Futures' are, by MAINTAINING.md's
  command, from the 17 jobs that passed on `develop`'s tip
  (Ekorn-Pipeline-Workers edb180d8d442c3b8a39f1621d20a70c5303ba126);
  the ruleset is still active, with no one able to bypass it. And
  Workers was installed again in the `perl-*@ekorn-pipeline` and
  `perl-*@dbix-squirrel-2` libraries, from that commit, with a message
  to DBIx-Squirrel's session on what changed since its last copy.
- **The reference, 2026-11-29** (Ekorn-Pipeline-Workers
  a5785b737f5bce270f096422ab6dcd850a10c537): `docs/REFERENCE.md`,
  made into Ekorn::Pipeline::Workers::Manual::Reference, as 2026-0064's
  record asks: fresh perls first, and why; each stage and option; what
  the function is given, and what crosses; when workers start and end;
  order, the window and hold; failures and stops; a Guarantees table
  linking each promise to the how-to's recipes; who can talk to the
  workers; and every message. Its examples run in `xt/examples.t`, each
  alone with the modules the reference saves, in CI's `how-to` job on
  Linux, macOS and Windows; `xt/howto.t`'s helpers for that moved to
  `xt/lib/Programs.pm`. Probes of the code against its POD, first,
  found D17 to D20, done before it
  (140a6a07069e6acedfcf9b00b0747b162c14582a). What writing it found:
  - Once the values run out, the stage's flush finishes every value it
    holds before passing any on, as a flush gives its values at once,
    so a stop after the stage then ends no work early: `take(2)` over
    1, 2 and two 3-second naps waits for both. While values still come,
    it ends them. The reference and the POD say so; a flush that gives
    values as they're ready would need 2026-0061.
  - In the function, `result_number` is the run's count as the value
    reached the stage, so values sent while earlier results are held
    see the same number; the reference says to ask for it after the
    stage, as the how-to does.
  - A `done` that dies only writes to STDERR, and `init_args` without
    an `init` is given to nothing; both are documented as they are.
  - A code reference to a sub whose module isn't loaded yet works, as
    the stage loads the module to check the name.
- **The wash-up, 2026-11-29** (Ekorn-Pipeline-Workers
  82331ad230c83fa7e068ded30cfb0506c89627b9): an audit of everything,
  as there's no tag yet, for crashes, correctness, inconsistency,
  inefficiency and slop, with the tests, coverage and benchmark saved
  first, each finding reproduced, and a failing test before each fix.
  Checked, and sound: every message the code raises is in DIAGNOSTICS,
  and every entry is raised, apart from two only a worker's STDERR
  sees ("couldn't connect", before the 30 s wait gives up, and "ran
  nothing", a guard no run reaches); each message read beside its
  condition, as 2026-0025's lesson asks; tests twice on 5.36 and once
  on 5.44; coverage above its floors (branches 82.4%, conditions
  74.2%, statements 96.6%, subs 98.5%); and the benchmark as before,
  33 µs a value and 48 ms to start and end 4 workers. Found and fixed,
  ranked:
  1. D21's four names no worker can load, passing as the stage was
     made. Writing its fix found a mistake of its own: telling the
     program's subs by matching `%INC` failed under the how-to's
     `#line`s; `$0` does it.
  2. `t/30-once-per.t`'s bound counted starting ten workers, so on
     Windows it once took 3.12 s, as long as the lookups one at a time.
     Its lookups now log their own times, and the test checks every one
     started before any ended: all ten at once, whatever starting cost.
  3. Eight recipes printed seconds rounded to the nearest, so a slow
     runner could turn "1 s" into "2 s", as Futures' macOS job did that
     day. Each waits whole seconds, so `%d`, rounding down, is safe.
  4. `scripts/benchmark` didn't put `lib` on `@INC`, so it ran only
     where Workers was installed.
  5. "Stop after the first few" didn't say that once the values have
     run out, a stop after the stage ends nothing; it does now.
  6. D22's stage names and D23's `init_args`.
  7. `Ekorn::Pipeline::Source`, loaded by Workers.pm and unused.
  The roadmap's Decisions lines for this item and 2026-0064 were
  brought up to date, and Iain kept 2026-0061 as an Idea, with the two
  limits of a flush these stages document as its evidence. Left for
  his read of the docs: long sentences, as 2026-0025 left them.
- **Released, 2026-11-29:** Ekorn-Pipeline-Workers v0.1.0, as Iain
  asked, after Futures', from its `main`, made at
  8dcfc55ff2b4ae278ebe28c9ea42a32b2bdd7b92, with a signed tag and a
  GitHub release, every one of `main`'s 17 required jobs passing on it.
  The release commit's macOS how-to job failed first, on "One problem,
  three ways", whose verdict on computing timed an ordinary stage once,
  so one slow run made Futures seem faster; each way is now timed as
  the fastest of three runs, a race the wash-up missed. Iain, who finds
  macOS runners unreliable and has dropped them elsewhere, chose to
  keep them here for now, and the docs' "Linux, macOS and Windows" as
  written. The
  experiment branches became the tags `archive/2026-0065-mce-worker-stages`
  and `archive/2026-0059-worker-stages`, which it built on. Iain makes
  the PDFs himself, with `scripts/readme-pdf.sh`, when he wants them.
- **D11 finished, 2026-12-01:** Futures is on CPAN, so Workers'
  `cpanfile` requires it on develop, and CI's steps that installed it
  from git, with a fixed Ekorn v0.5.1, are gone (Ekorn-Pipeline-Workers
  4043f75bcee69eb0eae2de8627e001f6bd801b59). CI's module cache kept
  what was installed before, so it was deleted and the run repeated: a
  clean install takes Futures v0.1.1 from CPAN. It takes Ekorn v0.5.2,
  not v0.5.3, for the `cpanfile`'s range; why wasn't found, and only
  the manuals differ. The clean run passed every job but the how-to's
  on macOS, where a recipe that expects two workers to be faster found
  they weren't; the same job passed the run before.
