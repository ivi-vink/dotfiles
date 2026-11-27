;; -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'magit)
(require 'forge)

(cl-defun agent-skill-magit-pullrequest-rebase (&key repo onto)
  "Start an interactive rebase of the current branch of REPO onto ONTO.

ONTO defaults to the forge remote's default branch, e.g. \"origin/master\".
Returns immediately; the user edits the todo and finishes the rebase."
  (let* ((default-directory (or (magit-toplevel repo)
                                (user-error "Not a git repo: %s" repo)))
         (forge-repo (forge-get-repository :tracked)))
    (magit-rebase-interactive
     (or onto (concat (oref forge-repo remote) "/"
                      (oref forge-repo default-branch)))
     nil)))

(cl-defun agent-skill-magit-pullrequest (&key repo body source target)
  "Open a forge new-pullreq buffer for REPO prefilled with BODY.

The title is left empty for the user.  REPO is any path inside the
repository.  SOURCE and TARGET are remote branches such as
\"origin/fix/foo\"; SOURCE defaults to the push branch of the current
branch, else its namesake on the forge remote, TARGET to the remote's
default branch.  `forge-edit-post-hook' is not run.  The user writes
the title and submits."
  (let* ((default-directory (or (magit-toplevel repo)
                                (user-error "Not a git repo: %s" repo)))
         (forge-repo (forge-get-repository :tracked))
         (remote (oref forge-repo remote))
         (source (or source
                     (magit-get-push-branch nil t)
                     (let ((b (concat remote "/" (magit-get-current-branch))))
                       (and (magit-branch-p b) b))
                     (user-error "Current branch is not pushed")))
         (target (or target
                     (concat remote "/" (oref forge-repo default-branch))))
         (forge-edit-post-hook nil))
    (forge-create-pullreq source target)
    (erase-buffer)
    (insert "# \n\n" body)
    (goto-char 3)))

(provide 'agent-skill-magit-pullrequest)
