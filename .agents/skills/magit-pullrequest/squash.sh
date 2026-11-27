#!/bin/sh
# Usage: squash.sh ONTO ORIG
# Rebase exec after squashing ONTO..ORIG into HEAD: amend HEAD with every
# commit's subject and body, then their trailers deduplicated at the bottom,
# and open it in $GIT_EDITOR. Trailers are the trailing "Key: value" lines,
# even when split over paragraphs. my/issue-commit's "issue: #N" trailers
# don't link anything on GitHub, so they are dropped.
set -eu
msg=$(git rev-parse --git-path PULLREQUEST_MSG)
# --cherry-pick drops commits already upstream, which rebase skips too.
for c in $(git rev-list --reverse --cherry-pick --right-only "$1...$2"); do
  git log -1 --format=%B "$c" | awk '
    { l[NR] = $0 }
    END {
      e = NR
      while (e > 0 && (l[e] == "" || l[e] ~ /^[A-Za-z][A-Za-z0-9-]*: /)) e--
      for (i = 1; i <= e; i++) print "B" l[i]
      for (i = e + 1; i <= NR; i++) if (l[i] != "") print "T" l[i]
    }'
  echo B
done | awk '/^B/ { print substr($0, 2) }
            /^T/ && !/^Tissue: *#[0-9]+ *$/ && !seen[$0]++ { t[++n] = substr($0, 2) }
            END { for (i = 1; i <= n; i++) print t[i] }' > "$msg"
# scissors cleanup keeps "#" lines (markdown headings, "#123") in the message.
git commit -q --amend --allow-empty --cleanup=scissors -e -F "$msg"
rm -f "$msg"
