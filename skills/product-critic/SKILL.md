---
name: product-critic
description: Use when asked to act as a product user, walk through / use / try out / critique a web app at a URL, or find gaps between what the UI promises and what it actually does. Symptoms it targets: unwired or dead buttons, actions that go nowhere, missing features a user would expect, inconsistent or incoherent behavior, and mismatches between expected and actual results. Works on any reachable URL. Needs the `agent-browser` CLI installed.
---

# Product Critic

## Overview

Drive a web app as a real product user and judge it against the promises it makes. For every interactive element, decide what a reasonable user would expect it to do **before** you touch it, then compare that to what happens. Report the gaps.

**Two core principles, both non-negotiable:**

1. **Predict before you act.** Write the expected result *before* clicking. An expectation formed after seeing the result is not a prediction: you will rationalize whatever happened as "expected" and miss the defect. The on-screen copy is the spec. A button labeled "Save", a search box that says "search the knowledge base", a menu item: each makes a promise. That promise is your expectation.
2. **Perceive visual + DOM together, always.** Every observation pairs a `screenshot --annotate` (what the user sees) with a `snapshot -i` (every element and its available actions). The screenshot catches what looks wrong; the DOM catches what is clickable and whether it is wired. Neither alone is enough.

The goal is "does this product do what it says, and what is unwired, incoherent, or missing", not a list of reproducible bugs with videos.

## When to use

- "Act as a user and try this app", "walk through / use / critique this product", "does this app do what it claims"
- "Find unwired buttons / dead ends / missing features / expectation gaps"
- Any reachable URL: `http://localhost:3000`, a staging deploy, a public site

**Not for:** pure repro-with-video bug hunting, or auditing source code (this skill only observes the running product in a browser; never read the app's source).

## Setup

| Parameter | Default |
|-----------|---------|
| **Target URL** | _required_ |
| **Session** | slug of the domain, e.g. `product-critic-localhost` |
| **Output dir** | `./product-critic-output/` (holds `report.md` + `screenshots/`) |
| **Scope** | whole app, unless the user narrows it ("just the billing page") |
| **Auth** | none, unless credentials are given |

Copy `templates/report-template.md` into the output dir as `report.md` and fill the header before exploring.

Driver: **`agent-browser`**, a Playwright-family CLI that must be installed and on PATH before you start. Check with `command -v agent-browser`; if it is missing, stop and tell the user to install it. Run `agent-browser <command> --help` for any command's flags.

## The loop (per page, per element)

```
1. ENUMERATE   snapshot -i  ->  every interactive ref @eN on the page
               screenshot --annotate  ->  same refs overlaid on the visual
2. PREDICT     for each @eN, write the Expected cell BEFORE acting
3. ACT         click / fill / hover / select the element
4. SETTLE      wait --load networkidle, THEN observe (never observe first)
5. OBSERVE     new screenshot --annotate + snapshot -i + get url + console + errors
6. VERDICT     match | unwired | broken | inconsistent | missing
7. RECORD      one coverage-map row; if not `match`, also a ranked finding + screenshot
```

**Every `@eN` from `snapshot -i` gets a row.** Do not pre-filter to "important-looking" elements: dead and unwired controls are exactly the gaps you are hired to find, and they never look important. If you skip elements for scope reasons, list what you skipped so coverage is honest.

**Verdicts:**
- `match`: did what its copy promised.
- `unwired`: nothing happened (no navigation, no state change, no request).
- `broken`: error, console error, failed request, 4xx/5xx, crash.
- `inconsistent`: did something, but not what the label/context implied (wrong destination, partial, contradicts another screen).
- `missing`: not from an element: an action a user would reasonably expect that has **no control at all**. Reason about the page to find these; put them in the report's Missing section.

## Two traps that produce false findings (settle + verify)

The single biggest source of wrong findings in a walkthrough is **judging a stale observation.**

- **Client navigation lags 1-2s behind the click.** A screenshot or snapshot taken immediately after acting shows the *old* page, so a working button looks `unwired`. Always `wait --load networkidle` (or confirm `get url` / the DOM actually changed) **before** you observe and judge.
- **Verify before verdict.** Before recording `unwired` or `broken`, confirm a second way: re-check `get url`, re-run `snapshot -i`, retry the action once. A surprising negative is usually a stale read, not a defect. Only record it once you have reproduced it deliberately.

## Cross-screen promise checking (where the best findings live)

The strongest findings come from comparing **one screen's promise to another screen's behavior**, not from a single element in isolation. Keep a running list of promises the app makes (help/about copy, empty-state text, labels, marketing lines) and test each against where it is supposed to be delivered. Examples of the shape: an "About" modal claims a capability the running feature refuses; a global search labeled "searches everything" returns nothing for content a dedicated search finds.

## Click everything, destructive last

Click everything, including destructive and outbound controls (Delete, Publish/submit, Pay, Send, Sign out). But **order matters**: do all non-destructive interactions on a screen first, and sequence irreversible or session-ending actions **last**. Signing out, deleting, or publishing early cuts your own coverage short.

Because this skill really triggers real actions, run it against an environment where side effects are acceptable: your own app, a test or staging instance, or a throwaway account. State this to the user if the target looks like production.

## Slow / async operations

If an action shows a spinner or "Working..." with no result, wait with a cap, then record **both** the eventual outcome **and**, separately, any absence of feedback (no streaming, no progress, no timeout, no error) as its own finding: that is a real design gap. On a dev build, caveat that raw latency may be environmental, but missing progress UI is a defect regardless.

## Deliverable

Fill `report.md` from the template as you go (append findings immediately; never batch for the end):

1. **Coverage map**: every element tried, one row: `Page | Element | Expected | Actual | Verdict`. Includes `match` rows, so coverage is visible.
2. **Findings**: ranked, gaps only: `F-NN | category | severity | expected | actual | evidence screenshot | repro steps`.
3. **Missing / expected-but-absent**: features with no control at all.
4. **Summary**: counts by verdict and severity; list of anything skipped.

## Quick reference (agent-browser)

| Need | Command |
|------|---------|
| Open | `agent-browser --session S open <url>` |
| Wait for load | `agent-browser --session S wait --load networkidle` |
| List interactive refs | `agent-browser --session S snapshot -i` |
| Read page text | `agent-browser --session S snapshot` (no `-i`) |
| Visual + refs overlaid | `agent-browser --session S screenshot --annotate <path>` |
| Act | `click @eN` / `fill @eN "text"` / `hover @eN` / `select @eN <val>` |
| Where am I | `agent-browser --session S get url` |
| Resize / test responsive | `agent-browser --session S set viewport <w> <h>` |
| Console / JS errors | `agent-browser --session S console` / `... errors` |
| Close | `agent-browser --session S close` |

Chain independent commands with `&&` in one shell call. Flags: `agent-browser <command> --help`.

## Common mistakes

| Mistake | Fix |
|---------|-----|
| Screenshot/snapshot immediately after a click, see the old page, report `unwired` | Settle first (`wait --load networkidle`, confirm `get url` changed), then observe |
| Writing the "expected" after seeing the result | Fill the Expected cell before acting: hindsight is not a prediction |
| Clicking only important-looking elements | Every `@eN` gets a row; unwired controls never look important |
| Recording a surprising negative on first observation | Verify a second way (re-check url, re-snapshot, retry once) before the verdict |
| Reporting dev-server latency as a product bug with no caveat | Caveat environmental latency; the missing progress UI is the real finding |
| Signing out / deleting / publishing early | Destructive and session-ending actions go last |
| Marking a layout toggle `unwired` without checking width | Sidebar/menu toggles often only act at some widths; re-check with `set viewport <w> <h>` (e.g. a narrow mobile size) before the verdict |
| Reading the app's source to explain behavior | Observe only what the running product shows; this is a user's view, not a code audit |
