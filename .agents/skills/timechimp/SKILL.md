---
name: timechimp
description: 'Use when the user wants their monthly TimeChimp hours: WBSO (R&D) entries from git commits and/or a table of customer support and billable hours from Slack/Teams. Triggers: "/timechimp", "WBSO entries", "monthly hours", "billable hours", a ~/timechimp/YYYYMM directory or its `monthly` file.'
tools: Bash, Read, Write, Edit
---

# Monthly TimeChimp hours

Produces two markdown files in `~/timechimp/YYYYMM/`:

1. `wbso-YYYY-MM.md`: WBSO (R&D) hours per day, from git commits.
2. `billable-YYYY-MM.md`: customer support and billable hours per day, from Slack/Teams and the client-repo commits.

## 0. Input

The commits come from the `timechimp` script next to this file (needs `fd` and GNU `parallel`): `<skill-dir>/timechimp <git-parent> '<author name>' <month>`, e.g. `timechimp ~/Programming/Pionative 'Mike Vink' 11`. It writes `~/timechimp/YYYYMM/monthly` (all commits, grouped by repo under `on <path> at <ref>` headers) plus `<repo>/month` per repo. It uses the current year. If `monthly` is missing, ask the user for the parent directory and run the script; don't guess the parent directory.

## 1. WBSO table

Parse `monthly` into one line per commit: day, short SHA, repo, subject. macOS awk has no ternary in printf args, so keep it simple:

```sh
awk '
/^on \//{repo=$2; sub(ENVIRON["PWD"]"/","",repo); next}
/^commit /{sha=substr($2,1,8); next}
/^Date:/{day=$4; t=$5; getline; getline; s=$0; sub(/^ +/,"",s); printf "%02d %s %s %s :: %s\n", day, t, sha, repo, s}
' monthly | sort
```

Read the commit bodies of the big repos too (`grep -v '^\s*$' <repo>/month | grep -vE '^(commit|Author|Date)'`): PoC and design commits carry the useful detail.

Rules:
- **Only R&D counts:** new tooling, operators, controllers, PoCs, design and research. Leave out routine client work (onboarding, config, enabling features per environment, i.e. everything under `clients/`) and housekeeping (chores, changelogs, tool or lockfile upgrades, the timechimp script, subtree squashes). List what was left out in a "Not counted as WBSO" section.
- **Hours:** estimate from the span of commit times and the amount of work. Commits are a lower bound. Cap a normal day at about 8h.
- **Table columns:** `Date | Customer | WBSO description | Commits | Est. h`, plus a total row. Customer comes from the repo, the commits' equivalent of a channel: `clients/<customer>/...` gives `<customer>`, anything else is `internal`. The Commits column holds the 8-character SHAs of the counted commits for that day, excluding `clients/` and housekeeping.
- **Things to check:** weekend days, days without commits, and anything that may not be company work.
- **Style:** plain English, short sentences.

## 2. Billable / customer support table

Use the Slack and Teams connectors directly. **Don't use piobrain** for this: it misses DMs, and the user prefers the direct connectors. If a connector isn't available, say which one and continue with the one you have, flagging the gap.

Slack (`slack_search_public_and_private`, `response_format: concise`, `sort: timestamp`, `sort_dir: asc`; page through with the cursor until "End of results"):
- **Customer channels:** `from:<@ME> in:#pionative-<customer> after:<last day of prev month> before:<first day of next month>`. Several `in:` filters OR together, so batch channels into one query. Get the channel list from `slack_search_channels` or from the customer list.
- **#engineering:** same filter. Customer support often happens here (incidents, "kan iemand bij X kijken", pushes for a customer).
- **DMs:** `channel_types: im,mpim`. Mostly internal chat; pull out only customer-specific work.
- **Searching:** run independent searches in parallel. Searches across a whole month return many pages, so keep the status updates to the user short.

Teams: same idea, per customer channel and the user's chats, if a Teams connector exists.

Combine with the `clients/*` commits from `monthly` (these are excluded from WBSO and belong here).

Rules:
- **One row per day per customer:** `Date | Customer | Work | Est. h`. Take Customer from the channel the work happened in, not from judgement: the Slack channel name without `pionative-` (`#pionative-em-grip-dip` → `em-grip-dip`) or the Teams channel name without `Pionative - ` (`Pionative - DNO` → `DNO`). For work from a DM, #engineering or a commit, use the customer's channel name if one exists; otherwise use the `clients/<repo>` name, marked `(repo, no channel)`, or `internal`. Rollouts and announcements that cover many customers at once go in one row listing all of them, marked as shared.
- **Totals:** add a total per customer, and a "Shared" line for the multi-customer rows.
- **Overlap with WBSO:** flag days where the same work appears in both tables (e.g. building a tool on day X and rolling it out for a customer the same day), so the user doesn't book hours twice.
- **Not found:** list what's missing: connectors that weren't available, sick or holiday days seen in messages, and calls or huddles (which leave no trace in messages).
- **Check the arithmetic:** recompute the total and the per-customer sums before you write the file.

## 3. Output

Write both files, then reply with a short per-customer summary and the open checks. Don't paste the full tables into chat unless asked.
