;;; rex-agent.el --- Drive agent CLIs in Rex panes -*- lexical-binding: t; -*-

;; For `emacsclient -nw' frames running in a Rex pane: find the agent
;; panes (claude, codex, ...) in the same Rex session, send them the
;; region or file, start, focus and interrupt them.  Everything goes
;; through the `rex' CLI with the pane's own environment, so it targets
;; the session the frame is in.

(require 'project)
(require 'transient)
(require 'agent-shell-faces nil t)      ; picker colors, as in agent-shell

(defvar rex-agent-names '("claude" "codex" "opencode" "pi")
  "Foreground argv0 values that mark a pane as an agent.")

(defvar rex-agent-command '("claude")
  "Command `rex-agent-new' runs in the new pane.")

(defvar rex-agent--last nil
  "Block ID of the agent last sent to.")

;;;###autoload
(defun rex-agent-p ()
  "Non-nil if the selected frame runs in a Rex pane."
  (getenv "REX_BLOCK" (selected-frame)))

(defun rex-agent--rex (&rest args)
  "Run rex with ARGS in this frame's pane environment and return stdout."
  (unless (rex-agent-p) (user-error "This frame is not in a Rex pane"))
  (let ((process-environment (frame-parameter nil 'environment))
        (rex (expand-file-name "rex" (getenv "REX_BIN_DIR" (selected-frame)))))
    (with-temp-buffer
      (unless (zerop (apply #'call-process rex nil t nil args))
        (error "rex %s: %s" (car args) (string-trim (buffer-string))))
      (buffer-string))))

;;;###autoload
(defun rex-agent-report-pwd ()
  "Report the selected buffer's `default-directory' to Rex with OSC 7.
For `post-command-hook'; sends only when the directory changed."
  (when-let* (((rex-agent-p))
              ((not (file-remote-p default-directory)))
              (dir (expand-file-name default-directory))
              ((not (equal dir (frame-parameter nil 'rex-agent--pwd)))))
    (set-frame-parameter nil 'rex-agent--pwd dir)
    (require 'url-util)
    (send-string-to-terminal
     (format "\e]7;file://%s%s\e\\" (system-name)
             (url-hexify-string dir url-path-allowed-chars)))))

(defconst rex-agent--list-lua "
local names = {%s}
local out = {}
local view = rex.call('session.view', {session_id = rex.session_id})
for _, w in ipairs(view.windows or {}) do
  for _, l in ipairs(w.layers or {}) do
    for _, b in ipairs(l.blocks or {}) do
      local ok, p = pcall(rex.call, 'block.method',
        {session_id = rex.session_id, block_id = b.block_id, method = 'process'})
      local fg = ok and p and p.foreground
      if fg and names[fg.argv0] then
        local tok, t = pcall(rex.call, 'block.method',
          {session_id = rex.session_id, block_id = b.block_id, method = 'title'})
        out[#out+1] = {block_id = b.block_id, agent = fg.argv0, cwd = fg.cwd,
                       title = tok and t and t.title or ''}
      end
    end
  end
end
return out")

(defun rex-agent--list ()
  "Agent panes in this frame's Rex session, as alists."
  (let* ((names (mapconcat (lambda (n) (format "[%S]=true" n)) rex-agent-names ","))
         (json (rex-agent--rex "do" "-s" (rex-agent-p) "--json"
                               "-e" (format rex-agent--list-lua names)))
         (agents (json-parse-string json :object-type 'alist :array-type 'list)))
    (and (consp (car-safe agents)) agents)))   ; `{}' or `null' when none

(defun rex-agent--describe (a)
  (concat (propertize (format "%-8s" (alist-get 'agent a)) 'face 'agent-shell-buffer-name)
          " "
          (propertize (truncate-string-to-width (or (alist-get 'title a) "") 40 nil ?\s)
                      'face 'agent-shell-session-title)
          " "
          (propertize (abbreviate-file-name (or (alist-get 'cwd a) ""))
                      'face 'agent-shell-session-directory)
          "  "
          (propertize (substring (alist-get 'block_id a) -6) 'face 'agent-shell-session-id)))

(defun rex-agent--pick (&optional ask)
  "Return an agent pane: the last one used, the only one, or ASK."
  (let ((agents (or (rex-agent--list)
                    (user-error "No agent pane in this Rex session (C-c a n starts one)"))))
    (or (and (not ask)
             (seq-find (lambda (a) (equal (alist-get 'block_id a) rex-agent--last)) agents))
        (and (not ask) (null (cdr agents)) (car agents))
        ;; Last-used agent first and as the default, so RET picks it.
        (let* ((last (seq-find (lambda (a) (equal (alist-get 'block_id a) rex-agent--last)) agents))
               (choices (mapcar (lambda (a) (cons (rex-agent--describe a) a))
                                (if last (cons last (remq last agents)) agents))))
          (cdr (assoc (completing-read
                       (let ((d (cdar choices)))
                         (format-prompt "Agent" (string-trim (format "%s %s" (alist-get 'agent d)
                                                                     (or (alist-get 'title d) "")))))
                       choices nil t nil nil (caar choices))
                      choices))))))

(defun rex-agent--target (ask)
  (let ((a (rex-agent--pick ask)))
    (setq rex-agent--last (alist-get 'block_id a))
    a))

(defun rex-agent--paste (a text)
  "Paste TEXT into agent A's prompt without submitting it, then focus A."
  (let ((block (alist-get 'block_id a)))
    (rex-agent--rex "send" "-b" block (concat "\e[200~" text "\e[201~"))
    (rex-agent--rex "focus" block)))

(defun rex-agent--file-name (a &optional file)
  "FILE (default this buffer's), relative to agent A's directory when inside it."
  (let* ((file (directory-file-name   ; resolves `.', `..' and a trailing /
                (expand-file-name
                 (or file buffer-file-name (user-error "Buffer is not visiting a file")))))
         (cwd (alist-get 'cwd a))
         (name (if (and cwd (file-in-directory-p file cwd)
                        (not (file-equal-p file cwd)))
                   (file-relative-name file cwd)
                 file)))
    (if (file-directory-p file) (file-name-as-directory name) name)))

;;;###autoload
(defun rex-agent-send ()
  "Send the region, or else a mention of this file, to an agent pane.
In Dired, mention the marked files, or the file at point.
Always asks which agent; RET picks the last one used."
  (interactive)
  (let* ((files (and (derived-mode-p 'dired-mode) (dired-get-marked-files)))
         (a (rex-agent--target t))
         (file (unless files (rex-agent--file-name a))))
    (rex-agent--paste
     a (cond
        (files (mapconcat (lambda (f) (format "@%s " (rex-agent--file-name a f))) files ""))
        ((use-region-p)
           (let* ((beg (region-beginning)) (end (region-end))
                  ;; A region ending at a line start doesn't include that line.
                  (last (if (and (> end beg) (eq (char-before end) ?\n)) (1- end) end))
                  (l1 (line-number-at-pos beg)) (l2 (line-number-at-pos last)))
             (if (equal (alist-get 'agent a) "claude")
                 ;; Claude Code's own IDE mention; it reads the range itself.
                 (if (= l1 l2) (format "@%s#L%d " file l1)
                   (format "@%s#L%d-%d " file l1 l2))
               (format "%s:%d-%d\n```\n%s\n```\n" file l1 l2
                       (buffer-substring-no-properties beg last)))))
        (t (format "@%s " file))))
    (deactivate-mark)))

;;;###autoload
(defun rex-agent-focus (ask)
  "Focus an agent pane; with prefix argument ASK, choose which."
  (interactive "P")
  (rex-agent--rex "focus" (alist-get 'block_id (rex-agent--target ask))))

;;;###autoload
(defun rex-agent-switch ()
  "Choose an agent pane in this Rex session and focus it."
  (interactive)
  (rex-agent-focus t))

;;;###autoload
(defun rex-agent-new (&rest args)
  "Start `rex-agent-command' plus ARGS in a pane right of this one."
  (interactive)
  ;; --interactive reads ~/.zshrc, where mise puts its tools on PATH.
  (apply #'rex-agent--rex "run" "--interactive" "--split" "right" "-b" (rex-agent-p)
         "-c" (expand-file-name (project-root (project-current t)))
         "--" (append rex-agent-command args)))

;;;###autoload
(defun rex-agent-resume ()
  "Pick a past session of `rex-agent-command' to resume in a new pane."
  (interactive)
  (rex-agent-new "--resume"))

;;;###autoload
(defun rex-agent-interrupt ()
  "Press Escape in the agent pane."
  (interactive)
  (rex-agent--rex "send-key" "-b" (alist-get 'block_id (rex-agent--target nil)) "escape"))

;;;###autoload (autoload 'rex-agent-menu "rex-agent" nil t)
(transient-define-prefix rex-agent-menu ()
  "Agents in this Rex session."
  [["Agent"
    ("a" "Focus" rex-agent-focus)
    ("b" "Switch" rex-agent-switch)
    ("n" "New" rex-agent-new)
    ("L" "Resume" rex-agent-resume)]
   ["Send"
    ("SPC" "Region / file" rex-agent-send)]
   ["Session"
    ("r" "Review…" agent-shell-review-menu)
    ("k" "Interrupt" rex-agent-interrupt)]])

(provide 'rex-agent)
;;; rex-agent.el ends here
