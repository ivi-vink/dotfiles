;; -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'magit)

(cl-defun agent-skill-magit-commit (&key repo message)
  "Commit the index of REPO with magit.

REPO is any path inside the repository.  If nothing is staged, stage
all changes, including untracked files, first.  MESSAGE prefills the
commit editor via `git commit --message --edit' for the user to review.

If the editor's frame runs in a Rex pane, focus that pane."
  (let ((default-directory (or (magit-toplevel repo)
                               (user-error "Not a git repo: %s" repo))))
    (unless (magit-anything-staged-p)
      (magit-stage-modified t))
    (magit-commit-create (list "--edit" (concat "--message=" message)))
    (when-let* ((block (getenv "REX_BLOCK" (selected-frame))))
      ;; Use the client's environment for its PATH and REX_SERVER.
      (let ((process-environment (frame-parameter nil 'environment)))
        (call-process "rex" nil 0 nil "focus" block)))))

(provide 'agent-skill-magit-commit)
