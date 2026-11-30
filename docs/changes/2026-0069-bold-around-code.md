# 2026-0069. Bold around code in the manuals, as POD

**Status:** shipped in v0.5.3, and in Ekorn-Pipeline-Futures and
Ekorn-Pipeline-Workers v0.1.1

**Decisions:** None.

**Origin:** roadmap, added 2026-11-29, from Ekorn-Pipeline-Futures'
how-to, as Iain read it on MetaCPAN

**Started:** 2026-11-30

**Finished:** 2026-11-30

## Background

`scripts/manuals`' `formatted()` took the code spans out of a paragraph
first, then looked for `**...**` within each piece between them, so bold
that met a code span was never paired, and its `**` was left in the POD.
The roadmap counted 49 lines, in all six manuals: Ekorn-Pipeline's
how-to (4) and reference (14), Ekorn-Pipeline-Futures' (6 and 4) and
Ekorn-Pipeline-Workers' (2 and 19).

## The plan

**What:** the fix in the script, all three copies, with a case in
`xt/manuals.t`, and the manuals made again; Ekorn's next release
carries its own, and Futures and Workers each a v0.1.1. DBIx-Squirrel
has a copy of the script, so it gets a message, as CLAUDE.md says.

**Why:** a reader on MetaCPAN sees the asterisks.

**Steps:**

1. The script, `xt/manuals.t`, the manuals and `Changes`, in each of
   the three.
2. DBIx-Squirrel told.
3. The releases, which Iain agrees.

**Done when:** no `**` is left in any manual's POD, and the converted
leaders read as bold on MetaCPAN.

## What happened

- **Step 1, 2026-11-30:** `formatted()` holds each code span back, as a
  placeholder, while the rest is converted, then puts it back. No `**`
  is left in any of the six manuals, and only the lines with the fault
  changed. Futures' is 2bd5e042d5f47746fdc2e7770b1d12600e995719 and
  Workers' 06c6a96e50e725698e2e7aca604029cd06b89e5f. Pod::Simple, on
  5.36 and 5.44, makes bold code of `B<C<< holds => 1 >>>` as of the
  rest.
- **More than the plan knew:** in Futures' and Workers' references, the
  `**` after one bold code span paired with the `**` before the next,
  so that the text between them was bold, and neither span was.
- **The test is wider than a case:** besides bold and italics around
  code, `xt/manuals.t` now fails if any manual has a `**` left outside
  code. Both fail with the script as it was.
- **Step 2:** a task, rather than the message the plan said:
  DBIx-Squirrel's two manuals have the fault too (27 lines), and a fix
  to code both have goes to it as a task, by CLAUDE.md.
  Its session took the fix the same day (DBIx-Squirrel
  d2940281411d1150c9feef01a459c9b616692e35).
- **Step 3, 2026-11-30:** Ekorn-Pipeline v0.5.3, and
  Ekorn-Pipeline-Futures and Ekorn-Pipeline-Workers v0.1.1, tagged and
  uploaded, every check passing on each commit and each tarball's tests
  from its tag. Ekorn's and Futures' four manuals, fetched from
  MetaCPAN's API, have their bold code and no stray `**`. MetaCPAN's API
  didn't have Workers v0.1.1 when this was written, though CPAN's index
  did; its tarball on CPAN, rendered with Pod::Simple, has the 2 and 19
  leaders the roadmap counted, and no stray `**`, and Iain saw Workers
  on MetaCPAN.
- **The default branch:** Futures' and Workers' on GitHub was
  `develop`, so Minilla pointed the README's CI badge at it. Iain had it
  moved to `main`, as Ekorn's is, with each `MAINTAINING.md` corrected.
- **Outcome:** Done when is met: no `**` is left in any manual's POD,
  and the leaders read as bold.
