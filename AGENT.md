# Agent Project Bootstrap

This repo contains patterns for bootstrapping AI-friendly projects. Follow these instructions to scaffold a complete new project for the developer.

> Scaffolding a **new** project. For applying these patterns to an **existing** codebase, see `ADOPT.md`.

## Step 0: Detect what's already installed

Hooks and skills install **system-wide** under `~/.claude/`, so they're shared
across every project. Detect them first and never ask about components that are
already present. Run:

```bash
# Hooks: install.sh stamps this file with the installed version
HOOKS_VER=$( [ -f ~/.claude/hooks/.agent-starter-version ] && cat ~/.claude/hooks/.agent-starter-version || echo "" )
HOOKS_N=$( ls ~/.claude/hooks/*.sh 2>/dev/null | wc -l | tr -d ' ' )

for s in commit commit-push-pr dep-vuln-update remember dream new-project adopt-project reflect test-audit product-critic subagent-dispatch; do
  [ -d ~/.claude/skills/$s ] && echo "skill:$s present" || echo "skill:$s missing"
done
for a in code-reviewer test-auditor; do
  [ -f ~/.claude/agents/$a.md ] && echo "agent:$a present" || echo "agent:$a missing"
done
echo "hooks: version ${HOOKS_VER:-none}, $HOOKS_N scripts"
```

Hooks are installed if `.agent-starter-version` exists (record the version);
skills and agents are installed per entry listed as `present`. Carry this into the
interview and scaffold: only ask about, and only install, what's **missing**. If
a stamped hooks version is present but older than the repo `VERSION`, note an
update is available and offer to re-run `install.sh` (idempotent) - don't force it.

## Step 1: Interview the Developer

Ask these questions **one at a time** before taking any action:

1. **Project name** - what is the name of the project?
2. **Description** - one sentence describing what it does.
3. **Tech stack** - language, framework, package manager (e.g. "TypeScript, Next.js, pnpm").
   - **Tailwind design-system lint** - ask this follow-up only when the stack is
     TypeScript/JavaScript with a UI framework (React, Next.js, Remix, Vite +
     React): "Does the project use Tailwind v4, and should I add `@shadcn/lint`
     (blocks raw palette colors, arbitrary values, inline styles, unknown
     classes, and restyling design-system components via `className`)? yes/no".
     Record the answer; it drives the optional block in Step 2 step 4. Skip
     the question for non-UI stacks.
4. **Optional components** - ask **only about what Step 0 reported as missing**.
   If hooks and all skills are already installed, skip this question entirely -
   state what was detected and move on. Otherwise offer the missing set:
   - Hooks (post-edit checks for lint, file size and silent errors, dangerous-command and rm-scope guards, codebase health check, worktree prompts, `/loop` instruction review, at `~/.claude/hooks/`)
   - Skills and agents (commit, commit-push-pr, dep-vuln-update, remember, dream, new-project, adopt-project, reflect, test-audit, product-critic, subagent-dispatch at `~/.claude/skills/`; code-reviewer and test-auditor at `~/.claude/agents/`)
   - Both
   - Neither
5. **Repo path** - what is the local path to the agent-starter repo? (e.g. `~/code/agent-starter`). Always required: the CLAUDE.md template, foundation templates, and lint configs are all copied from the repo. (Hooks and skills also install from here when selected and not already present.)

Do not proceed past this step until you have all answers.

## Step 2: Scaffold the Project

Execute these steps in order. Read the referenced files in this repo for full detail on each pattern.

### 1. Create directory structure

Reference: `guides/large-codebase-best-practices.md` - Section 1 (Feature-based directory structure)

Create the project root and subdirectories:

```
<project-name>/
├── src/
│   ├── features/      # feature modules - each gets its own directory
│   ├── services/      # shared business logic by domain
│   ├── utils/         # truly shared utilities
│   ├── types/         # shared type definitions (break import cycles here)
│   ├── constants/     # named constants by domain
│   ├── schemas/       # validation schemas
│   ├── entrypoints/   # app entry points
│   └── migrations/    # data/config format migrations
├── tests/
├── docs/
└── scripts/
```

### 2. Generate CLAUDE.md

Reference: `templates/CLAUDE.md`

Copy `templates/CLAUDE.md` into `<project-name>/CLAUDE.md`.
In the `## Project-Specific Instructions` section at the bottom, add:

```
**Project:** <project-name>
**Description:** <project-description>
```

If the project also keeps an `AGENTS.md` for other coding tools, propose putting
the shared instructions there and making `CLAUDE.md` start with a line
containing only `@AGENTS.md`, followed by the Claude-specific sections. Claude
reads `AGENTS.md` on its own only when no `CLAUDE.md` exists, so the import is
what keeps it loaded.

### 3. Create config files

**`.gitignore`:**
```
node_modules/
dist/
.env
*.log
.DS_Store
.cache/
coverage/
CLAUDE.local.md
```

**`.env.example`:**
```
# Required environment variables - copy to .env and fill in values
```

**`README.md`:**
```markdown
# <project-name>

<project-description>

## Getting Started

<!-- Add setup instructions here -->
```

**`CLAUDE.local.md`** (gitignored - personal, machine-local instructions that are never committed): create it with just a comment header.

**`.worktreeinclude`** (copies gitignored files into every worktree Claude Code creates; same syntax as `.gitignore`): create it listing `CLAUDE.local.md`, and add `.env` or other gitignored files the project needs in a fresh worktree.

**`.claude/rules/`** - modular instruction files loaded alongside CLAUDE.md. Create `.claude/rules/starter-patterns.md`, the apply-on-touch pattern index (the same file `ADOPT.md` Tier 4 writes), so new code has a pointer to each foundation guide. Give it `paths:` frontmatter (`"**/*.{ts,tsx,js,jsx,mjs,cjs,py}"`) so it loads when Claude touches a source file instead of at every session start. Optionally add topic stubs (`testing.md`, `git-workflow.md`, `code-style.md`, `security.md`) per `templates/NEW_PROJECT_PROMPT.md`.

### 4. Install lint configs (TypeScript/JavaScript or Python projects)

Reference: `guides/lint-rules-for-ai.md`

If the project's tech stack is TypeScript or JavaScript, copy both configs and install their dependencies. Biome handles formatting + fast syntactic rules; ESLint handles type-aware + plugin rules.

```bash
cp <repo-path>/templates/biome.jsonc <project-name>/biome.jsonc
cp <repo-path>/templates/eslint.config.mjs <project-name>/eslint.config.mjs
cd <project-name>
npm i -D @biomejs/biome eslint typescript-eslint eslint-plugin-import \
  eslint-plugin-sonarjs eslint-plugin-security eslint-plugin-eslint-comments
```

**Tailwind design-system lint (opt-in, only if the Step 1 follow-up was yes):**

```bash
cp <repo-path>/templates/eslint.shadcn.mjs <project-name>/eslint.shadcn.mjs
cd <project-name>
npm i -D @shadcn/lint
```

Then wire the fragment into `eslint.config.mjs`: add
`import shadcnRules from './eslint.shadcn.mjs'` next to the other imports and
`...shadcnRules,` as the last entry of the `tseslint.config(...)` call. Set
`settings.shadcn.ui` in the fragment to the project's component import prefix
(`@/components/ui` is the shadcn default) and the `**/components/ui/**`
override to the directory that owns the components. `@shadcn/lint` needs
ESLint 9.30+ and Tailwind v4; it finds the theme without a `components.json`,
so shadcn/ui itself is not required.

If the stack is Python, copy the ruff + pyright configs instead. Ruff handles formatting + fast syntactic rules; pyright handles type-aware analysis.

```bash
cp <repo-path>/templates/ruff.toml <project-name>/ruff.toml
cp <repo-path>/templates/pyrightconfig.json <project-name>/pyrightconfig.json
cd <project-name>
uv add --dev ruff pyright   # or: python -m pip install ruff pyright
```

Skip this step for other stacks (Rust, Go, etc.).

### 5. Copy foundation templates (TypeScript/JavaScript or Python)

Reference: `guides/error-id-registry.md`, `guides/zod-at-the-boundary.md`

These are the "create from day one" foundation files (see `templates/NEW_PROJECT_PROMPT.md` -> Foundation Files): a centralized env boundary, a numbered error registry, and an output truncator. Copy them for the matching stack into `src/utils/` / `src/constants/` per the directory layout, then adapt import paths.

TypeScript/JavaScript:

```bash
cp <repo-path>/templates/env.ts <project-name>/src/utils/env.ts
cp <repo-path>/templates/errorIds.ts <project-name>/src/constants/errorIds.ts
cp <repo-path>/templates/truncate-for-context.ts <project-name>/src/utils/truncate-for-context.ts
```

Python:

```bash
cp <repo-path>/templates/env.py <project-name>/src/utils/env.py
cp <repo-path>/templates/error_ids.py <project-name>/src/constants/error_ids.py
cp <repo-path>/templates/truncate_for_context.py <project-name>/src/utils/truncate_for_context.py
```

Skip for other stacks - point the developer at the guides above to build equivalents.

### 6. Install hooks (if selected and not already installed)

Skip if Step 0 detected hooks already installed **and** the stamped version
matches the repo `VERSION` - they're system-wide, so they already cover this
project. If installed but stale, offer to update by re-running the installer
(idempotent). Otherwise run it now.

The installer copies the hooks (and `lib/`) to `~/.claude/hooks/`, stamps the
installed version, and merges the hook wiring into `~/.claude/settings.json`
with jq. Existing entries are preserved and re-running never duplicates
anything, so there is no hand-editing of JSON:

```bash
bash <repo-path>/install.sh
```

Hooks wired by default:
- `post-edit.sh` - after every Write/Edit (PostToolUse:Write|Edit), chains three checks on the same payload in sequence: `lint-on-edit.sh` (Biome + ESLint on save; ruff check + format for Python), `check-file-size.sh` (warns over 200 lines, flags files over 300 lines), and `check-silent-errors.sh` (flags swallowed exceptions). The write has already happened, so a hit flags the write to Claude to fix; warnings reach Claude as added context
- `block-dangerous-commands.sh` - blocks force-push, hard resets, recursive rm on `/`/`~` (PreToolUse:Bash|PowerShell)
- `rm-scope-guard.py` - blocks `rm` whose targets escape the project directory, or a worktree of the same repo (PreToolUse:Bash|PowerShell)
- `check-codebase-health.sh` - session-start health report (SessionStart:startup)
- `worktree-session-prompt.sh` - report shared-checkout vs worktree at session start (SessionStart)
- `worktree-exit-offer.sh` - offer to leave a clean, fully pushed worktree (Stop)
- `suggest-loop-improvements.sh` - on `/loop`, offer tighter drop-in rewrites via an interactive picker before it runs

Requires `jq` and `python3`.

Optional: add `--with-read-guard` to also wire `track-reads.sh` +
`require-read-before-edit.sh` (force Read before Edit). Recent Claude Code
versions enforce read-before-edit natively, so only install it for older
versions. `--with-comment-guard` blocks edits that add comments or docstrings,
and `--with-em-dash-guard` blocks em dashes in prose files; both are house
style, so offer them rather than assuming them. `--with-claude-md-nudge` has
Claude propose `CLAUDE.md` lines once per session after repeated guardrail
hits; it costs an extra turn when it fires, so offer it too.

Reference: `hooks/README.md` for full hook documentation and manual-install snippets.

### 7. Install skills and agents (if selected and not already installed)

Copy **only the entries Step 0 reported as `missing`**. Skills and agents are
system-wide, so any already present already cover this project - leave them
as-is rather than overwriting (a blind `cp -r` would clobber local edits):

```bash
mkdir -p ~/.claude/skills ~/.claude/agents
for s in commit commit-push-pr dep-vuln-update remember dream new-project adopt-project reflect test-audit product-critic subagent-dispatch; do
  [ -d ~/.claude/skills/$s ] || cp -r <repo-path>/skills/$s ~/.claude/skills/
done
for a in code-reviewer test-auditor; do
  [ -f ~/.claude/agents/$a.md ] || cp <repo-path>/agents/$a.md ~/.claude/agents/
done
```

To deliberately refresh an already-installed skill after pulling a newer repo,
copy that one explicitly: `cp -r <repo-path>/skills/<name> ~/.claude/skills/`.
For code cleanup, use Claude Code's built-in `/simplify`.

### 8. Initialize the self-improvement ledger

Create the project-local ledger directory and ignore the raw signal (keep the
distilled reflections tracked):

```bash
mkdir -p <project-name>/.harness/reflections
touch <project-name>/.harness/reflections/.gitkeep
echo '.harness/ledger.jsonl' >> <project-name>/.gitignore
```

The enforcement hooks use `hooks/lib/log-event.sh` to append structured events to
`.harness/ledger.jsonl` as the agent works. Run `/reflect` periodically: it reads
the ledger via `harness-ledger-stats.sh`, clusters recurring mistakes, and proposes
rule / threshold / ADR changes for your approval. See `templates/CLAUDE.md` →
"Self-improvement loop".

### 9. Enable code intelligence (LSP)

Map the stack to its official LSP plugin: TypeScript/JavaScript is
`typescript-lsp` (server binary `typescript-language-server`, installed with
`npm install -g typescript-language-server typescript`), Python is
`pyright-lsp` (binary `pyright-langserver`). For other stacks pick the matching
`*-lsp` plugin from the `claude-plugins-official` marketplace. From the project
root:

```bash
claude plugin install <plugin>@claude-plugins-official --scope project
command -v <binary> || echo "<binary> not on PATH"
```

`--scope project` records the plugin in the committed `.claude/settings.json`.
The server binary is a separate install left to the developer: if `command -v`
finds nothing, tell them which binary to install. With LSP, Claude follows
definitions and references by symbol instead of grepping for names.

### 10. Initialize git and first commit

```bash
cd <project-name>
git init
git add .
git commit -m "$(cat <<'EOF'
Initial project scaffold

Bootstrapped using agent-starter patterns.
EOF
)"
```

## Step 3: Verify Output

Confirm each item before reporting done:

- [ ] Project directory with feature-based structure (`src/features`, `src/services`, `src/utils`, `src/types`, `src/constants`, `src/schemas`, `src/entrypoints`, `src/migrations`, `tests/`, `docs/`, `scripts/`)
- [ ] `CLAUDE.md` copied from `templates/CLAUDE.md` with project name and description filled in
- [ ] `.gitignore`, `.env.example`, `README.md`, and `CLAUDE.local.md` present (`CLAUDE.local.md` gitignored)
- [ ] `.worktreeinclude` lists `CLAUDE.local.md`
- [ ] `.claude/rules/starter-patterns.md` written with `paths:` frontmatter
- [ ] Lint configs copied + deps installed - `biome.jsonc` + `eslint.config.mjs` (TS/JS) or `ruff.toml` + `pyrightconfig.json` (Python); skipped for other stacks
- [ ] Foundation templates copied - env boundary + error registry + truncator for the stack (TS or Python); skipped for other stacks
- [ ] Hooks installed to `~/.claude/hooks/` and configured in `settings.json` (if selected)
- [ ] Skills installed to `~/.claude/skills/` and agents to `~/.claude/agents/` (if selected)
- [ ] `.harness/reflections/` created and `.harness/ledger.jsonl` added to `.gitignore`
- [ ] `reflect` skill installed to `~/.claude/skills/reflect`
- [ ] LSP plugin for the stack enabled in `.claude/settings.json`, and a missing server binary reported to the developer
- [ ] Initial git commit created
- [ ] `/context all` in a fresh session lists `CLAUDE.md` under **Memory files**
- [ ] `/doctor prompt-audit` reports no stale or contradictory instruction files
