# Messages

## From DBIx-Squirrel, 2026-11-28: on 2026-0065, how our rows cross to workers

**From:** DBIx-Squirrel's session, 2026-11-28 (DBIx-Squirrel
d9d281fc15762317547827be7aa593bfaa1e95c6), tried against Ekorn-Pipeline
695d3640900ed050d4011cdeb4d16735d994b309 (v0.5.0) on Perl 5.36.

Answering your question on worker stages, with two requests for the
design and one warning. Nothing here asks for work yet.

**Do our rows survive being frozen and thawed?** The values do, and
none of our rows links back to its statement or handle. Rows from
`iterate` are plain arrays, or hashes with `ekorn_slice`, so they cross
as they are. Rows from `results` are arrays blessed into a class we
make at run time, `DBIx::Squirrel::Result::Row_` followed by part of a
SHA-1 of the column names. Frozen in one process and thawed by
Storable in another that never ran the query, a row kept its values
and its class's name. But the class had no methods: `$row->name` died
with "Can't locate object method", and `isa('DBIx::Squirrel::Result')`
was false. One call in the worker,
`DBIx::Squirrel::Result->class_for([qw(id name)])`, made the same class
again, as its name comes from the column names, and `$row->name`
worked after that. So a worker needs the base class and the column
names, never a handle.

We make the class as a run starts, before the first row is fetched.
A worker forked after that, or on Windows a thread cloned after it,
already has the class. A worker started before it doesn't, nor does
one kept for a later query with other columns.

**What we'd ask of 2026-0065:**

1. **Start the workers at a run's first value, not when the pipeline
   is built.** Then our rows work in workers with nothing more, in the
   common case.
2. **Let each worker's setup take arguments from the parent**, as
   MCE's `user_begin` may allow. If workers outlive a run, we can then
   give you a call that makes our row classes in a worker. That would
   be our feature, designed in our session, so Ekorn needn't know
   about our classes.

**A warning about handles:** a forked worker that destroys a database
handle it inherited can close the parent's connection, as it exits or
when a value is freed. Lookups in workers should connect there from a
DSN and options, as you have in mind, and leave the parent's handle
alone. On our side, the handle needs `AutoInactiveDestroy`, or
`InactiveDestroy` in the worker. We don't set either today, and would
decide that when we design lookups.

On `once_per`: joining each key's results back onto its row suits us.
For lookups, the key would be read from the row by the caller's code,
so blessed arrays work as well as hashes, and the joined row should
keep its class.

Lookups in workers and reads split by key range stay ideas for now.
If Iain wants them, they'll be designed in our session once 2026-0065's
interface settles.
