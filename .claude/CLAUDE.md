# Commit attribution

End commit messages with this trailer instead of the default one. Replace `<model>` with the model you are currently running as (e.g. `Claude Opus 5.5`), leaving out the context size, and `<email>` with the output of `git config user.email` in the repo being committed to. Never hardcode either:

```
Assisted-By: <model> (ACP, agent-shell, emacs) <<email>>
```

# Worktrees

Put worktrees in `.local/<name>` at the repo root, not `.claude/worktrees/`. This applies in background jobs too, whenever you need an isolated checkout:

```sh
git worktree add -b <branch> .local/<name> <base>   # base: usually origin/master
```

Then switch into it with the EnterWorktree tool's `path` argument (not `name`). Check that `.local/` is in `.git/info/exclude` and add it if missing.
