# Planned work

## The references for Workers and Futures, next

**From:** Ekorn-Pipeline's session, 2026-11-29 (Ekorn-Pipeline
745d8c93bdbe38888dc484875613c3a19fb699cc; Ekorn-Pipeline-Workers
edb180d8d442c3b8a39f1621d20a70c5303ba126; Ekorn-Pipeline-Futures
329eb30385c0d37c603dede4f22b75451a3ab2ab)

**Waiting on:** nothing

**What:** a `docs/REFERENCE.md` for each of Ekorn-Pipeline-Workers and
Ekorn-Pipeline-Futures, made into a manual by its `scripts/manuals`,
with its examples tested. Workers' is done (Ekorn-Pipeline-Workers
a5785b737f5bce270f096422ab6dcd850a10c537), so Futures' is next, once
review comments on its how-to, if any, are folded in. Workers'
`docs/REFERENCE.md` and `xt/examples.t`, with `xt/lib/Programs.pm`,
are the nearest model: Futures' examples need no module files, so its
`xt/examples.t` may be simpler, and run as Ekorn's does. This is the next step
of "The documentation of Ekorn-Pipeline-Futures and
Ekorn-Pipeline-Workers", at the end of
[2026-0064's record](docs/changes/2026-0064-future-stages.md): read its
"What to keep", "Three corrections" and "Where it stands" first. That
section is the task; this only points to it, and adds what the
how-tos settled.

**What each reference holds:** the behavioural contract, where the
how-to is task by task. Exact signatures and every option; argument
checks; when workers start and end, or what's awaited; ordering;
what's held, the window and `hold`; failures, stops and what a stop
after the stage ends or cancels; the flush's limit (2026-0061);
diagnostics; edge cases. And, by the record's "What to keep":

- **Workers':** "Fresh perls, never clones" first, and why (2026-0065's
  D7); a Guarantees section; the token in the environment (D16); what
  crosses by Storable, error objects included (D13).
- **Futures':** a Guarantees section; "Not inside a running loop" as a
  visible warning (2026-0064's D2); the three corrections, no rate
  limit, `_as_ready` isn't `needs_any`, moving work to a worker isn't
  free.
- **Both:** each guarantee links to the how-to recipe that proves it;
  the appendices' "What the recipes prove" tables are the map. The
  POD wins where the two differ (Ekorn's CLAUDE.md), so read the POD
  first and fix it, not the reference, where it's wrong.

**How, as the how-tos were done:** Ekorn's `docs/REFERENCE.md` is the
model, `## Contents` to `## Diagnostics`. Add `'REFERENCE.md'` to
`%MANUAL` in each `scripts/manuals` (only `%MANUAL`, `%ELSEWHERE` and
`$FOOTER` are a copy's own). Its examples are tested by Ekorn's
`xt/examples.t`, copied, run as one program against their comments, as
Ekorn's reference's are; a Workers example needing a module file uses
`xt/howto.t`'s `<!-- file: ... -->` marker, which `xt/examples.t` would
need teaching, or is marked `<!-- not run -->` and covered by a recipe.
The stopwords comment starts with `roadmap`. A section committed as it
passes, twice on 5.36 and once on 5.44, CI watched, and findings into
the item's record (2026-0065 or 2026-0064) under What happened.

**From Workers' reference, for Futures':** probes of Workers' code
against its POD found four things, 2026-0065's D17 to D20, so probe
Futures' the same way first. Its stages may share three: check whether a stop met in its flush keeps
the results the flush took before it (D17), whether it takes options
it doesn't know without a word (D19), and whether `ordered`, which
`in_futures` takes but its POD doesn't list, is public (D20). And
whether its flush, too, finishes everything it holds before passing
any on, so a stop after the stage ends nothing early once the values
run out, as Workers' does (2026-0065's What happened).

**Lessons from the how-tos to keep:**

- Claim no more than a recipe or the code shows; Iain twice caught
  overstatement ("the questions people ask first"). A sentence a
  reader could act on wrongly is checked with a one-line run first.
- Perl's own `sleep` takes whole seconds; fractional naps need
  `use Time::HiRes qw(sleep)`.
- `xt/lib/Examples.pm` reads output comments only after a statement
  that prints on one line; a `say ... for ...` split over two lines
  loses them.
- Timings print as verdicts, or whole seconds rounded down: Windows
  starts four workers in up to half a second.
- Check every scan by its own exit status, never through `tail`.

**Why:** the how-tos say how to use the stages; what they promise, in
one place, is what someone weighs before adopting a concurrency
module, and what the READMEs' decision tree, after, will point to.

**Files:** in each of `../Ekorn-Pipeline-Workers` and
`../Ekorn-Pipeline-Futures`: `docs/REFERENCE.md`, `scripts/manuals`,
`lib/Ekorn/Pipeline/*/Manual/Reference.pod` (generated), `xt/examples.t`
and its helper, the module's POD where it's wrong, `Changes`, and
`docs/MAINTAINING.md`'s note on the manuals.

**Check it's done:** both references written, made into manuals, their
examples run by `xt/` in CI on Linux, macOS and Windows, the spelling
test passing; 2026-0064's "Where it stands" brought up to date; and
this task removed, with the file if it's the last, in the commit that
finishes the second reference. Then the READMEs' decision tree, and
the PDFs, which Iain asks for when he's ready to read them.
