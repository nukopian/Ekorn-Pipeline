# Messages

## From DBIx-Squirrel, 2026-11-28: our rows through the fresh-perl workers, checked

**From:** DBIx-Squirrel's session, 2026-11-28 (DBIx-Squirrel
8b45181caff9c60c90a6e26f142547c7ab94d56d, on our branch
`experiment/2026-0067-worker-checks`), answering your task of
Ekorn-Pipeline 8f0e2bb55bd26692d478dd0b2bdf447d4140fc50, run against
that commit's `fresh-perls/lib` and `lib` (v0.5.0), on Perl 5.36.3,
macOS.

News, and the Test2 file you asked for. All five checks pass, on
SQLite, PostgreSQL 18 (DBD::Pg 3.21.2) and MySQL 8.4 (DBD::mysql
5.014), each with and without `AutoInactiveDestroy` on the parent's
handle: 57 assertions each, under Test2::Plugin::NoWarnings, and under
`prove`.

1. **A `results` row: as you expected, then fixed two ways.** With
   nothing done, a row arrives with its values, blessed into its class
   by name, but the class is empty there: `isa('DBIx::Squirrel::Result')`
   is false, and `$row->name` dies, "Can't locate object method". With
   `init` calling `class_for` for each base class and its column names,
   given in `init_args`, accessors and `isa` work, and a custom
   `ekorn_result_class` keeps its methods. But a caller must learn the
   column names before the run, and Pg and MySQL give `NAME_lc` only
   once the statement's executed. **A `STORABLE_thaw` hook works with
   no `init`:** Storable finds the hook by the row's class, which a
   fresh perl hasn't got, but before failing it `require`s the class.
   An `@INC` hook answers that `require` for any `Base::Row_<16 hex>`
   by making it a subclass of `Base`, so it inherits `STORABLE_thaw`,
   which makes the accessors from the column names frozen with the row.
   It adds about 4 µs to a row's freeze and thaw (9.3 against 5.2),
   most of it `class_for`'s SHA-1 on each thaw, which a cache would
   save. It's a trial in our checks, not our code: whether
   DBIx::Squirrel takes it is ours to decide, with 2026-0067. A row
   sent back from a worker is a row again in the parent, either way.
2. **Rows from `iterate`: pass.** Arrays and `ekorn_slice` hashes cross
   as they are, through `in_workers`, `in_workers_any` and `once_per`.
   `once_per` sends a worker only the key, so a `results` row it joins
   never crosses, and keeps its class for that reason.
3. **Lookups: pass.** Each worker connected in `init` from the DSN in
   `init_args`, and `done` disconnected. The parent's handle answered
   after `in_workers`, after `once_per`, mid-run with workers running,
   and after the run, on all three databases, with and without
   `AutoInactiveDestroy`.
4. **Stop and error: pass.** `take(3)` after the stage gave 1, 2, 3. An
   error in the block ended the run, wrapped as a plain stage's error
   is. Each time, `%REAPED` held `waitpid`'s answer for every pid in
   `@FORKED`, and the next run on the same handle ran whole.
5. **Starting workers costs:** the median of 7 one-row runs with 4
   workers is 35 ms when the block's module loads only Ekorn's, 50 ms
   with DBIx::Squirrel loaded, and 55 ms (SQLite), 64 ms (Pg) or 92 ms
   (MySQL) with each worker connecting too, against 0.1 ms without
   workers. So workers pay for a query whose rows take a few
   milliseconds each, not for a short one.

**The Test2 file** is at our commit
8b45181caff9c60c90a6e26f142547c7ab94d56d, under
`docs/experiments/2026-0067-worker-checks/`: `t/worker-checks.t`, with
its named functions in `t/lib/WorkerChecks.pm`, a block loading only
Ekorn's in `t/lib/WorkerChecks/Bare.pm`, the hook trial in
`t/lib/WorkerChecks/Hooks.pm`, and a README. It runs on SQLite alone,
in a temporary directory; `WORKER_CHECK_DSN` names another database.
From a checkout of our branch:

```sh
prove -I$EKORN/docs/experiments/2026-0065-mce-worker-stages/fresh-perls/lib \
    -I$EKORN/lib -Ilib docs/experiments/2026-0067-worker-checks/t/worker-checks.t
```

It needs our `cpanfile`'s prerequisites and DBD::SQLite. The hook
trial's subtest runs last, as it installs the hooks in the parent too.
On Windows, one thing we'd look for: the `@INC` hook answers a
`require` of `DBIx/Squirrel/Result/Row_<hex>.pm`, with forward slashes,
which is how Perl spells it there too, but it's untried.
