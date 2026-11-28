# 2026-0063. The README, for readers who know transducers or streams

**Status:** shipped, unreleased

**Decisions:** D1 settled: a short README section, not the pitch.
D2 settled: DBIx-Squirrel told by a message, its README its own call.

**Origin:** roadmap, added 2026-11-28, from a question in the chat:
are the two packages examples of functional programming?

**Started:** 2026-11-28, in 33dd4c28123b30cd7849e2e24a5cd78b6fa1ae0c

**Finished:** 2026-11-28

## Background

Asked whether Ekorn-Pipeline and DBIx-Squirrel are examples of
functional technique, the answer was that they foster it more than
they are it. Higher-order functions are the whole design; the README
already names its stages' shapes filter, map and flatMap; and stages
apart from their source are the idea of Clojure's transducers. But a
stage may have side effects, a stop is thrown with `die` rather than
returned as a marked value, and nothing is immutable.

A reader who knows transducers, Java's streams or Rust's iterators
would take in the design in a sentence, if the README gave it, and
should hear early what differs from what they know.

## Decisions

- [x] **D1.** Where, and how much? A section of a few sentences in the
  README, after When to use something else and before Where it came
  from, saying what's the same and the three things that differ. Not
  in the opening, whose case is the problem it solves, for any Perl
  programmer, whatever their view of functional programming; and not
  in the manuals, which teach the package rather than place it.
  Settled on 2026-11-28, as recommended.
- [x] **D2.** And DBIx-Squirrel? A message saying the section is
  there, in case its README wants a line linking to it; what it does
  is its own session's call. Settled on 2026-11-28, as recommended.

## The plan

**What:** a section in `README.pod`, "If you know transducers or
streams", after When to use something else; `README.md` generated
again; a line in `Changes`; a message to DBIx-Squirrel.

**Why:** readers who know the idea from elsewhere get the design in a
sentence, and learn early the three places Ekorn differs.

**Steps:**

1. Write the section: the transducer idea, one value at a time and
   stopping early, as streams and iterators do; then side effects
   allowed, a stop thrown, and no parallel mode or sorting stage.
2. Run `minil build`, check the badge's branch, and run `yath test -L`.
3. Add the line to `Changes` under Unreleased, naming the item.
4. Send DBIx-Squirrel the message, on its `develop`.

**Done when:** the section is in `README.pod` and `README.md`, `xt/`
passes, and DBIx-Squirrel's `TODO.md` has the message.

## What happened

- **Outcome:** each part of Done when is met. The section is in
  `README.pod` and `README.md`, two paragraphs: what's the same, and
  the three things that differ. `yath test -L` passes, `xt/` with it.
  DBIx-Squirrel's `TODO.md` has the message.
- **Changes from the plan:** none.
- **A point checked as it was written:** `Stop` throws, through
  `Ekorn::Pipeline::Stop->throw`, with `die`, so a sub a stage calls
  can stop the run, as the section says.
