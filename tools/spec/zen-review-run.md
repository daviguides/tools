# zen-review Run Specification

**Purpose**: Rules an agent MUST follow when running zen-review through `/tools:zen-review run`, analyzing its results, and posting a review.

Commands, flags, YAML fields and lens internals live in the usage guide (`tools/context/guides/zen-review.md`), loaded with this spec.

---

## Invocation Boundary

- The agent MUST run zen-review ONLY when the user invoked `/tools:zen-review run`, `/tools:zen-review pr <N>`, or explicitly said to run it.
- Outside those, the user runs zen-review in their own terminal: the agent assembles the commands (Recipes in the guide) and waits for the YAML paths.
- "How do I run", "check how it runs", "verify how it is used" MUST be answered from the usage guide. Running is a VIOLATION.
- `/tools:zen-review usage` MUST NOT execute any zen-review command.

## Pre-Run Checks

Before running, the agent MUST:

1. Resolve the target from the user's arguments. If no target is given, MUST derive it: an open PR for the current branch (`gh pr view --json number`) gives `pr:N`; else `current`.
2. Confirm cwd is a git clone whose `origin` matches `-r owner/name` (`git remote get-url origin`). If not, MUST locate the clone (do not guess) or stop with the exact mismatch.
3. Switch `gh` to the account that owns the repo when more than one account is logged in (`gh auth switch -u <account>`), as the user's instructions for that repo define.
4. Resolve the PR base branch (`gh pr view N --json baseRefName`). It is the `-b` of the AI lens.
5. Pass every flag the user gave verbatim. For flags the user did not give, apply the repo pattern recorded in the project's instructions, then the defaults below.

## Lenses and Profile

- **Profile**: a `pr:` target MUST run with `--profile production` unless the user names another profile. `internal` (the CLI default) only when the user asks for it.
- **Standard lens**: `zen-review review` runs on every target.
- **AI lens**: on every `pr:` and `branch:` target the agent MUST also run `zen-review ai review <target> -r <repo> -b <PR base> --profile production`. The CLI's own predetect decides what is an AI surface; the agent MUST NOT skip the AI lens on its own judgment that the change "has no AI". Only an explicit user instruction skips it.
- The AI lens `-b` MUST be the PR base. Its CLI default is `main`, which is wrong for repos whose PRs target another branch.

## Execution

- The agent MUST append `< /dev/null` to every run. This stores the YAML and NEVER posts.
- The agent MUST NOT pipe input to the confirm prompt (`yes |`, `echo y |`) and MUST NOT run `post`, `re-review` or `--auto-approve`. Posting is done by the agent through the GitHub API (see Posting), never by zen-review.
- The run is long: the agent MUST use a long timeout (>= 60 min) or run it in the background and wait for completion, and MUST NOT start a second run of the same target and lens while one is running.
- Both lenses MAY run in parallel.

## Exit Codes

Exit codes are listed in the guide. An agent run treats the standard lens exit 1 after the post prompt (with a new YAML) and the AI lens exit 0 "nothing was posted" as success. Exit 2 is INCOMPLETE: MUST be reported as INCOMPLETE with the YAML `failures`, NEVER presented as a review.

## Analysis

The agent MUST analyze the stored YAMLs, not relay them. A count of issues is NOT an analysis.

1. Read the newest YAML of each lens (`reviews/<target>/<ts>.yaml`, `reviews/<target>/ai/<ts>.yaml`).
2. Verify every shown issue against the code at the PR head (`git show <head>:<path>`) and, when the claim depends on runtime, against production data the session can read. Record CONFIRMED, PARTIAL or REFUTED with the file:line evidence.
3. Re-open every filtered issue (`filtered_issues`). A filter (`ungrounded`, low relevance) can be wrong; an issue the agent confirms is reported as a finding.
4. Deduplicate across runs and lenses.
5. Classify each finding as **Must** (blocks merge), **Nice** (follow-up) or **Nit**, by real exposure: a defect on a path nothing calls today is Nice, not Must. State the reason when the classification differs from the tool's `severity` or `merge_gate`.
6. Report: YAML paths and exit codes, then the complete list (shown and filtered) with file:line, the tool's severity, and the agent's reading. Nothing is dropped silently.

## Posting

Under `run`, posting happens ONLY after the user approves the exact text. Under `pr <N>` the user waived that approval (see `zen-review-pr.md`); every other rule below still applies. Message wording follows the project's communication rules and the fala plugin.

### Two reviews
- The standard lens and the AI lens are posted as **two separate reviews**: standard first, AI second. The AI review is the user reviewing as AI approver.
- A finding present in both lenses goes inline in the standard review only. The AI review cites it in its body as "already raised in my earlier review", with no new inline.
- A finding already posted by the user in an earlier review of the same PR (`pulls/<N>/comments` by the user's login) is never posted inline again; it is cited the same way.
- A lens with no Must, Nice or Nit after analysis posts no review.

### Call and event
- One call per review: `gh api -X POST repos/<owner>/<repo>/pulls/<N>/reviews --input <payload.json> 2>/dev/null` with `commit_id`, `event`, `body`, `comments`.
- `event`: `REQUEST_CHANGES` when that review has any Must; else `COMMENT`.

### Inline comments
- Every finding is its own inline comment. A single comment listing many findings is a VIOLATION.
- **Inline comments are ALWAYS ranges**: `start_line` + `line`, `start_side` and `side` = `RIGHT`, covering the whole sentence or block the comment discusses. A single-line anchor is a VIOLATION.
- The range MUST sit on the exact lines of the problem, read at the head. The YAML `line`/`end_line` is a hint, not the anchor: the first line of the YAML range is often the wrong one.
- Every range MUST lie inside the PR diff. The agent MUST check each range against the `patch` of `pulls/<N>/files` before posting. A finding whose file or lines are not in the diff goes to the body, never inline.
- Each inline comment opens with its class (`**Must:**`, `**Nice:**`, `**Nit:**`), then quotes the code it discusses in a fenced code block taken from the head, then the problem and a concrete suggestion. An empty or truncated code block is a VIOLATION.
- Nits go inline too: the author (and their agent) fixes them without extra context.

### Body
- Sections in order: **Must**, **Nice**, **Nit**; an empty section is omitted. Each lists every finding of its class with `path:start-end`, inline ones included, plus the out-of-diff findings and the "already raised" citations.
- The summary lives in the review body, never in a separate issue comment (a separate comment lands mid-thread).

### Text
- English, written as the user's own review.
- No internal terms outside code blocks: zen-review, tool, lens, runner, verifier, predetect, consensus, model names (Opus, Sonnet, Haiku, Claude, codex, agy, Gemini, GPT). No em-dash anywhere. The agent MUST lint every payload for both before posting.
- A product question that is not the author's to answer stays out of the review and goes to the project's docs.

### Before and after posting
- Before posting, the agent MUST confirm the PR head still equals `commit_id`.
- After posting, the agent MUST read the comments back from `pulls/<N>/comments` filtered by `pull_request_review_id` (the `reviews/<id>/comments` endpoint omits `start_line`) and confirm review state, number of inline comments, every range, and that every inline opens with its code block.
- Never read a PR through `gh pr view` into a file or parser: it prints a hint on stderr that contaminates the output. Use `gh api ... 2>/dev/null`.

## After the Author's Fixes

- Read the new commits at the head and re-verify each finding (every copy, when the fix touches twin files).
- Reply to each inline comment of the review (`pulls/<N>/comments/<id>/replies`): `Resolved in <sha>: <what changed>` for a Must, `Resolved, thanks.` for the rest, `Not in this PR: <why>, follow-up` when deferred.
- A Must fixed outside any inline comment is stated in the approval body.
- Approve with `event=APPROVE` on the current head, posted last in the thread, body = what was fixed (with SHAs) and the follow-ups left open.
- Each API reply shows on the PR as its own "Commented" review; that is how GitHub records it.
- Replies and approval are posted only when the user asked for them.

## Validation Rules

A run is compliant if:
- It was explicitly requested.
- It ran with `< /dev/null` from the right clone and gh account, with `--profile production` on PR targets.
- The AI lens ran on every `pr:`/`branch:` target, with `-b` = PR base, unless the user skipped it.
- Nothing was posted by zen-review; under `run`, nothing was posted by the agent without the user's approval of the exact text.
- Posted reviews follow Posting: two reviews, ranges inside the diff on the exact lines, code quoted, no internal terms, no em-dash, read back.
- The report cites the stored YAML paths and exit codes and covers shown and filtered issues.
