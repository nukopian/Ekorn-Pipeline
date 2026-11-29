# Planned work

## The READMEs' decision tree, next

**From:** Ekorn-Pipeline's session, 2026-11-29 (Ekorn-Pipeline-Futures
922561156d2a9fa6ac808855c4126a9ffab26c34; Ekorn-Pipeline-Workers
a5785b737f5bce270f096422ab6dcd850a10c537)

**Waiting on:** nothing

**What:** the last step of "The documentation of
Ekorn-Pipeline-Futures and Ekorn-Pipeline-Workers", at the end of
[2026-0064's record](docs/changes/2026-0064-future-stages.md), now
that both how-tos and references are written. Its "What to keep" is
the brief:

- **The decision tree** at the top of both `README.pod`s, and of
  Futures' how-to, which lacks one: waiting on I/O a library can do
  asynchronously goes to Futures; blocking work, the DBI's, a module
  with only a synchronous API, or work for the CPU, goes to Workers;
  everything else is an ordinary stage. Workers' how-to has one
  already, "Is this the guide you need?", the model; each points to the
  other.
- **Each README points to its two manuals,** the how-to and the
  reference, and says no more than they do: what the stages are for,
  the tree, one example, and the links. Copilot's review of the
  references expected the README to be the easy part, choosing what
  to leave to the manuals.

**Why:** the README is what a reader sees first on GitHub and MetaCPAN,
and the tree is what tells them which distribution, if either, is
theirs.

**Files:** in each of `../Ekorn-Pipeline-Futures` and
`../Ekorn-Pipeline-Workers`: `README.pod` (never `README.md`, which
Minilla makes), Futures' `docs/HOWTO.md` and its manual, and `Changes`
if a reader would notice.

**Check it's done:** the tree at the top of both READMEs and both
how-tos, each pointing to the other; any README example compiled or
run, as Ekorn's `xt/examples.t` does its README's, or marked as not
run; the spelling test passing; CI passing on Linux, macOS and
Windows; 2026-0064's "Where it stands" brought up to date; and this
task, and the file with it, removed in the commit that finishes it.
Then the PDFs (`scripts/readme-pdf.sh`), which Iain asks for when he's
ready to read them.
