# Planned work

## Futures: warn that `local $_` in an awaiting block aborts the process

**From:** Ekorn-Pipeline's session, 2026-11-30 (a follow-up to
2026-0064, shipped as Ekorn-Pipeline-Futures v0.1.0)

**Waiting on:** nothing.

**What:** three changes to Ekorn-Pipeline-Futures, for a v0.1.1:

1. **Docs.** Say that a block mustn't `local` `$_`, or any other package
   variable, if it awaits something that isn't ready yet. Put this in
   `docs/REFERENCE.md`'s "What a block sees" (then run
   `scripts/manuals`), and in the POD's "RULES FOR A BLOCK" in
   `lib/Ekorn/Pipeline/Futures.pm`, whose first rule now names only the
   run's context, not `$_`. The advice stays as the Reference gives it:
   take the value from the block's argument.
2. **How-to.** In `docs/HOWTO.md`'s "Name the value, rather than
   reading `$_` after waiting", under "What can go wrong", after the
   "found Cream" example and before the paragraph on
   `result_original`: a second mistake, keeping `$_` with
   `local $_ = $_;` at the block's start. It doesn't give a wrong
   value: it stops the whole program at its first real `await`,
   before any result, with a panic that `try` can't catch. Give the
   example `<!-- not run -->`, as it aborts, and say the fix is the
   one above: name the value in the signature, or copy it to a `my`.
   Then run `scripts/manuals`.
3. **Test.** Run such a block in a child process, and check that it
   still dies with Future::AsyncAwait's panic and doesn't return
   normally. If a later Future::AsyncAwait supports it, the test fails
   and the docs can be changed.

**Why:** found on 2026-11-30, with Future::AsyncAwait 0.71 on 5.36.3.
After an `await`, a block's `$_` is whatever value the stage is
handling when it resumes. That's believable but wrong, and the
Reference already says so. A user who tries to keep it with
`local $_ = $_;` at the top of an `async sub` block gets
`Future::AsyncAwait panic: TODO: Unsure how to handle a savestack entry
of SAVEt_SV with gv != PL_errgv ($main::_)`. The process aborts with
SIGABRT; it isn't an exception that `try` could catch. It happens only
when the block really suspends. With an already-done Future it works,
so a quick test can pass and production can then crash.
Syntax::Keyword::Dynamically 0.14 (`dynamically $_ = $_`) doesn't crash,
but doesn't keep `$_` either: after the `await` it held the stage's
value, as it would with no `local` at all. So the docs shouldn't
recommend it. Our own `local $_ = $value` (`Futures.pm`, in `$start`)
is safe: it runs in the stage, which never suspends, and is undone
before any block resumes.

**Files:** `docs/REFERENCE.md`, `docs/HOWTO.md`,
`lib/Ekorn/Pipeline/Futures.pm` (POD), the generated
`lib/Ekorn/Pipeline/Futures/Manual/Reference.pod` and its how-to, and a
new test in Futures' `t/`, e.g. `t/50-local.t`, using IO::Async's
`delay_future` so the block really suspends. Add a `Changes` entry
under Unreleased.

**Check it's done:** the test passes under yath and `prove` on 5.36 to
5.44; `xt/` passes; the POD, the Reference and the how-to all have
the warning.
Then remove this task, and the file with it, in the commit that does
it.
