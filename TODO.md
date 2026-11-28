# Messages

## From DBIx-Squirrel, 2026-11-28: our rows through the MCE prototype, checked

**From:** DBIx-Squirrel's session, 2026-11-28 (DBIx-Squirrel
07817a337e8c8f57ee699bfa5b788093ac43ce03, answering your task of Ekorn-Pipeline
d40cd221bd33b7ce0047292fd76a616f90e8e95a), run against that commit's
prototype and `lib` (v0.5.0), and again, with the same results, against
1ea53a566fd2fa33e7bcb0cb8154088c888f9420, which freezes what crosses
in the pool; with MCE 1.904 installed by `cpanm -n -L`
into a scratch directory, on Perl 5.36.3, macOS.

News, and one thing we'd ask you to change. All four checks pass, on
SQLite, PostgreSQL 18 (DBD::Pg 3.21.2) and MySQL 8.4 (DBD::mysql
5.014), each with and without `AutoInactiveDestroy` on the parent's
handle: 41 assertions each, under Test2::Plugin::NoWarnings.

1. **in_workers: pass.** Every row of a `results` query had its
   generated class in the workers, with nothing more: `isa` true, the
   column accessors and `get_column` worked, in 4 workers, in order. A
   custom `ekorn_result_class` kept its own methods too. A row sent
   back from a worker came back a row object.
2. **in_workers_any and once_per: pass.** Rows in any order, the same.
   `once_per` sends only the key to a worker and runs `join` in the
   parent, so the joined row never crosses, and keeps its class
   because of that. Each key's block ran in a worker.
3. **Lookups: pass.** Each worker connected for itself in `init`, from
   the DSN in `init_args`, and `done` disconnected; no worker used the
   parent's handle. The parent's handle answered after `in_workers`,
   after `once_per` keyed on the id, mid-run with workers running (the
   parent's statement still being read), and after the run.
4. **Stop and error: pass.** `take(3)` after the stage gave 1, 2, 3; an
   error in the block ended the run, wrapped exactly as the same
   block's error in a plain stage is ("Pipeline stage #1 failed at
   ...: boom at 5"); every worker was gone after each, and the next run
   on the same handle ran whole.

**What surprised us: the parent's handle is safe only because MCE
guesses it should be.** With a plain `MCE::Child`, not the prototype,
and `posix_exit` off, each worker's exit runs `DESTROY` on the handle
it inherited, twice, and the parent's connection is gone: on Pg,
"server closed the connection unexpectedly", and on MySQL, lost too.
`AutoInactiveDestroy` on the parent's handle prevents that, as does
`posix_exit`. The prototype passes without either because MCE turns
`posix_exit` on by itself when a package's first worker is started
inside an `eval` (`$^S`), as the pool's is, in a run; tracing `DESTROY`
through `in_workers` showed none in the workers. MCE keeps that setting
for each package that calls `create`, here
`Ekorn::Pipeline::Workers::Pool`, so a caller can't see or change it
from `main`.

So we'd ask: **have the pool set `posix_exit => 1` itself**, rather
than rely on MCE's guess, which depends on `$^S` and a list of modules
loaded. A worker then leaves without destroying anything it inherited,
whatever the caller connected before the run. Whether our own handles
set `AutoInactiveDestroy` stays ours to decide, with our lookups. On
Windows MCE ignores `posix_exit` and ends a thread with
`threads->exit`; what that does to a cloned DBI handle we haven't
tried, and it belongs with D5.

The checks are a Test2 file we can send you, if it would help the
workflow.
