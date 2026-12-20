# Product Critic Report

- **Target:** {URL}
- **Date:** {YYYY-MM-DD}
- **Scope:** {whole app | narrowed}
- **Session:** {session name}
- **Environment note:** {e.g. local dev build on :3000, raw latency may be environmental}

## Summary

| Verdict | Count |
|---------|-------|
| match | 0 |
| unwired | 0 |
| broken | 0 |
| inconsistent | 0 |
| missing | 0 |

Findings by severity: high 0 · medium 0 · low 0

**Skipped / not covered:** {list anything you did not test, and why. "None" if fully covered.}

---

## 1. Coverage map

Every interactive element tried, including the ones that worked. Fill `Expected` before acting.

| Page | Element | Expected | Actual | Verdict |
|------|---------|----------|--------|---------|
| Home | "Save" button (@e5) | Persists the form and shows confirmation | 500 error, nothing persisted | broken |
| Home | Logo (@e1) | Navigates to home | Navigates to home | match |
|  |  |  |  |  |

---

## 2. Findings (ranked, gaps only)

Each non-`match` element from the coverage map, most user-impacting first.

### F-01: {short title}

- **Category:** unwired | broken | inconsistent | missing
- **Severity:** high | medium | low
- **Expected:** {what a user would expect, from the on-screen copy/context}
- **Actual:** {what happened}
- **Evidence:** `screenshots/f-01.png`
- **Repro:**
  1. {step, referencing a screenshot if useful}
  2. {step}
  3. {the mismatch manifests}
- **Cross-screen note (if any):** {which other screen's promise this contradicts}

### F-02: {short title}

...

---

## 3. Missing / expected-but-absent

Actions a user would reasonably expect that have no control at all (not tied to a specific element).

- {expected capability}: no UI for it anywhere in {area}.

---

## 4. What worked well

Brief. Keeps the report honest and helps the team see what not to break.

- {feature that behaved as promised}
