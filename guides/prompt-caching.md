# Prompt Caching Strategy

Anthropic's prompt cache is keyed by prefix. A cache read is billed at a fraction of base input price (0.1x for most models, with per-model exceptions: 0.05x on Opus 5.5 and Sonnet 5.5, see the Pricing table on the API page) and skips reprocessing the prefix. Most agent apps lose hits because they structure prompts naively.

This guide is the minimum structural discipline to keep hits high without thinking about it on every call.

## The one rule

**Put the stable stuff first. Never put volatile stuff in front of stable stuff.**

A cache hit requires the *exact prefix* to match. One character of drift at byte 0 invalidates everything downstream.

## The canonical order

The API builds the prefix in this order: `tools`, then `system`, then `messages`. Changing a level invalidates that level and every level after it. From first byte to last:

1. **Tool definitions** in the real `tools` parameter (sorted by name, stable JSON key order). Put `cache_control` on the last tool.
2. **System prompt** (hard-coded string, rarely changes), then stable context for this session or user (project CLAUDE.md, repo metadata; sorted and deduped). Put `cache_control` on the last system block.
3. **Conversation history** (append-only, never reorder past turns).
4. **Current user turn** (the only part that changes per call).

Up to 4 breakpoints per request. Do not render tools as text inside `system`: the API caches the `tools` array as its own level, and a text copy loses that.

```ts
const response = await client.messages.create({
  model: 'claude-opus-5-5',
  max_tokens: 4096,
  tools: [...sortedTools.slice(0, -1), { ...sortedTools.at(-1), cache_control: { type: 'ephemeral' } }],
  system: [
    { type: 'text', text: SYSTEM_PROMPT },
    { type: 'text', text: renderStableCtx(ctx), cache_control: { type: 'ephemeral' } },
  ],
  messages: [
    ...history,
    { role: 'user', content: currentTurn },
  ],
})
```

## Automatic caching

A single top-level `cache_control: { type: 'ephemeral' }` on the request makes the API place the breakpoint on the last cacheable block and move it forward as the conversation grows. It is the easiest way to cache a multi-turn history. It uses one of the 4 breakpoint slots, so combine it with explicit breakpoints on tools and system. It is not available on Amazon Bedrock (`bedrock-runtime`), where a top-level `cache_control` returns a 400.

Automatic caching puts its breakpoint on the last block. If that block changes every request (a timestamp, per-request context), no read can ever hit. Use an explicit breakpoint at the end of the static prefix instead.

## The 20-block lookback

A read only finds entries that an earlier request wrote at a breakpoint. For each breakpoint the API checks at most 20 positions backward, counting the breakpoint itself. Consecutive `tool_use` blocks count as one position, and so do consecutive `tool_result` blocks.

Consequence: if a turn adds 20 or more blocks past your last write, the lookback misses it and you pay for a fresh write. Add a second breakpoint closer to the end of the stable history early, so a write accumulates there before you need it.

## Things that silently break caching

**Timestamps anywhere in the stable prefix.** A "generated at" line in the system prompt destroys every hit.

**Tool definitions in declaration order.** If two callers register tools in different orders, they can't share cache. Sort by name.

**Non-deterministic JSON serialization.** `JSON.stringify` with unsorted keys, locale-sensitive number formatting, or floating-point results changes bytes without changing meaning. Use a stable serializer or a sorted-keys helper.

**Interleaving RAG chunks with the user turn.** Putting retrieved context *after* the user message means every new query re-fetches chunks in a different order, and the cache can't help. Retrieve first, inject into the stable section, then add the turn.

**Per-user personalization in the system prompt.** "Hello, {name}" at byte 0 = one cache per user. Put the name at the end of the stable section (after a breakpoint) or in the user turn.

**Streaming your own summaries back in.** If an intermediate step rewrites earlier history ("compacting" past turns), the prefix changes and every subsequent call misses. Keep compaction at a coarse granularity - all-or-nothing per session, not per turn.

## Measuring hit rate

Log the cache fields on every response:

```ts
const { cache_creation_input_tokens, cache_read_input_tokens, input_tokens } = response.usage
const total = cache_creation_input_tokens + cache_read_input_tokens + input_tokens
const hitRate = cache_read_input_tokens / total
```

If `cache_creation_input_tokens` and `cache_read_input_tokens` are both 0, the prompt was not cached (usually below the model's minimum). If creation stays high and reads stay at 0 across requests, the prefix is unstable: go find the timestamp.

## Sizing for the cache

Each model has a minimum cacheable prompt length, and a shorter prompt is processed without caching and without an error. The minimum varies by model (512 tokens for Opus 5.5, Sonnet 5.5 and Haiku 5.5; higher for older models). See the minimum-prompt-length table under "Cache limitations" on the API prompt caching page. Bundle small sections together or drop the breakpoint.

## TTL behavior

- **5-minute default TTL, refreshed at no extra cost on every hit.** A steadily used session keeps its cache warm.
- **The lifetime is measured from the start of the request**, so a slow response eats into it.
- **1-hour TTL:** `cache_control: { type: 'ephemeral', ttl: '1h' }`. Cache writes cost 2x base input price instead of 1.25x (see the Pricing table). Use it when calls are more than 5 minutes apart, such as polling loops or sessions with long human pauses. A 400 is returned if the last block has an explicit `cache_control` with a different TTL than automatic caching.
- **A cache entry exists only after the first response starts.** For parallel requests, wait for the first response before sending the rest.

## Patterns specific to agents

- **Subagents start a fresh conversation.** The parent history is not in their prefix. Keep subagent system prompts and tools identical across dispatches so the stable part can hit.
- **Tool-result feedback loops cache well.** The tool call + tool result stay in the append-only history, so the next turn hits on everything up to and including the result.
- **Plan-then-execute beats interleaved reasoning.** If the agent plans in one long turn then executes in short turns, each execute turn caches against the long plan. Interleaved thought-action-thought restarts the "reasoning" every turn and misses more.

## Cross-references

- The `claude-api` skill (available in this environment) includes prompt caching by default in scaffolded apps.
- API reference: the "Prompt caching" page in the Claude API docs (pricing, minimums, lookback, invalidation table).
