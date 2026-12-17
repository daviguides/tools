---
name: zen-review
description: |
  zen-review CLI: multi-reviewer code review (zazen + shodo standards) for PRs,
  branches, local changes, plus the AI lens (prompts, tools/MCP, evals, model
  call sites). "usage" loads what it is, why, and how to use it. "run" loads
  usage, runs the standard lens and, on PR/branch targets, the AI lens, then
  analyzes the results. "pr <N>" reviews a colleague's PR end to end: both
  lenses, analysis, posts both reviews and DMs the author on Slack, with no
  approval stop. zen-review never posts; the agent posts through the GitHub
  API (after the user approves the exact text, except under "pr").
  TRIGGERS:
  - "zen-review", "zen review", "como roda o zen-review", "como usa o zen-review"
  - "review with zen-review", "rode o zen-review", "zen-review run"
  - "lens ai", "ai lens", "zen-review ai"
  - "zen-review pr 1234", "revise o PR 1234 com o zen-review"
  Only "run" (or an explicit "rode/run zen-review") executes. Asking how it runs is usage.
argument-hint: usage | run [pr:N|branch:NAME|current|all] [zen-review flags] | pr <N>
---

# /tools:zen-review

Arguments: $ARGUMENTS

STOP. Read: ~/.claude/tools/prompts/zen-review.md

Then dispatch on the first argument:

| First argument | Action |
|---|---|
| `usage` or empty | Present the guide's answer to the user's question. Execute nothing |
| `run` | Remaining arguments are the target and flags. Follow the run spec |
| `pr` | Next argument is the PR number. Follow the PR spec end to end |
