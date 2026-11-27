#!/bin/sh
# Usage: pullrequest.sh REPO
# Squash onto origin's default branch, push, and open the
# forge new-pullreq buffer. Blocks until the rebase is done; exits 1 if
# it was aborted.
set -eu
repo=$(git -C "$1" rev-parse --show-toplevel)
gitdir=$(git -C "$repo" rev-parse --absolute-git-dir)
git -C "$repo" fetch origin
git -C "$repo" remote set-head origin --auto >/dev/null
onto=$(git -C "$repo" rev-parse --abbrev-ref origin/HEAD)
branch=$(git -C "$repo" branch --show-current)

skill=$(cd "$(dirname "$0")" && pwd)
orig=$(git -C "$repo" rev-parse HEAD)
# With nothing left to squash, squash.sh would amend the tip of $onto.
[ -n "$(git -C "$repo" rev-list --cherry-pick --right-only "$onto...HEAD")" ] ||
  { echo "Nothing to squash: every commit is already in $onto" >&2; exit 1; }

# Squash the branch into one commit without showing the todo; the final exec
# opens the combined message in emacsclient (C-c C-c to commit).
SQUASH_EXEC="$skill/squash.sh $onto $orig" GIT_SEQUENCE_EDITOR="$skill/squash-todo.sh" \
  GIT_EDITOR=emacsclient git -C "$repo" rebase -i "$onto" || true
# Stopped on a conflict or a cancelled message: wait until it is continued or aborted in magit.
while [ -d "$gitdir/rebase-merge" ] || [ -d "$gitdir/rebase-apply" ]; do sleep 2; done
git -C "$repo" merge-base --is-ancestor "$onto" HEAD || { echo "Rebase aborted" >&2; exit 1; }

git -C "$repo" push --force-with-lease -u origin HEAD
# GitHub links the PR to an issue only via a keyword like "Closes #12";
# without one in the commits, prompt for an issue in the PR body.
link=nil
git -C "$repo" log --format=%B "$onto..HEAD" |
  grep -qiE '\b(close[sd]?|fix(e[sd])?|resolve[sd]?):? *#[0-9]+' || link=t
# forge-edit-post-hook prefills title and body when the branch has a single commit.
emacsclient --eval "(progn (require 'forge)
  (let ((default-directory \"$repo/\"))
    (forge-create-pullreq \"origin/$branch\" \"$onto\")
    ;; Its return value is not the post window; find the post buffer instead.
    (when $link
      (let ((buf (seq-find (lambda (b) (eq (buffer-local-value 'major-mode b) 'forge-post-mode))
                           (buffer-list))))
        (pop-to-buffer buf)
        (goto-char (point-max))
        (insert (if (bolp) \"\n\" \"\n\n\"))
        (my/issue-link-insert)))))" >/dev/null
