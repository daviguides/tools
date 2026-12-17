# zen-review PR Slack Template

Filled by `/tools:zen-review pr <N>` and sent to the PR author's DM. Slack mrkdwn, English, one line. Nothing is added to the filled line.

## Placeholders

| Placeholder | Value |
|---|---|
| `<first_name>` | Name column of the author's row in the DM mapping table |
| `<n>` | PR number |
| `<pr_url>` | PR `html_url` |

## Message

Pick the line that matches the posted reviews. `\|` is the table's escaped pipe: the sent text has a plain `|`.

| Outcome | Line |
|---|---|
| Any review is `REQUEST_CHANGES` | `Hey <first_name>, I reviewed your PR <<pr_url>\|#<n>>: a few things to fix before merge, details inline.` |
| Only `COMMENT` reviews | `Hey <first_name>, I reviewed your PR <<pr_url>\|#<n>>: nothing blocking, a few notes inline.` |
| `APPROVE` | `Hey <first_name>, your PR <<pr_url>\|#<n>> is approved :white_check_mark:` |

## Example

```
Hey Tomas, I reviewed your PR <https://github.com/Trybe-Tech/trybe-platform/pull/5734|#5734>: a few things to fix before merge, details inline.
```
