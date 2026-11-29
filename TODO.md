# Planned work

## Workers' how-to, next

**From:** Ekorn-Pipeline's session, 2026-11-29 (Ekorn-Pipeline
92f414d3a5ffe52dc5b8d883b74ffa5035f8d35c, v0.5.1)

**Waiting on:** nothing

**What:** write Ekorn-Pipeline-Workers' how-to, as Iain decided on
2026-11-29, before either reference. The steps, to start cold, are
"Workers' how-to, to start cold" in the section "The documentation of
Ekorn-Pipeline-Futures and Ekorn-Pipeline-Workers" at the end of
[2026-0064's record](docs/changes/2026-0064-future-stages.md), with
what to keep, the three corrections, and what's settled for both. That
section is the task; this only points to it. Those steps name Workers
at 915c1f298ebb9e81962e2287a41d25f5f4b1d680; it's since at
62b7e3b53832db88135b335f61c6d1f5e4a77d63, with DBIx-Squirrel's checks
repinned and two timing bounds loosened, which change nothing the
steps rely on.

**Why:** `TODO.md` went for v0.5.1's release, as it mustn't reach
`main`, and a session starts by reading it.

**First:** if review comments on Futures' how-to have come back, fold
them in before starting, re-running the recipes they touch.

**Stopwords:** the how-to's `<!-- stopwords: ... -->` comment, which
`scripts/manuals` makes the POD's `=for stopwords`, starts with
`roadmap`, as Futures' does since Ekorn-Pipeline-Futures
8431c3c9bea3ea2ecced4ec33412f2ff7f520ac5: Minilla's spelling test reads
only that line, and stopped twice on "roadmap" in Futures' how-to.

**Files:** in `../Ekorn-Pipeline-Workers`, as the record's steps say.

**Check it's done:** the record's steps 1 to 5 done, each chapter
committed as it passes, and this task removed, with that section's
"Where it stands" brought up to date, in the commit finishing Workers'
how-to.
