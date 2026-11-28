# 2026-0065. Stages that run each value in an MCE worker

**Status:** open

**Decisions:** D1 open: when the workers start. D2 open: setting up
each worker, with arguments from the parent. D3 open: whether workers
outlive a run. D4 open: database handles in workers. D5 open: proving
it on Windows. D6 open: where it lives, and what it's called.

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
cb5f8adb21f836c0946a8b81fa7f1c37fe694985, under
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

## Decisions

- [ ] **D1.** When do the workers start: when the pipeline is made,
  when a run starts, or at its first value? Recommended: at a run's
  first value, as 2026-0059's prototype forks them, so a run with no
  values starts none, and anything the run makes as it starts, such as
  DBIx-Squirrel's row classes, is in the workers already.
- [ ] **D2.** How is each worker set up, and torn down? Recommended: an
  `init` option, a code reference run once in each worker as it
  starts, given arguments the parent passes (an `init_args` option, or
  the run's context), and a `done` run as it leaves; a failed `init`
  is the run's error, naming the worker, not a value's. MCE's
  `user_begin` and `user_end`, with `user_args`, may be how; the
  prototype is to confirm it. `once_per` takes them too, as it shares
  the pool. 2026-0059 asked the same on 2026-11-28, for a database
  handle that mustn't cross to a worker.
- [ ] **D3.** Do workers outlive a run? Recommended: no, a pool for each
  run, ended by the stage's end, as the prototype has it. Workers kept
  between runs would be faster to start, but would carry one run's
  state, such as row classes for other columns, into the next; that's
  for a later item, with D2's `init` as its answer, if a measurement
  shows the need.
- [ ] **D4.** What do the docs say of database handles? Recommended: a
  worker connects for itself, in `init`, from a DSN and options, and
  never uses a handle from the parent; on Unix, a forked worker that
  destroys an inherited handle can close the parent's connection, so
  the parent's handle wants `AutoInactiveDestroy`, which is the
  caller's, or DBIx-Squirrel's, to set; on Windows, the DBI refuses a
  handle in another thread. The stages know nothing of the DBI.
- [ ] **D5.** How is it shown to work on Windows? Recommended: as
  2026-0064 was, by a workflow on its experiment branch running its
  tests on Linux and on Windows, with Strawberry Perl, on Perl 5.36 and
  5.42, before anything else is designed on MCE. How MCE starts
  workers there, and what crosses, is what the prototype finds.
- [ ] **D6.** Where does it live, and what's it called? Recommended: as
  2026-0064's D6, its own repository and distribution,
  Ekorn-Pipeline-Workers, with the module Ekorn::Pipeline::Workers and
  the stages `in_workers`, `in_workers_any` and `once_per`, requiring
  Ekorn::Pipeline `>= v0.5.0, < v0.6.0` and MCE. A new repository is
  Iain's to make.
