# Claude Code Hooks Reference

Hooks run shell commands, HTTP requests, MCP tool calls, LLM prompts, or verification agents automatically when Claude Code reaches a point in its lifecycle. This guide is a working summary checked against the official hooks reference (<https://code.claude.com/docs/en/hooks>). When the two disagree, the official page wins.

---

## Where hooks are defined

| Location | Scope | Shareable |
|----------|-------|-----------|
| `~/.claude/settings.json` | All your projects | No |
| `.claude/settings.json` | One project | Yes, commit it |
| `.claude/settings.local.json` | One project | No, gitignored |
| Managed policy settings | Organization-wide | Yes, admin-controlled |
| Plugin `hooks/hooks.json` | While the plugin is enabled | Yes, ships with the plugin |
| Skill frontmatter (`hooks:`) | While the skill is active | Yes |
| Subagent frontmatter (`hooks:`) | While that subagent runs | Yes |

Hook entries merge across settings levels. There is no priority order in which one level overrides another: user, project, and local settings add their hooks to the managed ones, and `disableAllHooks` set outside managed settings cannot turn managed hooks off. If the same handler is defined in more than one settings file it runs once. A plugin's or skill's copy of the same handler stays separate.

When an event fires, every matching hook runs in parallel. Two hooks on the same event cannot rely on running in order, and they will race if one of them rewrites the file the other reads. Put steps that depend on each other into one script. This repo does that with `hooks/post-edit.sh`, which runs the linter, then the file-size check, then the silent-error check in sequence.

Hooks from settings, managed settings, and plugins also run inside subagents. The input then carries `agent_id` and `agent_type`.

---

## Configuration format

```json
{
  "hooks": {
    "<EventName>": [
      {
        "matcher": "<optional filter>",
        "hooks": [
          { "type": "command", "command": "..." }
        ]
      }
    ]
  }
}
```

### Handler types

| `type` | What it does | Required fields |
|--------|--------------|-----------------|
| `command` | Runs a program. Input arrives as JSON on stdin | `command` |
| `http` | POSTs the input JSON to a URL | `url` |
| `mcp_tool` | Calls a tool on a configured MCP server | `server`, `tool` |
| `prompt` | Single-turn LLM evaluation | `prompt` |
| `agent` | Multi-turn subagent with Read, Grep, Glob (experimental) | `prompt` |

`prompt` and `agent` hooks are supported on a subset of events: `PermissionDenied`, `PostToolBatch`, `PostToolUse`, `PostToolUseFailure`, `PreToolUse`, `Stop`, `SubagentStop`, `TaskCompleted`, `TaskCreated`, `TeammateIdle`, `UserPromptExpansion`, `UserPromptSubmit`. `PermissionRequest` accepts `prompt` but skips `agent`. Every other event takes `command`, `http`, and `mcp_tool` only.

### Fields on every handler

| Field | Meaning |
|-------|---------|
| `if` | One permission rule, for example `"Bash(git push*)"` or `"Edit(*.ts)"`. Evaluated only on `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionRequest`, `PermissionDenied`, and `PreSkillShellCommand`. On any other event a hook with `if` set never runs. It holds exactly one rule: no `&&`, `||`, or list |
| `timeout` | Seconds before the hook is canceled. Defaults below |
| `statusMessage` | Spinner text while the hook runs |
| `once` | Remove the hook after its first successful run. Honored only for hooks declared in skill frontmatter. Ignored in settings files and agent frontmatter |
| `onFailure` | `"continue"` or `"block"`: whether the triggering action goes ahead when the hook fails or times out. Needs Claude Code v2.1.295 or later. On `mcp_tool` hooks, v2.1.328 or later |

### Extra fields on `command` hooks

| Field | Meaning |
|-------|---------|
| `command` | Shell form: a command string for `sh -c`. Exec form (when `args` is set): the executable to spawn |
| `args` | Argument list. When present the program is spawned directly, with no shell, and each element is one argument exactly as written |
| `async` | Run in the background without blocking. Cannot block or control Claude, because the action it would control has already happened. `command` hooks only |
| `asyncRewake` | Run in the background and wake Claude when the hook exits 2. Stderr (or stdout if stderr is empty) reaches Claude as a system reminder |
| `shell` | `"bash"` or `"powershell"`. Ignored when `args` is set |

```json
{
  "type": "command",
  "command": "${CLAUDE_PROJECT_DIR}/.claude/hooks/check.sh",
  "args": [],
  "timeout": 30,
  "onFailure": "block",
  "statusMessage": "Checking..."
}
```

### Extra fields on other handlers

- `http`: `url`, `headers` (values interpolate `$VAR` or `${VAR}` only for variables listed in `allowedEnvVars`), `allowedEnvVars`. The response body uses the same JSON output format as command hooks. A non-2xx status, a connection failure, or a plain-text body is a non-blocking error unless `onFailure` is `"block"`.
- `mcp_tool`: `server`, `tool`, `input`. String values in `input` support `${path}` substitution from the hook's JSON input, for example `"${tool_input.file_path}"`. To block or add context, the tool returns a single text item containing only a JSON output object. `isError: true` is a non-blocking error.
- `prompt` and `agent`: `prompt` (use `$ARGUMENTS` for the hook input JSON; if it is absent the input is appended), optional `model`, `timeout`. `prompt` also takes `continueOnBlock`. Omit `model` to use the model Claude Code uses for background work.

```json
{
  "type": "prompt",
  "prompt": "Does this change touch secrets? $ARGUMENTS",
  "timeout": 30
}
```

```json
{
  "type": "http",
  "url": "https://hooks.example.com/claude",
  "headers": { "Authorization": "Bearer $MY_TOKEN" },
  "allowedEnvVars": ["MY_TOKEN"],
  "timeout": 10
}
```

### Default timeouts

| Handler | Default |
|---------|---------|
| `command`, `http`, `mcp_tool` | 600 seconds |
| `prompt` | 30 seconds |
| `agent` | 60 seconds |

Event overrides: `UserPromptSubmit`, `Interrupt`, `PreModelSwitch`, and `PostModelSwitch` default to 30 seconds. `MessageDisplay` defaults to 10 seconds. `SessionEnd` hooks share a 1.5-second budget, so keep them tiny.

A hook that times out is canceled and its output discarded, except an `async` command hook already running in the background. On `PreToolUse`, a timed-out or crashed hook does not block the call: the call falls through to the normal permission flow. Set `"onFailure": "block"` on every hook that enforces a policy.

### Exec form and shell form

A command hook runs in exec form when `args` is present and in shell form when it is absent. Prefer exec form for any hook that references a path placeholder, because no quoting is involved:

```json
{ "type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/hooks/post-edit.sh", "args": [] }
```

```json
{ "type": "command", "command": "python3", "args": ["${CLAUDE_PLUGIN_ROOT}/hooks/rm-scope-guard.py"] }
```

In shell form, wrap each placeholder in double quotes so a path with spaces survives:

```json
{ "type": "command", "command": "\"${CLAUDE_PROJECT_DIR}\"/.claude/hooks/check.sh" }
```

`${CLAUDE_PROJECT_DIR}`, `${CLAUDE_PLUGIN_ROOT}`, and `${CLAUDE_PLUGIN_DATA}` are substituted into `command` and into each `args` element. In exec form `command` must resolve to a real executable, not a shell string with arguments.

---

## All 35 events

### Tool events
| Event | Matcher filters | Description |
|-------|-----------------|-------------|
| `PreToolUse` | tool name | Before a tool call. Can block it |
| `PermissionRequest` | tool name | When a permission dialog is about to show |
| `PermissionDenied` | tool name | After auto mode denies a call |
| `PostToolUse` | tool name | After a tool call succeeds |
| `PostToolUseFailure` | tool name | After a tool call fails |
| `PostToolBatch` | none | After a batch of parallel tool calls resolves, before the next model call |
| `PreSkillShellCommand` | `Bash`, `PowerShell` | Before a skill's injected shell command runs. Can block it |

### Session and turn events
| Event | Matcher filters | Description |
|-------|-----------------|-------------|
| `SessionStart` | `startup`, `resume`, `clear`, `compact`, `fork` | Session begins or resumes |
| `Setup` | `init`, `maintenance` | Launch with `--init-only`, or `--init` / `--maintenance` under `-p` |
| `SessionEnd` | `clear`, `resume`, `logout`, `prompt_input_exit`, `other` | Session ends |
| `UserPromptSubmit` | none | A prompt is submitted, before Claude processes it |
| `UserPromptExpansion` | command name | A typed `/command` expands into a prompt. Can block the expansion |
| `Stop` | none | Claude finishes responding |
| `StopFailure` | error type: `rate_limit`, `authentication_failed`, `oauth_org_not_allowed`, `account_on_hold`, `billing_error`, `invalid_request`, `model_not_found`, `server_error`, `max_output_tokens`, `cloud_credential_error`, `unknown` | Turn ends on an API error |
| `Interrupt` | `user`, `session`, `system` | An interrupt ends the turn |
| `MessageDisplay` | none | While assistant message text is displayed |

### Agent and task events
| Event | Matcher filters | Description |
|-------|-----------------|-------------|
| `SubagentStart` | agent type | Subagent spawned |
| `SubagentStop` | agent type | Subagent finishes |
| `TaskCreated` | none | A task is being created |
| `TaskCompleted` | none | A task is being marked complete |
| `TeammateIdle` | none | An agent-team teammate is about to go idle |

### Context, config, and environment events
| Event | Matcher filters | Description |
|-------|-----------------|-------------|
| `PreCompact` | `manual`, `auto` | Before compaction. Can block it |
| `PostCompact` | `manual`, `auto` | After compaction |
| `InstructionsLoaded` | `session_start`, `nested_traversal`, `path_glob_match`, `include`, `compact` | A CLAUDE.md or rules file is loaded |
| `ConfigChange` | `user_settings`, `project_settings`, `local_settings`, `policy_settings`, `skills` | A config file changes mid-session |
| `CwdChanged` | none | Working directory changes |
| `DirectoryAdded` | `slash_command`, `register_repo_root` | A directory is added with `/add-dir` or the SDK |
| `FileChanged` | literal filenames to watch | A watched file changes on disk |
| `WorktreeCreate` | none | A worktree is being created. Replaces default git behavior |
| `WorktreeRemove` | none | A hook-created worktree is being removed |

### Model, MCP, and notification events
| Event | Matcher filters | Description |
|-------|-----------------|-------------|
| `PreModelSwitch` | canonical model name, such as `claude-opus-5` | Before a requested model switch. Can block it. A hook canceled at its timeout blocks the switch |
| `PostModelSwitch` | canonical model name | After the session's model changes |
| `Elicitation` | MCP server name | An MCP server asks for user input |
| `ElicitationResult` | MCP server name | After the user responds, before the response goes back |
| `Notification` | `permission_prompt`, `idle_prompt`, `auth_success`, `elicitation_dialog`, `agent_needs_input`, `agent_completed`, `plugin_notification`, and others listed in the official reference | Claude Code sends a notification |

### Matcher rules

- `"*"`, `""`, or an omitted matcher matches everything.
- A matcher made only of letters, digits, `_`, `-`, spaces, `,`, and `|` is an exact string or a list of exact strings separated by `|` or `,`. `Edit|Write` matches those two tools and nothing else.
- Any other character makes it an unanchored JavaScript regular expression. `Edit.*` matches both `Edit` and `NotebookEdit`; write `^Edit$` for a whole-string match.
- `FileChanged` and `StopFailure` use a narrower exact set: letters, digits, `_`, and `|` only. A hyphen, space, or comma moves the matcher onto the regex path, and only `|` separates alternatives.
- `FileChanged` does not treat the matcher as a regex filename pattern. The value is split on `|` and each piece is registered as a literal filename in the working directory, so `.envrc|.env` watches exactly those two files and `^\.env` would watch a file literally named `^\.env`. When a watched file changes, the same value then filters which hook groups run, against the file's basename.
- To cover both the Bash and PowerShell tools, match `Bash|PowerShell`. A `Bash` matcher also fires for commands started by the Monitor tool.
- Write file-edit matchers as `Edit|Write`. A matcher of `Write` alone misses every `Edit`.

---

## Hook input: JSON on stdin

A `command` hook receives its input as one JSON object on stdin. There is no `$ARGUMENTS` variable for command hooks. A script that reads only `$ARGUMENTS` exits 0 on every real invocation: it looks installed and enforces nothing. `$ARGUMENTS` exists only inside a `prompt` or `agent` hook's `prompt` string, where Claude Code substitutes the input JSON before sending it to the model.

```json
{
  "session_id": "abc123",
  "transcript_path": "/home/user/.claude/projects/.../transcript.jsonl",
  "cwd": "/home/user/my-project",
  "permission_mode": "default",
  "hook_event_name": "PreToolUse",
  "tool_name": "Bash",
  "tool_input": { "command": "npm test" },
  "tool_use_id": "toolu_01ABC123"
}
```

The tool's own arguments are nested under `.tool_input`, so read `.tool_input.file_path` and `.tool_input.command`.

```bash
COMMAND=$(jq -r '.tool_input.command // empty')
```

### Environment variables

A hook inherits Claude Code's environment, not the environment of any command Claude runs. A variable Claude sets inside a Bash command is invisible to the hook.

| Variable | Where it is set |
|----------|-----------------|
| `CLAUDE_PROJECT_DIR` | The directory the session started in. Stays there after Claude enters a worktree |
| `CLAUDE_PLUGIN_ROOT`, `CLAUDE_PLUGIN_DATA` | Plugin hooks only. Not set for hooks in a settings file |
| `CLAUDE_ENV_FILE` | `SessionStart`, `Setup`, `CwdChanged`, and `FileChanged` hooks only, and not in PowerShell hooks. Append `export NAME=value` lines to persist variables into the shell commands Claude runs later |
| `CLAUDE_EFFORT` | The current effort level (`low`, `medium`, `high`, `xhigh`, `max`) on events with a tool-use context |
| `CLAUDE_CODE_REMOTE` | `"true"` in remote web environments. Not set in the local CLI |
| `CLAUDE_CODE_BRIDGE_SESSION_ID` | The Remote Control session ID, while a Remote Control connection is active |

`$VAR` interpolation in `http` headers applies only to variables listed in `allowedEnvVars`.

### `cwd` versus `CLAUDE_PROJECT_DIR`

`CLAUDE_PROJECT_DIR` is the directory the session started in, and it stays there when Claude enters a worktree. The `cwd` field in the input JSON follows Claude: it becomes the worktree root after Claude enters a worktree, and the new directory after a `cd`. A hook that needs to know where Claude is working must read `cwd`. A hook that uses `cwd` as a safety boundary has the opposite problem, because `cd ..` widens it. Bound safety checks by `CLAUDE_PROJECT_DIR`, and allow a worktree of the same repository only after confirming that its `git rev-parse --git-common-dir` matches the project's. `hooks/rm-scope-guard.py` does this.

---

## Hook output

### Exit codes

| Exit code | Meaning |
|-----------|---------|
| 0 | Success. Claude Code reads any JSON printed on stdout and applies it |
| 2 | Blocking error on events that can block. Stderr is the reason |
| Any other | Non-blocking error. The action proceeds, unless the hook has `"onFailure": "block"` |

Stderr from a hook that exits 0 is never shown to Claude. It is visible only in debug logging. A hook that wants Claude to see a warning must print JSON with `additionalContext` (or, on `SessionStart`, `UserPromptSubmit`, `UserPromptExpansion`, and `PostModelSwitch`, plain text on stdout).

What exit 2 does depends on the event:

| Event | Exit 2 |
|-------|--------|
| `PreToolUse` | Blocks the tool call |
| `UserPromptSubmit`, `UserPromptExpansion` | Blocks the prompt or expansion |
| `PreSkillShellCommand` | Blocks the command |
| `Stop`, `SubagentStop` | Prevents stopping, so the conversation continues |
| `TeammateIdle`, `TaskCompleted` | Keeps the teammate working, or the task open |
| `TaskCreated` | Rolls the task creation back |
| `ConfigChange` | Blocks the reload (except `policy_settings`) |
| `PostToolBatch` | Stops the agentic loop before the next model call |
| `PreCompact`, `PreModelSwitch`, `Elicitation`, `ElicitationResult` | Blocks the action |
| `WorktreeCreate`, `WorktreeRemove` | Any non-zero exit fails the operation |
| `PostToolUse`, `PostToolUseFailure` | Does not block. The tool already ran. Stderr is shown to Claude |
| `SessionStart`, `SubagentStart`, `SessionEnd`, `CwdChanged`, `FileChanged`, `PostCompact`, `PostModelSwitch` | Does not block. Stderr is shown to the user only |
| `PermissionRequest` | Not read as a decision. Return a `decision` object instead |
| `PermissionDenied`, `Notification`, `Setup`, `InstructionsLoaded`, `StopFailure`, `Interrupt`, `MessageDisplay` | Ignored |

So a `PostToolUse` hook cannot undo or block a write. Exit 2 there flags the result to Claude after the fact. Use `PreToolUse` when the write must be prevented.

Exit 1 without valid JSON is a non-blocking error. To enforce a policy, use exit 2, and add `"onFailure": "block"` so a crash or a timeout also blocks.

### JSON output

To control behavior with structure instead of exit codes, exit 0 and print exactly one JSON object on stdout, with nothing else around it. Choose one approach per hook: exit codes alone, or exit 0 plus JSON.

Universal fields:

| Field | Meaning |
|-------|---------|
| `continue` | `false` ends Claude's turn after the hook runs. It does not block a `PreToolUse` call; also return `permissionDecision: "deny"` for that |
| `stopReason` | Message shown when `continue` is `false` |
| `systemMessage` | Warning shown to the user |
| `terminalSequence` | An allowlisted terminal escape (title, notification, bell) for Claude Code to emit |

Event-specific decisions:

| Events | Pattern |
|--------|---------|
| `UserPromptSubmit`, `UserPromptExpansion`, `PostToolUse`, `PostToolUseFailure`, `PostToolBatch`, `Stop`, `SubagentStop`, `ConfigChange`, `PreCompact` | Top-level `"decision": "block"` with `"reason"` |
| `PreToolUse` | `hookSpecificOutput` with `permissionDecision` and `permissionDecisionReason` |
| `PreModelSwitch`, `PreSkillShellCommand` | `hookSpecificOutput` permission fields, or top-level `decision` |
| `PermissionRequest` | `hookSpecificOutput.decision.behavior` (`allow` or `deny`) |
| `SessionStart`, `SubagentStart`, `PostModelSwitch` | Context only, through `hookSpecificOutput.additionalContext` |

`PreToolUse` returns its decision inside `hookSpecificOutput`:

```json
{
  "hookSpecificOutput": {
    "hookEventName": "PreToolUse",
    "permissionDecision": "deny",
    "permissionDecisionReason": "Writes to .env are not allowed",
    "updatedInput": { "file_path": "src/safe.ts" },
    "additionalContext": "Use the config module instead."
  }
}
```

- `permissionDecision` is `allow`, `deny`, `ask`, or `defer`. `defer` ends the turn so the call can be resumed, and needs non-interactive mode (`-p`). Deny and ask rules are still evaluated whatever the hook returns. Across several hooks, precedence is `deny`, then `defer`, then `ask`, then `allow`.
- `updatedInput` replaces the entire input object, so include unchanged fields too.
- The top-level `decision` and `reason` fields are deprecated on `PreToolUse`. `approve` and `block` map to `allow` and `deny`.

### Add context for Claude

`additionalContext` inside `hookSpecificOutput` puts a string into Claude's context, wrapped as a system reminder at the point where the hook fired. `hookEventName` must be set to the event name. It is accepted by `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `UserPromptSubmit`, `UserPromptExpansion`, `SessionStart`, `SubagentStart`, `PostModelSwitch`, `Stop`, and `SubagentStop`, among others. When several hooks return it for one event, Claude receives all of the values. Text from a hook, including `additionalContext`, `systemMessage`, and plain stdout, is capped at 10,000 characters.

```json
{
  "hookSpecificOutput": {
    "hookEventName": "PostToolUse",
    "additionalContext": "src/big.ts is 250 lines. Consider splitting it."
  }
}
```

This is how the hooks in this repo surface warnings: stderr with exit 0 reaches nobody, `additionalContext` with exit 0 reaches Claude.

### Stop hooks

`Stop` and `SubagentStop` hooks return `"decision": "block"` with a `reason` to keep Claude working, or `hookSpecificOutput.additionalContext` for non-error feedback that also continues the conversation. The input carries `stop_hook_active`, which is `true` when Claude Code is already continuing because of a stop hook. Check it, or a hook that blocks on a condition that can never resolve will loop:

```bash
INPUT=$(cat)
[ "$(printf '%s' "$INPUT" | jq -r '.stop_hook_active')" = "true" ] && exit 0
```

Claude Code also caps consecutive stop-hook continuations at 8, after which it overrides the next block and ends the turn. The count resets each time Claude calls a tool. Raise the cap with `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`.

### Prompt and agent hook responses

The model behind a `prompt` or `agent` hook must answer with JSON of this shape, not with `decision`:

```json
{ "ok": true }
```

```json
{ "ok": false, "reason": "Explanation shown to Claude" }
```

`reason` is required when `ok` is `false`. A `prompt` hook may also return `"impossible": true` with `ok: false`, which on `Stop` and `SubagentStop` lets the turn end instead of feeding the reason back. What `ok: false` does depends on the event:

- `Stop`, `SubagentStop`: the reason goes back to Claude and the turn continues.
- `PreToolUse`: the call is denied and the turn ends with the reason shown as a warning. With `continueOnBlock: true` the reason is returned to Claude as the tool error instead.
- `PostToolUse`: the turn ends by default. `continueOnBlock: true` feeds the reason back and continues.
- `UserPromptSubmit`, `UserPromptExpansion`, `PostToolBatch`: the turn ends with the reason as a warning.
- `PostToolUseFailure`, `TaskCreated`: the reason goes back to Claude as a tool error and the turn continues.
- `PermissionRequest`, `PermissionDenied`: no effect. Use a command hook.

An `agent` hook treats `ok: false` the way a `prompt` hook with `continueOnBlock: true` does. Agent hooks run in `dontAsk` mode, so a command that needs approval is denied unless an allow rule covers it.

---

## Filtering with `if`

`if` narrows a handler within a matcher group. For Bash patterns, each subcommand of a compound command is checked, leading `VAR=value` assignments are stripped, and commands inside `$()` and backticks are checked too. A pattern that names more than the command, such as `Bash(git push *)`, runs the hook anyway when the command contains `$()`, backticks, or `$VAR`. When Claude Code cannot split the command, the hook runs without the filter, so `if` is a best-effort optimization, not an enforcement boundary.

Two consequences:

- `Bash(git *)` can never match a command like `rm -rf /`, so it cannot gate a pattern list that is not about git.
- A guard for a command family should not use `if` at all when wrappers like `sudo rm` or `/bin/rm` must be caught. Match the tool and do the string work in the script.

---

## Practical examples

### Lint after every file edit
```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PROJECT_DIR}/.claude/hooks/lint.sh",
            "args": [],
            "timeout": 30,
            "statusMessage": "Linting..."
          }
        ]
      }
    ]
  }
}
```

```bash
#!/bin/bash
FILE=$(jq -r '.tool_input.file_path // empty')
[ -f "$FILE" ] || exit 0
OUT=$(eslint --fix "$FILE" 2>&1) && exit 0
printf '%s\n' "$OUT" >&2
exit 2
```

The edit already happened, so exit 2 here tells Claude what is wrong; it does not undo the write.

### Block dangerous git commands
```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash|PowerShell",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PROJECT_DIR}/.claude/hooks/block-dangerous.sh",
            "args": [],
            "timeout": 3,
            "onFailure": "block"
          }
        ]
      }
    ]
  }
}
```

```bash
#!/bin/bash
CMD=$(jq -r '.tool_input.command // empty')
printf '%s' "$CMD" | grep -qE 'git[[:space:]]+(push[^|;&]*--force|reset[[:space:]]+--hard)' || exit 0
echo "Blocked: destructive git command. Ask the developer to run it." >&2
exit 2
```

The script does the matching because `if` filters are best effort. `"onFailure": "block"` makes a missing or crashing script block the call instead of letting everything through.

### LLM review before Bash
```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "prompt",
            "prompt": "Security review this shell command. Check for secret leaks, destructive operations, network exfiltration, and privilege escalation. Input: $ARGUMENTS. Answer with JSON only: {\"ok\": true} to allow, or {\"ok\": false, \"reason\": \"...\"} to deny.",
            "continueOnBlock": true,
            "timeout": 15
          }
        ]
      }
    ]
  }
}
```

### Agent verification before Claude stops
```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "agent",
            "prompt": "Verify that the unit tests pass. Run the suite and check the results. $ARGUMENTS",
            "timeout": 120,
            "statusMessage": "Verifying..."
          }
        ]
      }
    ]
  }
}
```

Add an allow rule such as `Bash(npm test *)`, since agent hooks run in `dontAsk` mode.

### Protect files from edits
```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PROJECT_DIR}/.claude/hooks/protect-files.sh",
            "args": [],
            "onFailure": "block"
          }
        ]
      }
    ]
  }
}
```

```bash
#!/bin/bash
FILE=$(jq -r '.tool_input.file_path // empty')
printf '%s' "$FILE" | grep -qE '(package-lock\.json|\.env|secrets)' || exit 0
jq -nc '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",permissionDecisionReason:"Protected file"}}'
```

### Run tests after a test file is written
```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PROJECT_DIR}/.claude/hooks/run-tests.sh",
            "args": [],
            "timeout": 60,
            "statusMessage": "Running tests..."
          }
        ]
      }
    ]
  }
}
```

```bash
#!/bin/bash
FILE=$(jq -r '.tool_input.file_path // empty')
case "$FILE" in
  *.test.*) ;;
  *) exit 0 ;;
esac
OUT=$(npm test -- --bail 2>&1) && exit 0
jq -nc --arg o "$OUT" '{hookSpecificOutput:{hookEventName:"PostToolUse",additionalContext:$o}}'
```

Do not append `|| exit 0` after the test command: it turns every failure into a pass.

### Slack notification on session end
```json
{
  "hooks": {
    "SessionEnd": [
      {
        "hooks": [
          {
            "type": "http",
            "url": "https://hooks.slack.com/services/T00/B00/xxx",
            "headers": { "Content-Type": "application/json" },
            "timeout": 1
          }
        ]
      }
    ]
  }
}
```

`SessionEnd` hooks share a 1.5-second budget, so keep the timeout well under it.

### Desktop notification on a rate limit
```json
{
  "hooks": {
    "StopFailure": [
      {
        "matcher": "rate_limit",
        "hooks": [
          {
            "type": "command",
            "command": "osascript",
            "args": ["-e", "display notification \"Claude hit a rate limit\" with title \"Claude Code\""],
            "async": true
          }
        ]
      }
    ]
  }
}
```

### Block silent error patterns in code

The repo ships this as `hooks/check-silent-errors.sh`. It scans the edited file for bare `except:`, `except` followed only by `pass`, `continue`, or `...`, empty `catch {}`, and `catch` blocks whose only body is `console.log`. A site is exempted with `# silent-ok` (Python) or `// silent-ok` (JS and TS). It runs as the third step of `hooks/post-edit.sh`, on `Edit|Write`:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PLUGIN_ROOT}/hooks/post-edit.sh",
            "args": [],
            "timeout": 40,
            "statusMessage": "Checking edit..."
          }
        ]
      }
    ]
  }
}
```

It exits 2 with the violations on stderr, so Claude sees them. The write has already happened by then: the hook flags it, it cannot refuse it.

Pair it with a CLAUDE.md rule to also fix existing silent errors when touching old files:

```markdown
### Development Rules
- **No silent errors** - when editing any file, also fix existing silent error
  patterns (bare `except:`, `except: pass`, empty `catch {}`). Every exception
  handler must log with context and either re-raise or return a sentinel.
  Add `# silent-ok` only for genuinely intentional cases.
```

### Reload environment when `.envrc` changes
```json
{
  "hooks": {
    "FileChanged": [
      {
        "matcher": ".envrc|.env",
        "hooks": [
          {
            "type": "command",
            "command": "${CLAUDE_PROJECT_DIR}/.claude/hooks/reload-env.sh",
            "args": [],
            "timeout": 10
          }
        ]
      }
    ]
  }
}
```

```bash
#!/bin/bash
[ -n "${CLAUDE_ENV_FILE:-}" ] || exit 0
BEFORE=$(export -p | sort)
eval "$(direnv export bash 2>/dev/null)"
AFTER=$(export -p | sort)
comm -13 <(printf '%s\n' "$BEFORE") <(printf '%s\n' "$AFTER") >> "$CLAUDE_ENV_FILE"
```

`FileChanged` is one of the four events that receive `CLAUDE_ENV_FILE`. Variables appended there reach the shell commands Claude runs afterward. Writing the data to a file in `/tmp` does nothing, because no part of Claude Code reads it.

---

## Debugging

- Start with `claude --debug-file <path>` and read the log for each hook's command, exit status, and stderr. Stderr from a hook that exited 0 appears only there.
- A `<hook name> hook failed` notice in the transcript means a non-blocking error: the action went ahead.
- A shell profile that echoes text at startup can corrupt JSON output, so print nothing but the JSON object on stdout.
- A script that starts a background process must redirect that process's stdout and stderr, or the hook can take up to 10 seconds to finish after its own process exits.

For the hooks this repo ships, the wiring, and the opt-in flags, see `hooks/README.md`.
