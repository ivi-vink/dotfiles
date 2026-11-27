---
name: magit-pullrequest
description: 'This skill should be used when the user invokes "/magit-pullrequest" to create a pull request with forge via emacsclient.'
tools: Bash
disable-model-invocation: true
---

# Create a pull request with Emacs forge via emacsclient

Run `pullrequest.sh` from this skill's base directory with the absolute path of the repo (or worktree), using the Bash tool with `run_in_background`:

```sh
/path/to/skills/magit-pullrequest/pullrequest.sh /abs/path/to/repo
```

It fetches and squashes the branch onto `origin/HEAD` into one commit without showing the rebase todo (`squash-todo.sh` turns the picks into fixups and appends an `exec squash.sh`). The exec opens the combined message in Emacs: every commit's subject and body, then their trailers deduplicated at the bottom, without `issue: #N` trailers. The script waits for the user to finish it (including conflicts resolved in magit), pushes, and opens the forge new-pullreq buffer, which forge prefills with the single commit's title and body. If no commit message holds a linking keyword (`Closes/Fixes/Resolves #N`), it runs `my/issue-link-insert` in the buffer to pick one.

When it exits, report the outcome in one line. Do not write a title or body and do not submit; the user does that from the buffer.
