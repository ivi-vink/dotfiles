---
name: magit-pullrequest
description: 'This skill should be used when the user invokes "/magit-pullrequest" to create a pull request with forge via emacsclient.'
tools: Bash
disable-model-invocation: true
---

# Create a pull request with Emacs forge via emacsclient

Rebases the branch interactively onto the target with magit, then opens the forge new-pullreq buffer using `emacsclient --eval`, prefilled with a body. The title is left empty for the user. `forge-edit-post-hook` is not run.

## Strategy

1. Fetch: `git -C <repo> fetch origin`.
2. Load `agent-skill-magit-pullrequest.el` from this skill's base directory and start the interactive rebase onto `origin/<default branch>`:

```sh
emacsclient --eval "$(cat <<'EOF'
(progn
  (load "/path/to/skills/magit-pullrequest/agent-skill-magit-pullrequest.el" nil t)
  (agent-skill-magit-pullrequest-rebase
    :repo "/abs/path/to/repo"))
EOF
)"
```

3. Wait for the user to finish (or abort) the rebase. Run this with the Bash tool's `run_in_background` and continue when it exits:

```sh
d="$(git -C /abs/path/to/repo rev-parse --absolute-git-dir)"
until [ ! -d "$d/rebase-merge" ] && [ ! -d "$d/rebase-apply" ]; do sleep 2; done
```

4. Push: `git -C <repo> push --force-with-lease -u origin HEAD`.
5. Read what the pull request contains: `git -C <repo> log --format='%H%n%B' <target>..HEAD` and `git -C <repo> diff <target>...HEAD`.
6. Write the body. Use the `mattpocock-skills:pr` skill if available, and follow `.github/pull_request_template.md` if the repo has one. If commits carry an `issue:#N` trailer with N other than 0, add a line `Closes #N` so GitHub links the pull request to the issue.
7. Open the pull request buffer:

```sh
emacsclient --eval "$(cat <<'EOF'
(progn
  (load "/path/to/skills/magit-pullrequest/agent-skill-magit-pullrequest.el" nil t)
  (agent-skill-magit-pullrequest
    :repo "/abs/path/to/repo"
    :body "Body."))
EOF
)"
```

Pass `:onto`, `:source` or `:target` (e.g. `"origin/<branch>"`) only when the defaults (remote default branch; push branch of the current branch or `origin/<current branch>`) are wrong.

## Rules

- Do not write a title; leave it for the user.
- Escape `"` as `\"` and `\` as `\\` inside the `:body` string.
- Pass the absolute path of the repo (or worktree) you mean as `:repo` and to `git -C`; do not rely on the shell's working directory.
- Do not submit the pull request; the user does that from the buffer.
- Run the `emacsclient --eval` commands via the Bash tool.
