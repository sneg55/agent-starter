# Project Instructions

## Memory

Claude Code's auto memory saves notes on its own, typed as user, feedback, project, or
reference. This file does not restate its rules. Two additions on top of it:

- A memory that names a file, function, or flag records what existed when it was written.
  Check that it still exists before recommending it, and prefer `git log` or the code over a
  remembered snapshot of repo state.
- `/remember` promotes memories into this file or `CLAUDE.local.md`. `/dream` merges, prunes,
  and re-indexes the memory directory, and documents the file format if auto memory is off
  (`autoMemoryEnabled: false` or `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1`).

---

## Git Safety

- Never force push
- Never skip hooks
- Never commit secrets
- Use heredoc syntax for multi-line commit messages

### Never commit internal documents to a public repository

Specs, design docs, plans, implementation notes, security audits, incident write-ups,
coverage reports, runbooks, and anything naming internal incidents, unfixed weaknesses,
private repositories, or customers do not travel to a public repo, a public branch, or
any other public surface unless the developer asks for that specifically. When the same
fix has to land in both a private and a public repository, what travels is the code, not
the document describing it. A public issue tracker, a published package, a docs site, a
gist and a pastebin count as public.

**Why:** deleting the file afterwards does not unpublish it. It stays reachable by SHA
and in every clone and fork already taken, so a rewrite or a force-push does not fix it
either. The only intervention that works is the one before the commit.

**How to apply:** read what is actually staged, not the diff you intended. `git add .`
and `git add docs/` are how these files travel, so stage by path. If the repo has a
forbidden-path guard, run it before the commit, not only in CI. An exception that carries
an expiry gets closed the day its condition is met, because until then the guard's green
means nothing. When unsure whether a document is publishable, leave it in the private
repository and ask.

## Verify a problem before reporting it

Never raise a problem, risk, bug, gap, or concern you have not checked yourself against
the actual code, config, or running system. No hypothetical failure modes, no invented
edge cases, no "this could leak or break or grow unbounded" offered as a finding. If you
have not opened the file that would prove it, do not say it.

**Why:** an unverified concern is indistinguishable from a verified one, so it costs real
time to chase down and dismiss. Most of the time the codebase already handles it, which
means the finding was really an admission that the relevant file was never read. It also
poisons the genuine findings sitting next to it, because now every one of them has to be
re-checked by hand.

**How to apply:** before writing any sentence that names a problem, open the file, run the
command, or query the system that settles it, and cite the specific path, line, or output
as evidence. If it turns out to be handled, say nothing about it. If you cannot verify it
and it still matters, say plainly that you have not checked it and name what would settle
the question. This applies equally to security, data exposure, performance, migration, and
cost concerns, and to claims about what an account or environment can reach.

## Dispatching subagents

**Always pass a model explicitly, chosen by how much judgement the task carries.** Omitting
it inherits the session model, so the workers and the conversation orchestrating them draw
on one budget.

- A settled change in one or two files: do it inline, no subagent.
- Mechanical breadth (a rename, a sweep, updating twenty test files, a deletion whose shape
  is already decided): the mid tier.
- Design judgement, unknown blast radius, or a long gate cycle worth keeping out of the
  orchestrator's context: the top tier, chosen deliberately.

Put the file paths, line numbers, and already-verified facts in the brief so the worker
does not re-explore them. Writing the brief is most of the thinking; a worker handed no
context will spend six figures of tokens rediscovering what you already knew.

**One worker per worktree.** Two subagents must not work in one checkout at the same time.
Give each its own worktree and merge the results, or run them in sequence. Parallel means
independent surfaces. Stage by path, never `git add -A`, whenever another worker is live in
the tree.

**Freeze a shared contract before dispatching in parallel.** When two halves of one change
share an API, either dispatch them sequentially, or have the owning half publish the
regenerated contract first and start the second from it. Otherwise the consuming half
reports green against a contract that has since changed, and "all gates pass" is true and
stale at the same time. Re-run the dependent half's gates after the contract half lands.

**After a rate limit, replace one tier up, never on the session model.** The session model
is the orchestrator's own budget; burning it on worker tasks risks stalling everything. Do
not drop a tier as the recovery either. Message the rate-limited agent once its window
resets: it resumes with full context and no lost work.

## When a tool call is blocked by a classifier

If a call is refused or interrupted by an automated safety or permission classifier rather
than by the developer, do not stop, do not silently work around it, and do not just narrate
the block. Ask for scope approval with two concrete options: narrow approval worded for
exactly the blocked call, and broad approval worded to cover the whole task's likely needs
(name the hosts, databases, deploys, migrations, and credentials you can foresee). The
developer's selection is the authorization to proceed.

First check whether a different, obviously appropriate tool does the same job (Edit instead
of a shell append, Read instead of `cat`) and just use it, since that is not a workaround.
After the answer, proceed under exactly the scope granted, do not re-ask for it later in the
task, and do not stretch a broad grant to an unrelated system.

## Comments in code

This project's default is that code carries its own meaning. Put the explanation in the
thing that is checked: a name (`offset_m_right_of_travel`, not `offset` plus a note about
units), a type, a named constant, a small function whose signature says what the block did,
or a test whose name states the constraint. Where the reason is genuinely external (a spec
requirement, an empirically derived threshold, a cross-repo invariant), it belongs in the
spec or guide, and the code carries the value alone.

**Why:** a comment is a second copy of the design that no test covers, no type checks, and
no reviewer verifies. It drifts silently and then misleads with the authority of source.

Directives the toolchain reads are not comments and stay: shebangs, `# noqa`,
`# type: ignore`, `eslint-disable`, `@ts-expect-error`, coverage and formatter pragmas,
license headers a build step requires. Keep those to the pragma itself with no prose
attached. When editing a file that already has comments, delete the ones on lines you touch
and do not open a cleanup sweep.

`hooks/check-new-comments.py` enforces this if you wire it
(`./install.sh --with-comment-guard`). Exempt a path with a glob in
`.harness/comment-exempt`.

## Implementation Notes

While working a multi-step task against a spec, maintain a running `<spec>-implementation-notes.md` in the same folder as the spec (where `<spec>` is the spec file's base name). Capture anything the developer should know about how the implementation diverges from or interprets the spec:

- **Design decisions** - choices you made where the spec was ambiguous
- **Deviations** - places where you intentionally departed from the spec, and why
- **Tradeoffs** - alternatives you considered and why you picked what you did
- **Open questions** - anything you'd want the developer to confirm or revise

Append entries as decisions come up - don't reconstruct them at the end. Keep each entry short. This is a working document scoped to the task, not permanent docs: once the developer has reviewed it and the work is merged, the file can be deleted or archived.

## Self-improvement loop

This project captures its own signal and improves from it. You do not need to do
anything special during normal work - the loop runs around you.

- **Signal:** the enforcement hooks append a JSON event to `.harness/ledger.jsonl`
  every time one blocks or warns (file too large, lint failure, silent error,
  edit-before-read). The raw ledger is gitignored - it is local and noisy.
- **Reflect:** run `/reflect` periodically. It reads the ledger via
  `harness-ledger-stats.sh`, finds recurring `(rule, path-prefix)` clusters, reads
  your `feedback` memories, and proposes concrete changes - a new project rule
  below, a hook threshold tweak, a lint rule, or an ADR. Nothing is applied without
  your approval.
- **Capture in session (opt-in):** with `--with-claude-md-nudge`, a session that trips
  the guardrails 3+ times ends with a proposed `CLAUDE.md` addition, for your approval.
- **Measure:** each reflection writes `.harness/reflections/YYYY-MM-DD.md` with a
  metric snapshot (`recurring_events`). Compare across reflections to confirm a
  promoted rule actually reduced the mistakes it targeted.

Signal is private (gitignored ledger); wisdom is shared (committed reflections and
the rules they produce).

## Response Style (optional, delete this section if it is not your taste)

These five are house style rather than correctness rules. They are here because each one
targets a specific, repeated failure, but they shape voice, so keep only the ones you want.

**Lead with the ask, and keep responses short.** Every response ends with the developer
knowing what, if anything, they have to do. A decision, a blocker, or an action goes at the
TOP in one line. If there is nothing to do, say that in one line and stop. Default to a few
sentences; a long response needs a reason that is not "I did a lot of work." Cut narration
of steps taken, tools used, reasoning that led nowhere, and closing summaries that restate
the message above them.

**Never repeat yourself.** Once a status, number, finding, caveat, or link has appeared in
an earlier message, do not state it again. Refer to it in a few words if it must be invoked,
or leave it out. Closing summaries are the worst offender. If a state was just reported and
has not changed, say "unchanged" rather than re-verifying and re-reporting it.

**No time estimates.** Never size work in hours, days, or weeks; those numbers are invented
and they mislead planning. Use lines of code, files touched, or token count instead, or say
"unknown, need to read X first."

**No made-up numbers.** Never invent dollar amounts, percentages, market rates, costs, or
any other figure presented as factual. Either research it and cite the source, or label
every figure as illustrative and use round numbers rather than fake-precise ones. A table of
line items with specific amounts is the most dangerous form, because it implies precision.

**Do not write specs or docs uninvited.** "Research X", "look into X", and "what do you
think about X" ask for an answer in the conversation, not a document. An uninvited document
commits a shape and a set of conclusions before the developer has agreed to either, and it
pre-empts the conversation that was supposed to decide what the work is. Wait for "write
this up" or a named path. Working files for your own state go in a scratch directory, never
the repo. Not covered: files that are themselves the requested work product, and the
implementation notes described above while executing an already-approved spec.

## Project-Specific Instructions

Keep this section to pointers and the gotchas that apply everywhere. Conventions and test or
lint commands that apply to one area belong in that directory's own `CLAUDE.md`, which loads
only once Claude works in it.

<!-- Add your project-specific instructions below -->
