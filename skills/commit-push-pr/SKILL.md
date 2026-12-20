---
name: commit-push-pr
description: Create a branch, commit, push, and open or update a pull request with a summary and test plan. Use when the user types /commit-push-pr or asks to ship the current work as a PR.
disable-model-invocation: true
allowed-tools: Bash(git checkout -b *) Bash(git add *) Bash(git status *) Bash(git commit *) Bash(git push -u origin HEAD) Bash(git diff *) Bash(git branch *) Bash(git log *) Bash(gh pr create *) Bash(gh pr edit *) Bash(gh pr view *)
---

# Commit, Push, and Open PR

## Context

- Status: !`git status --short --branch`
- Uncommitted diff: !`git diff HEAD || true`
- Current branch: !`git branch --show-current`
- Commits on this branch versus main: !`git log --oneline main..HEAD || true`
- Existing PR: !`gh pr view --json number,url || true`

## Git Safety Protocol

- Never update the git config.
- Never run destructive or irreversible git commands (push --force, hard reset, etc) unless the user explicitly requests them.
- Never skip hooks (--no-verify, --no-gpg-sign, etc) unless the user explicitly requests it.
- Never force push to main or master. Warn the user if they request it.
- Do not commit files that likely contain secrets (.env, credentials.json, etc).
- Never use git commands with the -i flag (like git rebase -i or git add -i) since they require interactive input which is not supported.

## Task

Analyze all changes that will be included in the pull request: look at every commit on the branch versus the default branch (`git diff main...HEAD`, or the repo's default branch), not just the latest commit.

Based on the changes:

### 1. Create branch (if on main/master)
Use the format `username/feature-name`:
```
git checkout -b username/descriptive-feature-name
```

### 2. Create a single commit
Use heredoc syntax for the message:
```
git commit -m "$(cat <<'EOF'
Commit message here.
EOF
)"
```
- Follow the repo's commit message style (check `git log --oneline -10`)
- Focus on "why" not "what"
- Keep it concise (1-2 sentences)

### 3. Push the branch
```
git push -u origin HEAD
```

### 4. Create or update PR
Check whether a PR already exists (from the `gh pr view` output above).

**If PR exists**, update it:
```
gh pr edit --title "Short title" --body "$(cat <<'EOF'
## Summary
<1-3 bullet points>

## Test plan
- [ ] Test item 1
- [ ] Test item 2
EOF
)"
```

**If no PR**, create one:
```
gh pr create --title "Short, descriptive title" --body "$(cat <<'EOF'
## Summary
<1-3 bullet points>

## Test plan
- [ ] Test item 1
- [ ] Test item 2
EOF
)"
```

**Rules:**
- Keep PR titles under 70 characters. Use the body for details.
- Summary should be 1-3 bullet points covering what changed and why.
- Test plan should be a checklist of verification steps.

### 5. Return the PR URL

Do all of the above in a single message using multiple tool calls. Return the PR URL when done.
