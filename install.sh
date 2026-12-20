#!/bin/bash

set -eu

usage() {
  cat <<'EOF'
Idempotent installer: copies the agent-starter hooks into <claude-dir>/hooks and
merges their wiring into <claude-dir>/settings.json with jq. Safe to re-run:
unrelated entries are preserved, and each managed hook is replaced in place so an
older wiring of the same script (unquoted paths, the three separate post-edit
entries, /loop review on UserPromptSubmit) is upgraded rather than duplicated.

Usage: ./install.sh [--claude-dir DIR] [--with-read-guard]
                    [--with-comment-guard] [--with-em-dash-guard]
                    [--with-dep-vuln-gate] [--with-claude-md-nudge]

  --claude-dir DIR       target Claude config dir (default: ~/.claude)
  --with-read-guard      also wire track-reads + require-read-before-edit.
                         track-reads also records @-mentioned files from each
                         prompt (UserPromptSubmit), since no tool call fires for
                         them. Recent Claude Code versions enforce
                         read-before-edit natively, so this pair is off by
                         default.
  --with-comment-guard   also wire check-new-comments, which blocks any edit
                         that adds a comment or docstring. Off by default: it
                         is a house style, not a correctness rule.
  --with-em-dash-guard   also wire check-em-dash, which blocks em dashes in
                         .md / .mdx / .markdown files. Off by default, same
                         reason.
  --with-dep-vuln-gate   also wire the dep-vuln-update scan on git commit and
                         PR/MR creation. Never blocks. Off by default: it needs
                         osv-scanner on PATH and queries the OSV.dev API.
  --with-claude-md-nudge also wire suggest-claude-md-update on Stop: once per
                         session, after the guardrails fire 3+ times, Claude
                         proposes CLAUDE.md lines for approval. Off by default:
                         it adds a turn to the sessions it fires in.
EOF
}

CLAUDE_DIR="$HOME/.claude"
READ_GUARD=0
COMMENT_GUARD=0
EM_DASH_GUARD=0
DEP_VULN_GATE=0
CLAUDE_MD_NUDGE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --claude-dir) CLAUDE_DIR="${2:?--claude-dir needs a path}"; shift 2 ;;
    --with-read-guard) READ_GUARD=1; shift ;;
    --with-comment-guard) COMMENT_GUARD=1; shift ;;
    --with-em-dash-guard) EM_DASH_GUARD=1; shift ;;
    --with-dep-vuln-gate) DEP_VULN_GATE=1; shift ;;
    --with-claude-md-nudge) CLAUDE_MD_NUDGE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "error: jq is required" >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "error: python3 is required" >&2; exit 1; }

REPO=$(cd "$(dirname "$0")" && pwd)
HOOKS_DST="$CLAUDE_DIR/hooks"

mkdir -p "$HOOKS_DST/lib"
cp "$REPO"/hooks/*.sh "$REPO"/hooks/*.py "$HOOKS_DST/"
cp "$REPO"/hooks/lib/*.sh "$HOOKS_DST/lib/"
if [ "$DEP_VULN_GATE" -eq 1 ]; then
  cp "$REPO/skills/dep-vuln-update/scripts/scan.py" "$HOOKS_DST/dep-vuln-scan.py"
fi
chmod +x "$HOOKS_DST"/*.sh "$HOOKS_DST"/*.py "$HOOKS_DST"/lib/*.sh
if [ -f "$REPO/VERSION" ]; then
  cp "$REPO/VERSION" "$HOOKS_DST/.agent-starter-version"
fi

if [ "$CLAUDE_DIR" = "$HOME/.claude" ]; then
  HQ='$HOME/.claude/hooks'
else
  HQ="$HOOKS_DST"
fi

SETTINGS="$CLAUDE_DIR/settings.json"
if [ ! -f "$SETTINGS" ]; then
  printf '{}\n' > "$SETTINGS"
fi
if ! jq -e . "$SETTINGS" >/dev/null 2>&1; then
  echo "error: $SETTINGS is not valid JSON - fix it before installing" >&2
  exit 1
fi

TMP=$(mktemp)
jq --arg h "$HQ" --argjson guard "$READ_GUARD" \
   --argjson comments "$COMMENT_GUARD" --argjson emdash "$EM_DASH_GUARD" \
   --argjson depvuln "$DEP_VULN_GATE" --argjson nudge "$CLAUDE_MD_NUDGE" '
  def sh($name): "\"" + $h + "/" + $name + "\"";
  def py($name; $rest): "python3 \"" + $h + "/" + $name + "\"" + $rest;
  def hook($cmd; $t; $msg): {type: "command", command: $cmd, timeout: $t, statusMessage: $msg};
  def entry($matcher; $handler): {matcher: $matcher, hooks: [$handler]};
  def bare($handler): {hooks: [$handler]};
  def drop($event; $name):
    if .hooks[$event] then
      .hooks[$event] |= (map(.hooks |= ((. // []) | map(select(((.command? // "") | test("/hooks/" + $name + "(\"| |$)")) | not))))
                         | map(select((.hooks | length) > 0)))
      | if (.hooks[$event] | length) == 0 then del(.hooks[$event]) else . end
    else . end;
  def put($event; $name; $e):
    drop($event; $name)
    | .hooks[$event] = ((.hooks[$event] // []) + [$e]);

  .hooks = (.hooks // {})
  | drop("PostToolUse"; "check-file-size.sh")
  | drop("PostToolUse"; "lint-on-edit.sh")
  | drop("PostToolUse"; "check-silent-errors.sh")
  | drop("UserPromptSubmit"; "suggest-loop-improvements.sh")
  | put("PostToolUse"; "post-edit.sh"; entry("Write|Edit"; hook(sh("post-edit.sh"); 40; "Checking edit...")))
  | put("PreToolUse"; "block-dangerous-commands.sh"; entry("Bash|PowerShell"; hook(sh("block-dangerous-commands.sh"); 3; "Checking command safety...") + {onFailure: "block"}))
  | put("PreToolUse"; "rm-scope-guard.py"; entry("Bash|PowerShell"; hook(py("rm-scope-guard.py"; ""); 5; "Checking delete scope...") + {onFailure: "block"}))
  | put("SessionStart"; "check-codebase-health.sh"; entry("startup"; hook(sh("check-codebase-health.sh") + " ."; 15; "Checking codebase health...")))
  | put("SessionStart"; "worktree-session-prompt.sh"; bare(hook(sh("worktree-session-prompt.sh"); 5; "Checking worktree...")))
  | put("Stop"; "worktree-exit-offer.sh"; bare({type: "command", command: sh("worktree-exit-offer.sh"), timeout: 5}))
  | put("UserPromptExpansion"; "suggest-loop-improvements.sh"; entry("loop"; hook(sh("suggest-loop-improvements.sh"); 10; "Reviewing loop instructions...")))
  | (if $guard == 1 then
       put("PostToolUse"; "track-reads.sh"; entry("Read"; hook(sh("track-reads.sh"); 3; "Tracking reads...")))
     | put("UserPromptSubmit"; "track-reads.sh"; bare(hook(sh("track-reads.sh"); 3; "Tracking @ mentions...")))
     | put("PreToolUse"; "require-read-before-edit.sh"; entry("Edit|Write"; hook(sh("require-read-before-edit.sh"); 3; "Checking read log...")))
     else . end)
  | (if $comments == 1 then
       put("PreToolUse"; "check-new-comments.py"; entry("Write|Edit|MultiEdit"; hook(py("check-new-comments.py"; ""); 10; "Checking for new comments...")))
     else . end)
  | (if $emdash == 1 then
       put("PostToolUse"; "check-em-dash.py"; entry("Write|Edit"; hook(py("check-em-dash.py"; ""); 10; "Checking for em dashes...")))
     else . end)
  | (if $depvuln == 1 then
       put("PreToolUse"; "dep-vuln-scan.py"; entry("Bash"; hook(py("dep-vuln-scan.py"; " --hook"); 90; "Checking dependencies for known vulns...")))
     else . end)
  | (if $nudge == 1 then
       put("Stop"; "suggest-claude-md-update.sh"; bare({type: "command", command: sh("suggest-claude-md-update.sh"), timeout: 10}))
     else . end)
' "$SETTINGS" > "$TMP"
mv "$TMP" "$SETTINGS"

echo "Installed hooks to $HOOKS_DST and wired $SETTINGS"
if [ "$READ_GUARD" -eq 1 ]; then
  echo "Read-guard pair wired (track-reads + require-read-before-edit)"
fi
if [ "$COMMENT_GUARD" -eq 1 ]; then
  echo "Comment guard wired (check-new-comments)"
fi
if [ "$EM_DASH_GUARD" -eq 1 ]; then
  echo "Em-dash guard wired (check-em-dash)"
fi
if [ "$CLAUDE_MD_NUDGE" -eq 1 ]; then
  echo "CLAUDE.md nudge wired (suggest-claude-md-update)"
fi
if [ "$DEP_VULN_GATE" -eq 1 ]; then
  echo "Dep-vuln gate wired (dep-vuln-scan)"
  command -v osv-scanner >/dev/null 2>&1 || echo "note: osv-scanner not on PATH, the gate skips until it is installed"
fi
exit 0
