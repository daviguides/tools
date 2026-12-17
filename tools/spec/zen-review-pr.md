# zen-review PR Specification

**Purpose**: Rules for `/tools:zen-review pr <N>`: review a colleague's PR end to end with no stop for approval. Run both lenses, analyze, post the reviews, notify the author on Slack, report.

Shared rules live in `zen-review-run.md` (Pre-Run Checks, Lenses and Profile, Execution, Exit Codes, Analysis, Posting). This spec adds only what `pr` changes. Slack message: `context/templates/zen-review-slack.md`.

---

## Authorization

- Invoking `pr <N>` is the explicit request to run zen-review, to post both reviews and to send the Slack message. The user waived per-text approval for this verb (2026-12-17): the agent MUST NOT stop to ask for approval of the reviews or of the Slack message.
- Everything else stays forbidden: `zen-review post`, `re-review`, `--auto-approve`, piping input to the confirm prompt.
- Replies to threads and approval after the author's fixes are NOT part of `pr`: they run only when the user asks.

## Stop Conditions

The agent MUST stop, post nothing and send nothing, and report the exact reason, when:

1. The PR is closed or merged.
2. The PR author is the login of the active `gh` account (not a colleague's PR).
3. Either lens exits INCOMPLETE (exit 2) or fails without a stored YAML. The agent MAY retry a failed lens once; INCOMPLETE is reported with its `failures`.
4. The PR head moved while the reviews were being prepared and the new commits touch a file a finding anchors to. A head that moved without touching those files: rebuild `commit_id` and ranges on the new head, then continue.

## Sequence

1. **Pre-run checks** (run spec). Also read `author`, `title`, `state`, `head.sha`, `html_url` through `gh api repos/<owner>/<repo>/pulls/<N> 2>/dev/null`.
2. **Run both lenses in parallel**, with `< /dev/null`, each awaited with a timeout of at least 60 minutes.
3. **Analyze each YAML as soon as it exists** (run spec Analysis); do not wait for the other lens. A read-only subagent MAY do the first pass at the head; the agent MUST then re-read at the head every Must and every finding the subagent refuted. A subagent's claim about library or framework behavior is checked against the installed source before it changes a class.
4. **Classify**: Must, Nice, Nit, or Drop (refuted, pre-existing, outside the lens). Must = the defect reaches users, data or money with this merge, CONFIRMED at the head.
5. **Deduplicate across lenses and against the user's earlier reviews** on the PR (Posting: Two reviews).
6. **Build the payloads**: one per lens with findings. Resolve every range against the head and the diff `patch`, quote the head code, move out-of-diff findings to the body.
7. **Lint every payload** (Posting: Text). A hit is fixed, never posted.
8. **Post**: standard review, then AI review. When neither lens has a finding, post one `APPROVE` review on the head: "Reviewed at <short sha>, nothing to flag."
9. **Read back** every posted review (Posting: Before and after posting). A mismatch is fixed in place (delete and repost the comment) before notifying.
10. **Notify the author on Slack** (below).
11. **Report** to the user (below) and save the session log (`/memo:save-log`).

## Slack Notification

- The DM channel comes from the table that maps GitHub login to Slack DM ID in the communication file named by the project's instructions. The agent MUST NOT guess or search for an ID elsewhere.
- Author without a row: send nothing and report "no Slack DM for <login>".
- Message: the template, filled, nothing added. Sent through the project's Slack CLI with the channel inline on the command line and the text in a quoted heredoc (`<<'MSG'`).
- Success is the CLI output `sent: ts=<ts> channel=<id>`. Record the `ts`. No output or an error is a failed send: report it, do not resend blindly (the CLI cannot delete a duplicate).

## Report

To the user, in this order:

1. PR, author, head SHA, YAML paths and exit codes of both lenses.
2. Posted reviews: id, event, URL, inline count per review.
3. Findings table, shown and filtered, both lenses: class (Must, Nice, Nit, Drop), `path:start-end`, tool severity and gate, one-line reason. Drops are listed, never silent.
4. Slack: channel and `ts`, or why nothing was sent.
5. Anything that needs the user: stop conditions met, product questions kept out of the review.

## Validation Rules

A `pr` run is compliant if:
- It honored every Stop Condition.
- Both lenses ran; the reviews follow the run spec Posting rules.
- No review and no Slack message went out before all lints and the readback of the earlier review passed.
- The Slack message is the filled template sent to the DM from the mapping table.
- The report lists every finding, including drops, and the session log was saved.
