#!/bin/bash
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tests/lib/assert.sh"

AUDIT="$ROOT/skills/adopt-project/scripts/harness_audit.py"
PY=$(command -v python3)
GIT_DIR_BIN=$(dirname "$(command -v git)")
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

REPO="$WORK/repo"
mkdir -p "$REPO/src" "$REPO/svc" "$REPO/web/dist/assets" "$REPO/docs/assets" "$REPO/Assets/Art"
for i in $(seq 1 12); do printf 'export const a%s = 1\n' "$i" > "$REPO/src/m$i.ts"; done
for i in $(seq 1 11); do printf 'x = %s\n' "$i" > "$REPO/svc/m$i.py"; done
for i in 1 2 3; do printf 'print(%s)\n' "$i" > "$REPO/svc/tool$i.rb"; done
for i in $(seq 1 15); do printf 'x\n' > "$REPO/web/dist/assets/chunk$i.js"; done
printf 'x\n' > "$REPO/docs/assets/bundle.min.js"
printf 'x\n' > "$REPO/docs/assets/bundle.min.js.map"
for i in 1 2 3 4; do printf 'guid: %s\n' "$i" > "$REPO/Assets/Art/m$i.meta"; done
printf 'lock\n' > "$REPO/pnpm-lock.yaml"
git -C "$REPO" init -q
git -C "$REPO" add -A

FAKEBIN="$WORK/bin"
mkdir -p "$FAKEBIN"
printf '#!/bin/sh\n' > "$FAKEBIN/pyright-langserver"
chmod +x "$FAKEBIN/pyright-langserver"

OUT=$(PATH="$FAKEBIN:$GIT_DIR_BIN:/usr/bin:/bin" "$PY" -I "$AUDIT" "$REPO")
plugin() { printf '%s' "$OUT" | jq -r --arg p "$1" ".languages[] | select(.plugin == \$p) | $2"; }
deny() { printf '%s' "$OUT" | jq -r --arg r "$1" ".deny[] | select(.rule == \$r) | .files"; }

assert_eq 12 "$(plugin typescript-lsp .files)" "typescript files counted, dist chunks excluded"
assert_eq false "$(plugin typescript-lsp .binary_on_path)" "missing typescript-language-server reported"
assert_eq typescript-language-server "$(plugin typescript-lsp .binary)" "typescript binary named"
assert_eq true "$(plugin pyright-lsp .binary_on_path)" "pyright-langserver found on PATH"
assert_eq "" "$(plugin ruby-lsp .files)" "a language under the file floor is not proposed"

assert_eq 15 "$(deny 'Read(/web/dist/**)')" "build output directory proposed as one rule"
assert_eq 1 "$(deny 'Read(/**/*.min.js)')" "minified bundles proposed by suffix"
assert_eq 1 "$(deny 'Read(/**/*.js.map)')" "source maps proposed by suffix"
assert_eq 4 "$(deny 'Read(/**/*.meta)')" "Unity meta files proposed by suffix"
assert_eq 0 "$(printf '%s' "$OUT" | jq '[.deny[] | select(.rule | test("lock"))] | length')" \
  "lockfiles are never proposed"

assert_eq 1 "$(PATH="$GIT_DIR_BIN:/usr/bin:/bin" "$PY" -I "$AUDIT" "$WORK" >/dev/null 2>&1; echo $?)" \
  "a path outside a git repo fails loudly"

exit $ASSERT_FAILED
