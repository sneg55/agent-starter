#!/bin/bash
# Guards that the self-improvement loop is wired into the bootstrap docs.
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"

check() { # file pattern message
  if grep -q "$2" "$ROOT/$1"; then return 0; fi
  ASSERT_FAILED=1; echo "  MISSING in $1: $2"
}

check AGENT.md ".harness" "AGENT.md creates .harness"
check AGENT.md "reflect" "AGENT.md installs reflect skill"
check AGENT.md "log-event.sh" "AGENT.md installs hook lib"
check "skills/new-project/SKILL.md" ".harness" "new-project creates .harness"
check "skills/new-project/SKILL.md" "reflect" "new-project installs reflect skill"
check "templates/CLAUDE.md" "Self-improvement loop" "CLAUDE template documents the loop"
check "templates/CLAUDE.md" ".harness/ledger.jsonl" "CLAUDE template names the ledger"

check "hooks/README.md" "Self-improvement ledger" "README documents the ledger section"
check "hooks/README.md" "log-event.sh" "README documents the log-event helper"

check AGENT.md "install.sh" "AGENT.md uses the installer"
check "skills/new-project/SKILL.md" "install.sh" "new-project uses the installer"
check "hooks/README.md" "install.sh" "hooks README documents the installer"
check "hooks/README.md" "block-dangerous-commands" "hooks README documents the dangerous-commands hook"

check "hooks/README.md" "rm-scope-guard" "hooks README documents the rm scope guard"
check "hooks/README.md" "worktree-exit-offer" "hooks README documents the worktree pair"
check "hooks/README.md" "check-new-comments" "hooks README documents the comment guard"
check "hooks/README.md" "check-em-dash" "hooks README documents the em-dash guard"
check "hooks/README.md" "file-size.conf" "hooks README documents per-project size thresholds"
check README.md "rm-scope-guard" "README lists the rm scope guard"
check README.md "with-comment-guard" "README names the comment-guard flag"
check install.sh "with-em-dash-guard" "installer offers the em-dash flag"
check "hooks/hooks.json" "worktree-exit-offer" "plugin wires the Stop hook"
check "hooks/hooks.json" "rm-scope-guard" "plugin wires the rm scope guard"
check "templates/CLAUDE.md" "Verify a problem before reporting it" "CLAUDE template carries the verify rule"
check "templates/CLAUDE.md" "Dispatching subagents" "CLAUDE template carries the subagent rules"
check "templates/CLAUDE.md" "One worker per worktree" "CLAUDE template carries the worktree rule"
check "templates/CLAUDE.md" "Never commit internal documents" "CLAUDE template carries the public-repo rule"
check "templates/CLAUDE.md" "blocked by a classifier" "CLAUDE template carries the classifier rule"

check "templates/eslint.shadcn.mjs" "@shadcn/lint" "shadcn fragment imports the plugin"
check "skills/new-project/SKILL.md" "eslint.shadcn.mjs" "new-project offers the shadcn fragment"
check AGENT.md "eslint.shadcn.mjs" "AGENT.md offers the shadcn fragment"
check "skills/adopt-project/SKILL.md" "eslint.shadcn.mjs" "adopt-project offers the shadcn fragment"
check ADOPT.md "eslint.shadcn.mjs" "ADOPT.md offers the shadcn fragment"
check "guides/lint-rules-for-ai.md" "eslint.shadcn.mjs" "lint guide documents the shadcn fragment"
check README.md "eslint.shadcn.mjs" "README lists the shadcn fragment"

check "skills/test-audit/SKILL.md" "find-test-only-exports.py" "test-audit points at its finder"
check "skills/test-audit/SKILL.md" "ledger-template.md" "test-audit points at its ledger template"
check "skills/new-project/SKILL.md" "reflect test-audit product-critic subagent-dispatch; do" "new-project installs test-audit"
check AGENT.md "reflect test-audit product-critic subagent-dispatch; do" "AGENT.md installs test-audit"
check "skills/adopt-project/SKILL.md" "test-audit,product-critic,subagent-dispatch}" "adopt-project checks for test-audit"
check ADOPT.md "test-audit,product-critic,subagent-dispatch}" "ADOPT.md checks for test-audit"
check "skills/adopt-project/SKILL.md" "Never run it on the adoption branch" "adopt-project keeps the audit off the adoption branch"
check ADOPT.md "Never run it on the adoption branch" "ADOPT.md keeps the audit off the adoption branch"
check "skills/adopt-project/SKILL.md" "test-audit authoring gate" "adopt-project writes the authoring gate rule"
check ADOPT.md "test-audit authoring gate" "ADOPT.md writes the authoring gate rule"
check "skills/new-project/SKILL.md" "test-audit authoring gate" "new-project writes the authoring gate rule"
check README.md "/test-audit" "README lists test-audit"

for skill in "$ROOT"/skills/*/SKILL.md; do
  if grep -q "^user_invocable:" "$skill"; then
    ASSERT_FAILED=1; echo "  user_invocable is not a frontmatter key: $skill"
  fi
done
for skill in commit commit-push-pr new-project adopt-project dep-vuln-update; do
  check "skills/$skill/SKILL.md" "^disable-model-invocation: true" "$skill is user-triggered only"
done
for agent in code-reviewer test-auditor; do
  check "agents/$agent.md" "^tools: Read, Grep, Glob, Bash" "$agent agent is read-only"
  check "agents/$agent.md" "^model: " "$agent agent sets a model"
done
check "skills/test-audit/SKILL.md" "test-auditor" "test-audit uses the test-auditor agent"
check "skills/new-project/SKILL.md" "paths:" "new-project scopes starter-patterns by path"
check "skills/adopt-project/SKILL.md" "paths:" "adopt-project scopes starter-patterns by path"
check ADOPT.md "paths:" "ADOPT.md scopes starter-patterns by path"
check "skills/new-project/SKILL.md" "worktreeinclude" "new-project writes .worktreeinclude"
check "skills/adopt-project/SKILL.md" "@AGENTS.md" "adopt-project imports AGENTS.md"
if [ -e "$ROOT/skills/simplify" ]; then
  ASSERT_FAILED=1; echo "  skills/simplify still ships; use the built-in /simplify"
fi

exit $ASSERT_FAILED
