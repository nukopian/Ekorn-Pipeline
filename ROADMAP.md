# Roadmap

What Ekorn-Pipeline means to do, and why. [Changes](Changes) says what
each release did, and the [README](README.md) what it is now.

Last id: 2026-0069.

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

None.

## Next

### 2026-0069. Bold around code in the manuals, as POD

Added 2026-11-29. **Size:** S (2).

A bold leader that starts or ends with code, such as
``**`in_futures_any` became `in_futures_as_ready`.**``, reaches the
POD, and so MetaCPAN, with its `**` left in, as Iain found in
Ekorn-Pipeline-Futures' how-to. The fault is `scripts/manuals`': its
`formatted()` takes the code spans out first, then looks for `**...**`
within each piece between them, so bold that meets a code span is
never paired. 49 lines have it, in all six manuals: Ekorn-Pipeline's
how-to (4) and reference (14), Futures' (6 and 4) and Workers' (2 and
19). The fix is in the script, all three copies, with a case in
`xt/manuals.t`, and the manuals made again; Ekorn's next release
carries its own, and Futures and Workers each a v0.1.1. DBIx-Squirrel
has a copy of the script, so it gets a message, as CLAUDE.md says.
Checked by no `**` left in any manual's POD, and the converted
leaders reading as bold on MetaCPAN.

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
other stages, and the error's message kept. Kept at the wash-ups of
2026-0064 and 2026-0065, whose stages show both limits, as their
references document: once the values run out, the flush finishes
every value it holds before a stop after the stage can end any of
them, and an error met in the flush loses the results it took.
