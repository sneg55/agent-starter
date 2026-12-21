# agent-starter

[![License](https://img.shields.io/github/license/sneg55/agent-starter)](LICENSE)
[![CI](https://github.com/sneg55/agent-starter/actions/workflows/ci.yml/badge.svg)](https://github.com/sneg55/agent-starter/actions/workflows/ci.yml)
[![Stars](https://img.shields.io/github/stars/sneg55/agent-starter)](https://github.com/sneg55/agent-starter/stargazers)
![Claude Code](https://img.shields.io/badge/Claude%20Code-D97757?logo=claude&logoColor=fff)
![Bash](https://img.shields.io/badge/Bash-4EAA25?logo=gnubash&logoColor=fff)
![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=fff)

Skills, hooks, templates, and engineering guides for bootstrapping AI-agent-friendly projects, with a per-project self-improvement loop.

## What it is

A toolkit for setting up projects that AI agents can work in safely and productively. It scaffolds new projects, retrofits existing ones, and ships enforcement hooks, drop-in configs, and engineering patterns. The differentiator is the [self-improvement loop](#the-self-improvement-loop): scaffolded projects capture signal from their own usage and turn it into better rules over time.

| Component | What it does | Where |
|-----------|--------------|-------|
| **Skills** | 11 slash commands: scaffold, adopt, commit, reflect, remember, dream, test-audit, product-critic, subagent-dispatch, dep-vuln-update | [`skills/`](skills/) |
| **Agents** | Read-only reviewer subagents, `code-reviewer` and `test-auditor`, used by `/test-audit` and available generally | [`agents/`](agents/) |
| **Hooks** | Enforcement (lint, file-size, dangerous-command) + signal capture for the loop | [`hooks/`](hooks/) |
| **Templates** | Drop-in configs: Biome, ESLint, ruff, pyright, `CLAUDE.md`, env boundaries | [`templates/`](templates/) |
| **Guides** | 9 engineering patterns for AI-agent codebases | [`guides/`](guides/) |
| **Self-improvement loop** | Projects learn from their own usage and propose their own rules | across the above |

Provenance: patterns marked _"derived from Anthropic's Claude Code source"_ are reverse-engineered from the Claude Code CLI; everything else is added on top. See [About](#about).

## Quick start

This repo doubles as a Claude Code plugin marketplace. Installing the plugin is the recommended path: it loads every skill **and** wires the enforcement hooks in one step.

```
/plugin marketplace add sneg55/agent-starter
/plugin install agent-starter@agent-starter
```

Then run `/new-project` (new codebase) or `/adopt-project` (existing one).

For a team, run this from the project so every clone gets it (see [`TEAM.md`](TEAM.md)):

```
claude plugin install agent-starter@agent-starter --scope project
```

## Install

Pick the path that matches what you want:

| I want... | Do this |
|-----------|---------|
| Everything (skills + hooks), one step | Plugin install, see [Quick start](#quick-start) |
| Just the skills, globally | `npx skills add sneg55/agent-starter -a claude-code -g` |
| Just the hooks in `~/.claude` | `git clone …/agent-starter && cd agent-starter && ./install.sh` |
| To point an agent at the repo | See the table below |

### Point an agent at the repo

No install needed. Give an agent the repo URL and it reads the matching entry file and drives the setup interactively (audit-first, opt-in, nothing overwritten):

| Situation | Say | Agent reads |
|-----------|-----|-------------|
| New project | "read this repo and set up my project `https://github.com/sneg55/agent-starter/`" | [`AGENT.md`](AGENT.md) |
| Existing project | "read this repo and apply it to my project" | [`ADOPT.md`](ADOPT.md) |
| Whole team | ship the setup with the repo so everyone gets it from a `git pull` | [`TEAM.md`](TEAM.md) |

`TEAM.md` is the companion to `ADOPT.md`: where `ADOPT.md` installs into one developer's `~/.claude`, `TEAM.md` vendors the setup (hooks, shared config, plugin defaults) into the repo itself.

### Notes on the plugin and hooks

- The plugin wires seven hook entries from [`hooks/hooks.json`](hooks/hooks.json): post-edit (lint-on-edit, file-size and silent-error checks, run in sequence), the dangerous-command guard, the rm scope guard, codebase-health, the worktree session prompt, the worktree exit offer, and a `/loop` instruction-review hook.
- On PostToolUse, exit 2 does not block the write (the tool already ran). It flags the write to Claude, which then fixes it. Blocking happens on PreToolUse, where the guards carry `"onFailure": "block"` so a crashed or timed-out guard stops the call.
- The read-before-edit guard pair is left out of the plugin on purpose (recent Claude Code enforces read-before-edit natively). Opt into it with `./install.sh --with-read-guard`.
- `install.sh` merges its `settings.json` wiring idempotently via jq, so re-runs never duplicate entries.

## Components

### Skills

Install all skills globally with [npx skills](https://github.com/vercel-labs/skills): `npx skills add sneg55/agent-starter -a claude-code -g` (or get them via the plugin).

| Skill | What it does |
|-------|--------------|
| `/new-project` | Interviews you, then scaffolds directory structure, `CLAUDE.md`, configs, hooks, skills, the stack's LSP plugin, and the first commit. Mirrors `AGENT.md`. |
| `/adopt-project` | Audits an existing codebase, proposes components grouped by invasiveness, applies only what you approve. The audit also finds which LSP plugins the languages call for and which generated paths to deny reads on. Mirrors `ADOPT.md`. |
| `/commit` | One well-crafted commit: analyzes the diff, follows repo style, writes a "why not what" message. Includes the Git Safety Protocol. |
| `/commit-push-pr` | Full git flow: branch, commit, push, and create/update a PR with summary and test plan. |
| `/reflect` | The **promote** step of the loop: reads the `.harness` ledger and `feedback` memories, clusters recurring mistakes, proposes gated rule/threshold/lint/ADR changes. |
| `/remember` | Scans auto-memory and proposes promotions to `CLAUDE.md`, `CLAUDE.local.md`, or shared memory. Detects duplicates, stale entries, conflicts. |
| `/dream` | Memory consolidation: merges, prunes, and re-indexes memory files across four phases (orient, gather, consolidate, prune). |
| `/product-critic` | Drives a running web app as a user through the `agent-browser` CLI (which must be installed): predicts before acting, keeps a coverage map, and reports ranked findings on dead buttons, missing features, and expectation mismatches. |
| `/subagent-dispatch` | Before every subagent dispatch: pick the model tier by decision content, step up one tier after a rate limit, one worker per worktree, freeze a shared contract before parallel work. |
| `/test-audit` | Authoring gate for every new or changed test, plus a read-only-first audit that ledgers an existing suite (retain, fix, consolidate, delete), proves each repair by mutation, and finds production exports only tests call. |
| `/dep-vuln-update` | Clears known dependency advisories with the smallest change: scans tracked lockfiles with osv-scanner, bumps direct deps or overrides transitive ones, flags major bumps for you, verifies with the repo's own tests, one commit per repo. |

For diff cleanup use Claude Code's built-in `/simplify`; this repo no longer ships its own.

`/commit`, `/commit-push-pr`, `/new-project`, `/adopt-project` and `/dep-vuln-update` set `disable-model-invocation: true`: you type them, Claude does not start them on its own.

### Hooks

Ready-to-use hook scripts in [`hooks/`](hooks/). The plugin wires seven default entries; `install.sh` wires them into `~/.claude`, and more are opt-in behind flags. See [`guides/hooks-reference.md`](guides/hooks-reference.md) for the hook system itself. Needs `jq` and `python3`.

| Hook | Fires on | What it does |
|------|----------|--------------|
| `post-edit.sh` | Write/Edit | The single PostToolUse entry. Runs `lint-on-edit.sh`, `check-file-size.sh` and `check-silent-errors.sh` in sequence on the same payload. Failures flag the write to Claude (exit 2); warnings reach Claude as additional context. |
| `lint-on-edit.sh` | via `post-edit.sh` | Lints + typechecks the file just written. |
| `check-file-size.sh` | via `post-edit.sh` | Warns when a file exceeds size targets. Per-project overrides via `.harness/file-size.conf`. |
| `check-silent-errors.sh` | via `post-edit.sh` | Flags writes that introduce swallowed/silent error handling. |
| `block-dangerous-commands.sh` | Bash, PowerShell | Blocks destructive shell commands before they run. |
| `rm-scope-guard.py` | Bash, PowerShell | Blocks `rm` whose targets fall outside the project directory (`CLAUDE_PROJECT_DIR`) or a worktree of the same repo, regardless of `cd`; allows the rest. |
| `check-codebase-health.sh` | Session start | Surfaces codebase-health signals at the start of a session. |
| `worktree-session-prompt.sh` | Session start | Reports whether this is the shared main checkout or a worktree, and asks before editing the shared one. |
| `worktree-exit-offer.sh` | Stop | Offers to leave a worktree once it is clean and fully pushed. |
| `suggest-loop-improvements.sh` | `/loop` expansion | On `/loop`, injects an instruction-review step. |
| `track-reads.sh` + `require-read-before-edit.sh` | Read / Write+Edit | Opt-in (`--with-read-guard`): blocks edits to files not read this session. |
| `check-new-comments.py` | Write/Edit/MultiEdit | Opt-in (`--with-comment-guard`): blocks edits that add comments or docstrings. Toolchain directives pass. |
| `check-em-dash.py` | Write/Edit | Opt-in (`--with-em-dash-guard`): flags em dashes in `.md` / `.mdx` / `.markdown`. |
| `suggest-claude-md-update.sh` | Stop | Opt-in (`--with-claude-md-nudge`): once per session, after 3+ guardrail events, has Claude propose `CLAUDE.md` lines for your approval. |
| `dep-vuln-scan.py` | Bash | Opt-in (`--with-dep-vuln-gate`): on `git commit` and PR/MR creation, reports known advisories in the lockfiles on `origin`'s default branch, fetched first. Never blocks. Needs osv-scanner. |
| `lib/log-event.sh` | called by hooks | Appends one JSON event to `.harness/ledger.jsonl` (the loop's signal capture). |
| `harness-ledger-stats.sh` | on demand | Computes the `recurring_events` metric over the ledger, merged across worktrees. |

### Templates

Drop-in configs in [`templates/`](templates/). Copy the ones you need.

**Lint (paired with [`guides/lint-rules-for-ai.md`](guides/lint-rules-for-ai.md)):**
- `biome.jsonc` + `eslint.config.mjs` (TypeScript). Biome owns formatting and fast syntactic rules; ESLint owns type-aware correctness (`no-floating-promises`, the `no-unsafe-*` family), import resolution (catches hallucinated modules), and security rules.
- `eslint.shadcn.mjs` (opt-in, Tailwind v4 + React). Spreads [`@shadcn/lint`](https://github.com/shadcn-ui/lint) into the ESLint config: no raw palette colors, no arbitrary values, no inline styles, no unknown classes, no restyling design-system components via `className`. `/new-project` asks about it for UI stacks; `/adopt-project` offers it when Tailwind v4 is detected.
- `ruff.toml` + `pyrightconfig.json`, the Python counterpart. Ruff owns formatting and fast rules; pyright (strict) owns type-aware analysis.

**Error handling & boundaries:**
- `errorIds.ts` / `error_ids.py`: central error-ID registry + `AppError`; every throw references a stable `E_DOMAIN_NNN` that stays searchable across rewordings. Pairs with [`guides/error-id-registry.md`](guides/error-id-registry.md).
- `env.ts` / `env.py`: single env-var boundary; Zod/pydantic schema is the source of truth, invalid env fails loudly at startup. Pairs with [`guides/zod-at-the-boundary.md`](guides/zod-at-the-boundary.md).

**Context & scaffolding:**
- `truncate-for-context.ts` / `truncate_for_context.py`: head+tail truncator for tool output so `cat large.log` and `npm test` don't blow the context window.
- `CLAUDE.md`: lean project-instructions template. It leaves memory to Claude Code's built-in auto memory (see [Memory](#memory)) and carries the git safety rules. Also carries the working rules that hooks cannot enforce: verify a problem before reporting it, how to pick a subagent's model, one worker per worktree, freeze a shared contract before parallel dispatch, never commit internal documents to a public repo, and what to do when a classifier blocks a tool call. An optional response-style section (lead with the ask, no time estimates, no made-up numbers, no uninvited docs) sits at the end for deleting if it is not your taste.
- `NEW_PROJECT_PROMPT.md`: copy-paste prompt to scaffold a project from scratch. Fill in the `{{placeholders}}`.

### Guides

Engineering patterns in [`guides/`](guides/).

| Guide | What it covers |
|-------|----------------|
| `large-codebase-best-practices.md` | Directory structure, file-size targets, naming, error handling, `CLAUDE.md` hierarchy (what loads at launch vs on demand). _Derived from Anthropic's Claude Code source._ Section 16 adds navigation setup from Anthropic's large-codebase article: LSP, deny rules, a codebase map, review cadence. |
| `lint-rules-for-ai.md` | Tiered Biome + ESLint (and ruff + pyright) rules that block the mistakes LLMs make: dropped `await`s, `any` escape hatches, hallucinated imports, half-finished functions. |
| `hooks-reference.md` | The Claude Code hook system: 5 hook types, all 35 events, exit codes and JSON output, config format, 11 worked examples. |
| `tool-authoring-pattern.md` | The `BashTool/`-style directory-per-tool layout extracted from Claude Code's source. |
| `error-id-registry.md` | Stable error IDs (`E_CFG_003`) shared across logs, telemetry, docs, and agents. |
| `discriminated-union-results.md` | `Result<Ok, Err>` as the one shape every fallible function returns, exhaustiveness-checked by the compiler. |
| `abort-signal-threading.md` | Threading `AbortSignal` through long-running calls so Ctrl+C, timeouts, and obsoleted work actually stop. |
| `prompt-caching.md` | Structuring prompts for Anthropic's prefix cache (tools, system, messages order), automatic caching, the 1-hour TTL, the 20-block lookback, and the silent cache-breakers to avoid. |
| `zod-at-the-boundary.md` | Validate external data once, at entry; the schema is the source of truth for the type. |

## The Self-Improvement Loop

> _New, added on top of the original Anthropic patterns._

Most starters are a frozen snapshot: every project begins from the same patterns and never learns from how it's actually used. agent-starter ships the machinery for each scaffolded project to **improve itself** from its own signal.

The loop has four parts. The first three reuse the existing memory + hooks system; only signal capture and measurement are new.

```
 ① signal → ② store → ③ promote → ④ measure → (back to ①)
   ▲                                              │
   └──────────────────────────────────────────────┘
```

- **① Signal.** `hooks/lib/log-event.sh` appends one JSON event to the project's `.harness/ledger.jsonl` every time an enforcement hook blocks, flags or warns (file too large, lint failure, swallowed error, edit-before-read). It's best-effort and always exits 0, so logging can never break a hook. Your explicit corrections are already captured as `feedback` memories, the highest-value signal.
- **② Store.** The append-only ledger (structured events) plus the existing memory files (prose knowledge). The raw ledger is gitignored (local and noisy); distilled learnings are committed.
- **③ Promote.** The `/reflect` skill reads the ledger and your feedback memories, clusters recurring mistakes, and **proposes** concrete changes for your approval: a new project rule, a hook-threshold tweak, a lint rule, or an ADR. Nothing is auto-applied, you stay in the loop on every change.
- **④ Measure.** `hooks/harness-ledger-stats.sh` computes a `recurring_events` metric (mistakes that fall in recurring `(rule, path-prefix)` clusters). Each reflection records a snapshot to `.harness/reflections/YYYY-MM-DD.md`, so the next reflection can confirm a promoted rule actually reduced the mistakes it targeted.

The principle: **signal is private (gitignored ledger), wisdom is shared (committed reflections and the rules they produce).** New projects scaffolded via `AGENT.md` / `/new-project` are born with the loop wired in.

## Memory

Memory is Claude Code's built-in auto memory, which types each note as **user**, **feedback**, **project**, or **reference**. The template does not restate its rules, since a second copy in every project's `CLAUDE.md` costs context in each session and drifts from the real behavior. agent-starter adds two skills on top:

- `/remember` promotes memories into `CLAUDE.md` or `CLAUDE.local.md` and flags duplicates, stale entries, and conflicts.
- `/dream` merges, prunes, and re-indexes the memory directory, and documents the file format for setups with auto memory off.

The template keeps one memory rule: a memory naming a file, function, or flag is a claim about the past, so verify it before recommending it.

## About

agent-starter started as Anthropic's own engineering patterns, extracted from the Claude Code CLI source and packaged into reusable form. It has since been extended with additional best practices, tooling, and original ideas that go beyond the source material, the flagship being the [self-improvement loop](#the-self-improvement-loop). Patterns marked _"derived from Anthropic's Claude Code source"_ are reverse-engineered from the real thing; everything else is added on top.

Licensed under [MIT](LICENSE).
