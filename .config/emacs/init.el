;; -*- lexical-binding: t; -*-
(require 'package)
(setq ring-bell-function 'ignore)
(tool-bar-mode -1)
(menu-bar-mode -1)
(put 'upcase-region 'disabled nil)
(set-scroll-bar-mode nil)
(add-to-list 'load-path  "~/.config/emacs/my")
(let ((dir "~/.config/emacs/my/")
      (file "~/.config/emacs/my/my-loaddefs.el"))
  (loaddefs-generate dir file)
  (load file nil t))
(setq custom-file "~/.config/emacs/custom.el")
(load custom-file)
(setq backup-directory-alist `(("." . "~/.config/emacs/saves")))
(setq auto-save-file-name-transforms `((".*" "~/.config/emacs/auto-saves/" t)))
(setq lock-file-name-transforms
  '((".*" "~/.config/emacs/lock" t)))
(setq backup-by-copying t)
(setq treesit-extra-load-path '("/usr/local/lib"))

;; set package.el repositories
(add-to-list 'package-archives '("gnu" . "https://elpa.gnu.org/packages/"))
(add-to-list 'package-archives '("melpa" . "https://melpa.org/packages/"))
(add-to-list 'package-archives '("nongnu" . "https://elpa.nongnu.org/nongnu/"))
;; (add-to-list 'package-archives '("org" . "https://orgmode.org/elpa/"))

(package-initialize)

(use-package kladblok
  :load-path "~/Programming/Probe/dayblock"
  :demand t
  :bind
  (;; ("C-c j" . noboo-menu)
    ("C-c g" . kladblok-menu)))

(use-package project
  :demand t
  :config
  (add-to-list 'project-vc-extra-root-markers "Containerfile"))

(use-package org-latex-preview
  :load-path "~/Programming/ThirdParty/org-mode/lisp"
  :demand t
  :config
  ;; Increase preview width
  (plist-put org-latex-preview-appearance-options :page-width 0.8)
  (plist-put org-latex-preview-appearance-options :zoom 1.6))

(use-package org
  ;; Local checkout; run `make autoloads' there after pulling.
  :load-path "~/Programming/ThirdParty/org-mode/lisp"
  :bind
  (("C-c x" . org-agenda))
  :config
  (setq org-image-actual-width 0.8)

  ;; ;; Use dvisvgm to generate previews
  ;; ;; You don't need this, it's the default:
  ;; (setq org-latex-preview-process-default 'dvisvgm)

  ;; Turn on `org-latex-preview-mode', it's built into Org and much faster/more
  ;; featured than org-fragtog. (Remember to turn off/uninstall org-fragtog.)
  (add-hook 'org-mode-hook 'org-latex-preview-mode)

  ;; ;; Block C-n, C-p etc from opening up previews when using `org-latex-preview-mode'
  ;; (setq org-latex-preview-mode-ignored-commands
  ;;       '(next-line previous-line mwheel-scroll
  ;;         scroll-up-command scroll-down-command))

  ;; ;; Enable consistent equation numbering
  ;; (setq org-latex-preview-numbered t)

  ;; Bonus: Turn on live previews.  This shows you a live preview of a LaTeX
  ;; fragment and updates the preview in real-time as you edit it.
  ;; To preview only environments, set it to '(block edit-special) instead
  (setq org-latex-preview-mode-display-live t)

  ;; More immediate live-previews -- the default delay is 1 second
  (setq org-latex-preview-mode-update-delay 0.25)

  (defun my/org-latex-preview-uncenter (ov)
    (overlay-put ov 'before-string nil))
  (defun my/org-latex-preview-recenter (ov)
    (overlay-put ov 'before-string (overlay-get ov 'justify)))
  (defun my/org-latex-preview-center (ov)
    (save-excursion
      (goto-char (overlay-start ov))
      (when-let* ((elem (org-element-context))
                   ((or (eq (org-element-type elem) 'latex-environment)
                      (string-match-p "^\\\\\\[" (org-element-property :value elem))))
                   (img (overlay-get ov 'display))
                   (prop `(space :align-to (- center (0.55 . ,img))))
                   (justify (propertize " " 'display prop 'face 'default)))
        (overlay-put ov 'justify justify)
        (overlay-put ov 'before-string (overlay-get ov 'justify)))))
  (define-minor-mode org-latex-preview-center-mode
    "Center equations previewed with `org-latex-preview'."
    :global nil
    (if org-latex-preview-center-mode
      (progn
        (add-hook 'org-latex-preview-overlay-open-functions
          #'my/org-latex-preview-uncenter nil :local)
        (add-hook 'org-latex-preview-overlay-close-functions
          #'my/org-latex-preview-recenter nil :local)
        (add-hook 'org-latex-preview-overlay-update-functions
          #'my/org-latex-preview-center nil :local))
      (remove-hook 'org-latex-preview-overlay-close-functions
        #'my/org-latex-preview-recenter)
      (remove-hook 'org-latex-preview-overlay-update-functions
        #'my/org-latex-preview-center)
      (remove-hook 'org-latex-preview-overlay-open-functions
        #'my/org-latex-preview-uncenter)))

  (add-to-list 'org-file-apps '("\\.svg\\'" . "/Applications/Inkscape.app/Contents/MacOS/inkscape %s"))
  (setq org-image-actual-width nil)
  (setq org-image-max-width 'fill-column)
  (setq org-image-align 'left)
  (setq org-startup-with-inline-images t)

  (defun org-image-resize (&optional frame)
    (when (derived-mode-p 'org-mode)
      (if (< (window-total-width) 80)
        (setq org-image-actual-width (window-pixel-width))
        (setq org-image-actual-width (* 80 (window-font-width))))
      (org-link-preview-refresh)))

  (add-hook 'window-size-change-functions 'org-image-resize)
  (advice-add 'text-scale-adjust :after (lambda (&rest _) (org-image-resize)))

  (setq org-preview-latex-default-process 'mydvisvgm)
  (add-to-list 'org-preview-latex-process-alist
    '(mydvisvgm :programs ("latex" "dvisvgm") :description "dvi > svg"
       :message
       "you need to install the programs: latex and dvisvgm."
       :image-input-type "dvi" :image-output-type "svg"
       :latex-compiler
       ("%l -interaction nonstopmode -output-directory %o %f")
       :latex-precompiler
       ("%l -output-directory %o -ini -jobname=%b \"&%L\" mylatexformat.ltx %f")
       :image-converter
       ("dvisvgm --page=1- --optimize --clipjoin --relative --no-fonts -v3 --message='processing page {?pageno}: output written to {?svgpath}' --exact-bbox --bbox=preview -o %B-%%9p.svg %f")))
  (add-to-list 'project-vc-extra-root-markers "Tectonic.toml")
  (add-to-list 'org-preview-latex-process-alist
    '(tectonic
       :programs ("tectonic" "convert")
       :description "pdf > png"
       :message "you need install the programs: tectonic and imagemagick."
       :image-input-type "pdf"
       :image-output-type "png"
       :image-size-adjust (1.0 . 1.0)
       :latex-compiler
       ("tectonic -Z shell-escape-cwd=%o --outfmt pdf --outdir %o %f")
       :image-converter
       ("convert -density %D -trim -antialias %f -quality 300 %O")))

  (defun my/org-create-and-open-drawing ()
    "Insert a timestamped SVG drawing link, create the file, and open in Inkscape."
    (interactive)
    (let* ((dir "drawings/")
            (filename (concat "sketch-" (format-time-string "%Y%m%d-%H%M%S") ".svg"))
            (fullpath (expand-file-name filename dir)))
      ;; Ensure drawings dir exists
      (unless (file-directory-p dir)
        (make-directory dir))
      ;; Create minimal SVG if it doesn't exist
      (unless (file-exists-p fullpath)
        (if (file-exists-p "~/.config/emacs/inkscapel/template.svg")
          (copy-file "~/.config/emacs/inkscapel/template.svg" fullpath)
          (with-temp-file fullpath
            (insert "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"no\"?>\n"
              "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" width=\"1024\" height=\"768\">\n"
              "</svg>"))))
      ;; Insert link in org buffer
      (insert (format "[[file:%s]]\n" fullpath))
      (org-display-inline-images)
      ;; Open in Inkscape
      (start-process "inkscape" nil "/Applications/Inkscape.app/Contents/MacOS/inkscape" fullpath)))

  (global-set-key (kbd "C-c d") 'my/org-create-and-open-drawing)

  (defun my/postcommand()
    (cond
      ((equal this-command nil)
        (org-display-inline-images))))


  (add-hook 'post-command-hook #'my/postcommand t)
  (setq org-directory "~/Sync/my/notes")
  (setq org-agenda-files (list org-directory))
  (kladblok-add-to-agenda nil "log")
  (kladblok-add-to-agenda nil nil "agenda")
  (setq org-use-speed-commands t)
  (setq org-todo-keywords
    '((sequence "TODO" "|" "DONE" "NOTPLANNED")))
  (setq org-export-backends '(ascii html icalendar latex odt md))

  (defvar my/org-agenda--updating-clockreport nil
    "Guard to prevent advice recursion when we trigger a redo.")

  (defun my/org-agenda-update-clockreport-match (&rest _)
    "After any agenda filter change, refresh :match in
`org-agenda-clockreport-parameter-plist' to reflect it."
    (pp "update clockreport match")
    (when (and (derived-mode-p 'org-agenda-mode)
            (not my/org-agenda--updating-clockreport))
      (let* ((match (mapconcat #'identity org-agenda-filter "&"))
              (my/org-agenda--updating-clockreport t))
        (setq org-agenda-clockreport-parameter-plist
          (plist-put (copy-sequence org-agenda-clockreport-parameter-plist)
            :match (unless (string-empty-p match) match)))
        (pp org-agenda-clockreport-parameter-plist))))

  (defun my/org-timestamp-up-or-insert ()
    (interactive)
    (if (org-at-timestamp-p 'lax)
      (call-interactively #'org-timestamp-up)
      (call-interactively #'self-insert-command)))

  (defun my/org-timestamp-down-or-insert ()
    (interactive)
    (if (org-at-timestamp-p 'lax)
      (call-interactively #'org-timestamp-down)
      (call-interactively #'self-insert-command)))

  (defun my/org-timestamp-down-day-or-insert ()
    (interactive)
    (if (org-at-timestamp-p 'lax)
      (call-interactively #'org-timestamp-down-day)
      (call-interactively #'self-insert-command)))

  (defun my/org-timestamp-up-day-or-insert ()
    (interactive)
    (if (org-at-timestamp-p 'lax)
      (call-interactively #'org-timestamp-up-day)
      (call-interactively #'self-insert-command)))

  (define-key org-mode-map (kbd "M-p") #'org-metaup)
  (define-key org-mode-map (kbd "M-n") #'org-metadown)


  (define-key org-mode-map (kbd "K") #'my/org-timestamp-up-or-insert)
  (define-key org-mode-map (kbd "J") #'my/org-timestamp-down-or-insert)
  (define-key org-mode-map (kbd "H") #'my/org-timestamp-down-day-or-insert)
  (define-key org-mode-map (kbd "L") #'my/org-timestamp-up-day-or-insert)
  (let ((map org-read-date-minibuffer-local-map))
    ;; day
    (define-key map (kbd "L")
      (lambda () (interactive) (org-eval-in-calendar '(calendar-forward-day 1))))
    (define-key map (kbd "H")
      (lambda () (interactive) (org-eval-in-calendar '(calendar-backward-day 1))))
    ;; week
    (define-key map (kbd "J")
      (lambda () (interactive) (org-eval-in-calendar '(calendar-forward-week 1))))
    (define-key map (kbd "K")
      (lambda () (interactive) (org-eval-in-calendar '(calendar-backward-week 1)))))

  (advice-add 'org-agenda-filter :after #'my/org-agenda-update-clockreport-match)

  (setq org-fold-show-context-detail '((default . canonical)))
  (setq org-refile-targets
    `((nil :maxlevel . 3)
       (,(append
           (kladblok-get-paths nil nil "agenda")
           (kladblok-get-paths nil "log"))
         :maxlevel . 1)))
  (setq org-confirm-babel-evaluate nil)
  (setq org-startup-folded t)
  (setq org-default-notes-file (concat org-directory "/agenda.org"))
  (setq org-datetree-add-timestamp t)
  (setq org-capture-templates
    '(("j" "Journal" entry (file+olp+datetree "~/Sync/my/notes/agenda.org")
        "* %?\n  Entered on %U\n  %i\n  %a")
       ("e" "Event" entry (file+olp+datetree "~/Sync/my/notes/agenda.org")
         "* %?\n  SCHEDULED: %T\n %i\n  %a")
       ("d" "Deadline" entry (file+olp+datetree "~/Sync/my/notes/agenda.org")
         "* %?\n  DEADLINE: %T\n %i\n  %a")))
  (defun my/goto-today-journal-entry ()
    "Go to today's journal entry in the datetree and narrow to subtree."
    (interactive)
    (find-file "~/Sync/my/notes/notes.org")
    (widen)
    (org-datetree-find-date-create (calendar-current-date))
    (org-narrow-to-subtree))
  (setq org-export-async-init-file "~/.config/emacs/org-async-init.el")
  (add-hook 'org-mode-hook 'org-indent-mode)
  (defvar-keymap my/org/repeat
    :repeat t
    "t" #'org-todo))

(use-package dayblock
  :load-path "~/Programming/Probe/dayblock"
  :bind ("C-c b" . dayblock))

(use-package visual-regexp
  :ensure t)

(use-package phi-search
  :ensure t
  :bind (("C-s" . phi-search)
          ("C-r" . phi-search-backward)))

(use-package undo-tree
  :ensure t
  :config
  (keymap-global-set "C-\\" 'undo-tree-undo)
  (keymap-global-set "C-|" 'undo-tree-redo)
  (setq undo-tree-history-directory-alist '(("." . "~/.config/emacs/undo-tree")))
  (global-undo-tree-mode))

;; Persist history over Emacs restarts. Vertico sorts by history position.
(use-package savehist
  :ensure t
  :init
  (savehist-mode))

(defun my/code ()
  "Go to VScode"
  (interactive)
  (start-process
    "code" nil "code" "--goto"
    (string-join
      (list (buffer-file-name) (int-to-string (line-number-at-pos))) ":")))

(defun my/open () (interactive) (start-process "open" nil "f"))

(use-package clipetty
  :ensure t
  :config
  (global-clipetty-mode))

(defun my/flex-noinsert-try-completion (string table pred point)
  "Flex `try-completion' that never auto-extends the input on TAB.

Keeps flex's filtering and scoring but suppresses the merge:

  - no candidates           -> nil   (no match)
  - exactly one candidate   -> complete it fully
  - two or more candidates  -> return STRING unchanged, so TAB only
							   pops the *Completions* list.

STRING, TABLE, PRED and POINT are the usual `try-completion' args."
  (let ((all (completion-flex-all-completions string table pred point)))
	(cond
	 ((null all) nil)
	 ((= (safe-length all) 1)
	  (let ((sole (car all)))
		(if (string= sole string) t (cons sole (length sole)))))
	 (t (cons string point)))))

;; Register the `flex-noinsert' style: same filtering/sorting as
;; `flex', but with the wrapper above as its try function.
(add-to-list 'completion-styles-alist
			 '(flex-noinsert
			   my/flex-noinsert-try-completion
			   completion-flex-all-completions
			   "Flex matching that never extends input on TAB."))

;; Reuse flex's metadata tweak so *Completions* sorts by flex score.
(put 'flex-noinsert 'completion--adjust-metadata
	 'completion--flex-adjust-metadata)

(defun my/completions-select-first (&rest _)
  "Put point on the first *Completions* candidate if none is selected.
Skip when there is a default and no input yet, so RET still takes it."
  (when-let* (((not (and minibuffer-default
                         (string-empty-p (minibuffer-contents)))))
              (win (minibuffer--completions-visible)))
    (with-current-buffer (window-buffer win)
      (goto-char (window-point win))
      (unless (get-text-property (point) 'completion--string)
        (first-completion)
        (set-window-point win (point))))))

(define-minor-mode my/completions-preselect-mode
  "Always preselect the first candidate in *Completions*, like Vertico."
  :global t
  (if my/completions-preselect-mode
      (advice-add 'minibuffer-completion-help :after #'my/completions-select-first)
    (advice-remove 'minibuffer-completion-help #'my/completions-select-first)))

(defun my/completions-sort (completions)
  "Sort COMPLETIONS by history, but keep \"./\" ahead of \"../\"."
  (let ((sorted (minibuffer-sort-by-history completions)))
    (if (member "./" sorted)
        (cons "./" (delete "./" sorted))
      sorted)))

(defun my/minibuffer-truncate-lines ()
  "Keep minibuffer lines unwrapped."
  (setq truncate-lines t))

(use-package minibuffer
  :ensure nil
  :bind ( :map minibuffer-visible-completions-up-down-map
	  ("C-n" . minibuffer-next-completion)
	  ("C-p" . minibuffer-previous-completion))
  :hook ((minibuffer-setup . cursor-intangible-mode)
	  (minibuffer-setup . my/minibuffer-truncate-lines))
  :config
  (define-advice completions--background-update (:before-while (&rest _) my/only-in-completion)
    "Drop eager updates that fire after the minibuffer has exited."
    (or (minibufferp nil t) completion-in-region-mode
      (progn (setq completions--background-update-timer nil) nil)))
  :custom
  (tab-always-indent 'complete)
  (completion-auto-help t)
  (completion-auto-select 'second-tab)
  (completion-eager-update t)
  (completion-eager-display t)
  (minibuffer-visible-completions 'up-down)
  (completion-ignore-case t)
  (completion-show-help nil)
  (completion-show-inline-help nil)
  (completion-styles '(partial-completion flex initials))
  (completion-category-overrides '((eglot-capf (styles flex-noinsert))))
  (completions-format 'one-column)
  (completions-max-height 10)
  (completions-sort #'my/completions-sort)
  (enable-recursive-minibuffers t)
  (read-buffer-completion-ignore-case t)
  (read-file-name-completion-ignore-case t)
  (minibuffer-prompt-properties
    '(read-only t intangible t cursor-intangible t face minibuffer-prompt))
  (minibuffer-depth-indicate-mode t)
  (minibuffer-electric-default-mode t))

;; Emacs minibuffer configurations.
(use-package emacs
  :ensure t
  :bind
  (("C-c f" . find-file-at-point)
    ("C-c o" . my/open))
  :config
  (setenv "PICKER" "dmenu.emacs")
  (column-number-mode)
  (repeat-mode)
  (global-display-line-numbers-mode)
  (load-theme 'doom-gruvbox)
  (my/completions-preselect-mode)
  :custom
  (window-sides-vertical t)
  (grep-command (cons "rg -i --no-ignore-vcs --vimgrep --no-column '' ." 46))
  (grep-find-command (cons "fd --no-ignore-vcs --ignore-case '' ." 35))

  ;; Enable indentation+completion using the TAB key.
  ;; `completion-at-point' is often bound to M-TAB.
  (tab-always-indent 'complete)

  ;; Emacs 30 and newer: Disable Ispell completion function.
  ;; Try `cape-dict' as an alternative.
  (text-mode-ispell-word-completion nil)

  ;; Hide commands in M-x which do not apply to the current mode.  Corfu
  ;; commands are hidden, since they are not used via M-x. This setting is
  ;; useful beyond Corfu.
  (read-extended-command-predicate #'command-completion-default-include-p)

  ;; Enable context menu. `vertico-multiform-mode' adds a menu in the minibuffer
  ;; to switch display modes.
  (context-menu-mode t)
  ;; Support opening new minibuffers from inside existing minibuffers.
  (enable-recursive-minibuffers t)
  ;; Hide commands in M-x which do not work in the current mode.  Vertico
  ;; commands are hidden in normal buffers. This setting is useful beyond
  ;; Vertico.
  (read-extended-command-predicate #'command-completion-default-include-p)
  ;; Do not allow the cursor in the minibuffer prompt
  (minibuffer-prompt-properties
    '(read-only t cursor-intangible t face minibuffer-prompt)))

(use-package orderless
  :ensure t
  :custom
  ;; Configure a custom style dispatcher (see the Consult wiki)
  ;; (orderless-style-dispatchers '(+orderless-consult-dispatch orderless-affix-dispatch))
  ;; (orderless-component-separator #'orderless-escapable-split-on-space)
  (completion-styles '(orderless basic))
  ;; (completion-category-overrides '((file (styles partial-completion))))
  (completion-category-defaults nil) ;; Disable defaults, use our settings
  (completion-pcm-leading-wildcard t)) ;; Emacs 31: partial-completion behaves like substring

;; Use Dabbrev with Corfu!
(use-package dabbrev
  :ensure t
  :demand t
  ;; Swap M-/ and C-M-/
  :bind (("M-/" . dabbrev-completion)
          ("C-M-/" . dabbrev-expand))
  :config
  (add-to-list 'dabbrev-ignored-buffer-regexps "\\` ")
  (add-to-list 'dabbrev-ignored-buffer-modes 'authinfo-mode)
  (add-to-list 'dabbrev-ignored-buffer-modes 'doc-view-mode)
  (add-to-list 'dabbrev-ignored-buffer-modes 'pdf-view-mode)
  (add-to-list 'dabbrev-ignored-buffer-modes 'tags-table-mode)
  (defun my-capf-prepend-cape-dabbrev ()
    "Make `cape-dabbrev` the first CAPF in this buffer."
    (setq-local completion-at-point-functions
      (append (list #'cape-file #'cape-dabbrev)
        (remove #'cape-dabbrev completion-at-point-functions))))
  (add-hook 'after-change-major-mode-hook #'my-capf-prepend-cape-dabbrev))

(use-package tramp
  :config
  (setq tramp-remote-process-environment
    '("ENV=''"
       "TMOUT=0"
       "LC_CTYPE=''"
       "CDPATH="
       "HISTORY="
       "MAIL="
       "MAILCHECK="
       "MAILPATH="
       "PAGER=cat"
       "autocorrect="
       "correct="))
  (add-to-list 'tramp-remote-path 'tramp-own-remote-path)
  (add-hook 'after-change-major-mode-hook #'editorconfig-major-mode-hook)

  (connection-local-set-profile-variables
    'my-remote-direct-async
    '((tramp-direct-async-process . t)))

  (connection-local-set-profiles
    '(:protocol "ssh")            ; or narrow to ':protocol "ssh" :host "91.92.141.13"
    'my-remote-direct-async)

  ;; The ssh method defaults `tramp-direct-async' to ("-t" "-t"), which
  ;; allocates a pty.  Terminals (e.g. ghostel) need that pty, but pipe-based
  ;; clients such as agent-shell/acp speak JSON over stdin/stdout and break
  ;; when a pty is allocated.  So use "-T" (no pty) only for pipe processes.
  (defun my/tramp-direct-async-no-pty (orig-fn &rest args)
    "Disable pty allocation for TRAMP direct-async pipe processes."
    (let* ((connection-type (or (plist-get args :connection-type)
                                process-connection-type))
           (cell (assq 'tramp-direct-async
                       (cdr (assoc "ssh" tramp-methods)))))
      (if (and (eq connection-type 'pipe) cell)
          (let ((old (cdr cell)))
            (setcdr cell '("-T"))
            (unwind-protect (apply orig-fn args)
              (setcdr cell old)))
        (apply orig-fn args))))

  (with-eval-after-load 'tramp-sh
    (advice-add 'tramp-handle-make-process :around
                #'my/tramp-direct-async-no-pty)))

; (use-package yaml-pro
;   :ensure t
;   :config
;   (add-hook 'yaml-mode-hook 'yaml-ts-mode 100)
;   (add-hook 'yaml-ts-mode-hook 'yaml-pro-ts-mode 100)
;   (add-hook 'yaml-pro-ts-mode-hook (lambda () (setq-local indent-line-function 'yaml-indent-line)) 100)

;   (keymap-set yaml-pro-ts-mode-map "C-M-n" #'yaml-pro-ts-next-subtree)
;   (keymap-set yaml-pro-ts-mode-map "C-M-p" #'yaml-pro-ts-prev-subtree)
;   (keymap-set yaml-pro-ts-mode-map "C-M-u" #'yaml-pro-ts-up-level)
;   (keymap-set yaml-pro-ts-mode-map "C-M-d" #'yaml-pro-ts-down-level)
;   (keymap-set yaml-pro-ts-mode-map "C-M-k" #'yaml-pro-ts-kill-subtree)
;   (keymap-set yaml-pro-ts-mode-map "C-M-<backspace>" #'yaml-pro-ts-kill-subtree)
;   (keymap-set yaml-pro-ts-mode-map "C-M-a" #'yaml-pro-ts-first-sibling)
;   (keymap-set yaml-pro-ts-mode-map "C-M-e" #'yaml-pro-ts-last-sibling)

;   (keymap-set yaml-pro-ts-mode-map "M-<up>" #'yaml-pro-ts-move-subtree-up)
;   (keymap-set yaml-pro-ts-mode-map "M-<down>" #'yaml-pro-ts-move-subtree-down)
;   (keymap-set yaml-pro-ts-mode-map "C-c C-f" #'yaml-pro-fold-at-point)
;   (keymap-set yaml-pro-ts-mode-map "C-c C-o" #'yaml-pro-unfold-at-point)

;   (defvar-keymap my/yaml-pro/tree-repeat-mapo
;     :repeat t
;     "n" #'yaml-pro-ts-next-subtree
;     "p" #'yaml-pro-ts-prev-subtree
;     "u" #'yaml-pro-ts-up-level
;     "d" #'yaml-pro-ts-down-level
;     "m" #'yaml-pro-ts-mark-subtree
;     "k" #'yaml-pro-ts-kill-subtree
;     "a" #'yaml-pro-ts-first-sibling
;     "e" #'yaml-pro-ts-last-sibling
;     "SPC" #'my/yaml-pro/set-mark
;     "f" #'yaml-pro-fold-at-point
;     "o" #'yaml-pro-unfold-at-point
;     )

;   (defun my/yaml-pro/set-mark ()
;     (interactive)
;     (my/region/set-mark 'my/yaml-pro/set-mark))

;   (defun my/region/set-mark (command-name)
;     (if (eq last-command command-name)
;       (if (region-active-p)
;         (progn
;           (deactivate-mark)
;           (message "Mark deactivated"))
;         (activate-mark)
;         (message "Mark activated"))
;       (set-mark-command nil)))
;   )

(use-package editorconfig
  :ensure t
  :config
  (editorconfig-mode 1))

;; Example configuration for Consult
(use-package consult
  :ensure t
  ;; Replace bindings. Lazily loaded by `use-package'.
  :bind (;; C-c bindings in `mode-specific-map'
          ("C-c M-x" . consult-mode-command)
          ("C-c h" . consult-history)
          ("C-c k" . consult-kmacro)
          ("C-c m" . consult-man)
          ("C-c i" . consult-info)
          ([remap Info-search] . consult-info)
          ;; C-x bindings in `ctl-x-map'
          ("C-x M-:" . consult-complex-command)     ;; orig. repeat-complex-command
          ("C-x b" . consult-buffer)                ;; orig. switch-to-buffer
          ("C-x 4 b" . consult-buffer-other-window) ;; orig. switch-to-buffer-other-window
          ("C-x 5 b" . consult-buffer-other-frame)  ;; orig. switch-to-buffer-other-frame
          ("C-x t b" . consult-buffer-other-tab)    ;; orig. switch-to-buffer-other-tab
          ("C-x r b" . consult-bookmark)            ;; orig. bookmark-jump
          ("C-x p b" . consult-project-buffer)      ;; orig. project-switch-to-buffer
          ;; Custom M-# bindings for fast register access
          ("M-#" . consult-register-load)
          ("M-'" . consult-register-store)          ;; orig. abbrev-prefix-mark (unrelated)
          ("C-M-#" . consult-register)
          ;; Other custom bindings
          ("M-y" . consult-yank-pop)                ;; orig. yank-pop
          ;; M-g bindings in `goto-map'
          ("M-g e" . consult-compile-error)
          ("M-g r" . consult-grep-match)
          ("M-g f" . consult-flymake)               ;; Alternative: consult-flycheck
          ("M-g g" . consult-goto-line)             ;; orig. goto-line
          ("M-g M-g" . consult-goto-line)           ;; orig. goto-line
          ("M-g o" . consult-outline)               ;; Alternative: consult-org-heading
          ("M-g m" . consult-mark)
          ("M-g k" . consult-global-mark)
          ("M-g i" . consult-imenu)
          ("M-g I" . consult-imenu-multi)
          ;; M-s bindings in `search-map'
          ("M-s d" . consult-find)                  ;; Alternative: consult-fd
          ("M-s c" . consult-locate)
          ("M-s g" . consult-grep)
          ("M-s G" . consult-git-grep)
          ("M-s r" . consult-ripgrep)
          ("M-s l" . consult-line)
          ("M-s L" . consult-line-multi)
          ("M-s k" . consult-keep-lines)
          ("M-s u" . consult-focus-lines)
          ;; Isearch integration
          ("M-s e" . consult-isearch-history)
          :map isearch-mode-map
          ("M-e" . consult-isearch-history)         ;; orig. isearch-edit-string
          ("M-s e" . consult-isearch-history)       ;; orig. isearch-edit-string
          ("M-s l" . consult-line)                  ;; needed by consult-line to detect isearch
          ("M-s L" . consult-line-multi)            ;; needed by consult-line to detect isearch
          ;; Minibuffer history
          :map minibuffer-local-map
          ("M-s" . consult-history)                 ;; orig. next-matching-history-element
          ("M-r" . consult-history))                ;; orig. previous-matching-history-element

  ;; Enable automatic preview at point in the *Completions* buffer. This is
  ;; relevant when you use the default completion UI.
  ;; :hook (completion-list-mode . consult-preview-at-point-mode)

  ;; The :init configuration is always executed (Not lazy)
  :init

  ;; Tweak the register preview for `consult-register-load',
  ;; `consult-register-store' and the built-in commands.  This improves the
  ;; register formatting, adds thin separator lines, register sorting and hides
  ;; the window mode line.
  (advice-add #'register-preview :override #'consult-register-window)
  (setq register-preview-delay 0.5)

  ;; Use Consult to select xref locations with preview
  ;; (setq xref-show-xrefs-function #'consult-xref
  ;;   xref-show-definitions-function #'consult-xref)

  ;; Configure other variables and modes in the :config section,
  ;; after lazily loading the package.
  :config

  ;; Optionally configure preview. The default value
  ;; is 'any, such that any key triggers the preview.
  ;; (setq consult-preview-key 'any)
  ;; (setq consult-preview-key "M-.")
  ;; (setq consult-preview-key '("S-<down>" "S-<up>"))
  ;; For some commands and buffer sources it is useful to configure the
  ;; :preview-key on a per-command basis using the `consult-customize' macro.
  (consult-customize
    consult-theme :preview-key '(:debounce 0.2 any)
    consult-ripgrep consult-git-grep consult-grep consult-man
    consult-bookmark consult-recent-file consult-xref
    consult-source-bookmark consult-source-file-register
    consult-source-recent-file consult-source-project-recent-file
    ;; :preview-key "M-."
    :preview-key '(:debounce 0.4 any))

  ;; Optionally configure the narrowing key.
  ;; Both < and C-+ work reasonably well.
  (setq consult-narrow-key "<") ;; "C-+"

  ;; Optionally make narrowing help available in the minibuffer.
  ;; You may want to use `embark-prefix-help-command' or which-key instead.
  ;; (keymap-set consult-narrow-map (concat consult-narrow-key " ?") #'consult-narrow-help)
  )

;; Terminal frames (emacsclient -nw too): turn on the kitty keyboard
;; protocol's disambiguate mode so C-S-<letter>, M-<, M-{ etc. reach Emacs,
;; and decode its CSI u sequences. Reset strings turn it off on suspend/exit.
;; ponytail: C-g arrives as a CSI sequence, so it likely can't interrupt a
;; busy Emacs; switch to the kkp package if that bites.
(defun my/tty-kitty-keys ()
  "Turn on kitty disambiguate mode for this tty and decode its CSI u keys."
  (send-string-to-terminal "\e[>1u")
  (push "\e[<u" (terminal-parameter nil 'tty-mode-reset-strings))
  (push "\e[>1u" (terminal-parameter nil 'tty-mode-set-strings))
  (define-key input-decode-map "\e[27u" [?\e])
  ;; CSI <code>;<n>u where n-1 is a bitmask: 1 shift, 2 meta, 4 control.
  ;; The terminal sends the unshifted key (alt+< is `,' + shift + alt), so
  ;; fold shift into the symbol like GUI Emacs does: M-<, M-%, M-{, M-A.
  ;; ponytail: US layout only; other layouts need their own shifted pairs.
  (let ((plain "`1234567890-=[]\\;',./") (shifted "~!@#$%^&*()_+{}|:\"<>?"))
    (dolist (n '(2 3 4 5 6 7 8))
      (let ((mods (append (and (/= 0 (logand (1- n) 1)) '(shift))
                          (and (/= 0 (logand (1- n) 2)) '(meta))
                          (and (/= 0 (logand (1- n) 4)) '(control)))))
        (dotimes (i 95)
          (let* ((c (+ 32 i)) (m mods) (k (seq-position plain c)))
            (when (memq 'shift m)
              (cond (k (setq c (aref shifted k) m (remq 'shift m)))
                    ((and (<= ?a c ?z) (not (memq 'control m)))
                     (setq c (upcase c) m (remq 'shift m)))))
            (define-key input-decode-map (format "\e[%d;%du" (+ 32 i) n)
              (vector (event-convert-list (append m (list c)))))))
        ;; Special keys decode to GUI-style symbols (M-<backspace>, C-<return>),
        ;; falling back to their char form (M-DEL, C-RET) when unbound, as in GUI.
        (pcase-dolist (`(,code ,key ,char) '((127 backspace ?\d) (13 return ?\r)
                                             (9 tab ?\t) (27 escape ?\e)))
          (let ((ev (vector (event-convert-list (append mods (list key))))))
            (define-key input-decode-map (format "\e[%d;%du" code n) ev)
            (unless (lookup-key local-function-key-map ev)
              (define-key local-function-key-map ev
                (vector (event-convert-list (append mods (list char))))))))))))
(add-hook 'tty-setup-hook #'my/tty-kitty-keys)

(use-package terraform-mode
  :ensure t
  :config
  (setq terraform-format-on-save t)
  (add-hook 'terraform-mode-hook 'terraform-format-on-save-mode 100))

(use-package go-mode
  :ensure t
  :hook
  (go-mode .
    (lambda () (add-hook 'before-save-hook
                 (lambda ()
                   (eglot-code-action-organize-imports (point-min) (point-max)))
                 nil t)))
  :config
  (add-to-list 'project-vc-extra-root-markers "go.mod"))

(use-package dape
  :vc (:url "https://github.com/svaante/dape" :rev "0.26.0")
  :ensure t
  :preface
  ;; By default dape shares the same keybinding prefix as `gud'
  ;; If you do not want to use any prefix, set it to nil.
  ;; (setq dape-key-prefix "\C-x\C-a")

  :hook
  ;; Save breakpoints on quit
  (kill-emacs . dape-breakpoint-save)
  ;; Load breakpoints on startup
  (after-init . dape-breakpoint-load)

  :custom
  ;; Turn on global bindings for setting breakpoints with mouse
  (dape-breakpoint-global-mode +1)

  ;; Info buffers to the right
  ;; (dape-buffer-window-arrangement 'right)
  ;; Info buffers like gud (gdb-mi)
  ;; (dape-buffer-window-arrangement 'gud)
  ;; (dape-info-hide-mode-line nil)

  ;; Projectile users
  ;; (dape-cwd-function #'projectile-project-root)

  :config
  ;; Pulse source line (performance hit)
  (add-hook 'dape-display-source-hook #'pulse-momentary-highlight-one-line)

  ;; Save buffers on startup, useful for interpreted languages
  (add-hook 'dape-start-hook (lambda () (save-some-buffers t t)))

  ;; Kill compile buffer on build success
  (add-hook 'dape-compile-hook #'kill-buffer)
  (setq dape-buffer-window-arrangement 'right)

  ;; dlv command "ooh" command-args ["open" "exec" "--port=:autoport" "--" "dlv" "dap" "--listen" "127.0.0.1::autoport"] :args ["open" "url" "https://youtube.com"] :program "./cmd/ooh"
  (add-to-list 'dape-configs
    '(ooh-dlv .
       (modes (go-mode go-ts-mode)
         ensure dape-ensure-command
         command "ooh"
         command-args ("open" "exec" "--port=:autoport" "--" "dlv" "dap" "--listen" "127.0.0.1::autoport")
         command-cwd dape-command-cwd
         command-insert-stderr t
         port :autoport
         :request "launch"
         :type "go"
         :cwd "."
         :program ".")))
  )

(use-package multiple-cursors
  :ensure t
  :config
  (defvar-keymap my/mc/repeat
    :repeat t
    "n" #'mc/mark-next-like-this
    "p" #'mc/mark-previous-like-this
    "N" #'mc/skip-to-next-like-this
    "P" #'mc/skip-to-previous-like-this
    "," #'mc/remove-current-cursor
    "(" #'mc/cycle-backward
    ")" #'mc/cycle-forward)
  (add-hook 'multiple-cursors-mode-hook (lambda() (corfu-mode -1)))
  (global-set-key (kbd "C-c n") 'mc/mark-next-like-this)
  (global-set-key (kbd "C-c p") 'mc/mark-previous-like-this)
  (global-set-key (kbd "C-c N") 'mc/skip-to-next-like-this)
  (global-set-key (kbd "C-c P") 'mc/skip-to-previous-like-this)
  (global-set-key (kbd "C-c M-s") 'mc/edit-lines)
  (global-set-key (kbd "C-c s") 'vr/mc-mark)
  (global-set-key (kbd "C-c ,") 'mc/remove-current-cursor)
  (global-set-key (kbd "C-c M-(") 'mc/cycle-backward)
  (global-set-key (kbd "C-c M-)") 'mc/cycle-forward))

(defun my/pick-line-from-shell (command)
  "Run COMMAND, prompt user to pick one output line, return the chosen line."
  (let* ((out (string-trim-right (shell-command-to-string command)))
          (lines (split-string out "\n" t)))
    (completing-read "Pick: " lines nil (lambda (input) input))))

(defun my/issue ()
  "Get issue number."

  (interactive)
  (let ((issue
          (my/pick-line-from-shell "{ echo 000; gh issue list --assignee='ivi-vink'; }")))
    (save-match-data (when (string-match "\\([0-9]+\\).*" issue) (match-string 1 issue)))))

(defun my/issue-insert (&optional keyword)
  "Insert KEYWORD (default \"issue:\") followed by a picked issue reference."

  (interactive)
  (insert (format "%s #%s" (or keyword "issue:") (my/issue))))

(defun my/issue-link-insert ()
  "Insert a GitHub keyword that links the pull request to a picked issue."

  (interactive)
  (my/issue-insert (completing-read "Keyword: " '("Closes" "Fixes" "Resolves"))))

(defun my/issue-commit ()
  "Make a commit with a message starting with ISSUE-ID."

  (interactive)
  (let
    ((id (my/issue)))
    (magit-commit-create
      (append
        (list "-e" (format "--trailer=issue:#%s" id))
        (magit-commit-arguments)))
    ))

(use-package magit
  :ensure t
  :bind
  ("C-x g" . magit-status)
  :config
  (transient-append-suffix 'magit-commit "c" '("I" "Issue commit" my/issue-commit)))

(use-package forge
  :ensure t
  :config
;; (GITHOST APIHOST WEBHOST CLASS).

;; - GITHOST is the host used to access repositories on the forge using
;;   Git.

;; - APIHOST is the host used to access the forge’s API.  For some forges
;;   the isn’t just a host, but a host followed by the path to the API’s
;;   endpoint.

;; - WEBHOST is the host used to access repositories on this forge using
;;   a browser.  The IDs used to identify repositories from the forge in
;;   the local database also derives from this value.

;; - CLASS is the class to be used for repositories from the forge.
  (add-to-list
    'forge-alist
    (list "ssh.dev.azure.com:v3" "dev.azure.com/%o/_apis" "dev.azure.com" 'forge-ado-repository))
  (defclass forge-ado-repository (forge-unusedapi-repository)
    ((discussions-url-format     :initform "https://%h/%o/%n/discussions")
      (discussion-url-format      :initform "https://%h/%o/%n/discussions/%i")
      (discussion-post-url-format :initform "https://%h/%o/%n/discussions/%i#discussioncomment-%I")
      (issues-url-format          :initform "https://%h/%o/%n/issues")
      (issue-url-format           :initform "https://%h/%o/%n/issues/%i")
      (issue-post-url-format      :initform "https://%h/%o/%n/issues/%i#issuecomment-%I")
      (pullreqs-url-format        :initform "https://%h/%o/_git/%n/pullrequests")
      (pullreq-url-format         :initform "https://%h/%o/%n/pull/%i")
      (pullreq-post-url-format    :initform "https://%h/%o/%n/pull/%i#issuecomment-%I")
      (commit-url-format          :initform "https://%h/%o/_git/%n/commit/%r")
      (branch-url-format          :initform "https://%h/%o/_git/%n/commits?itemVersion=GB%r")
      (remote-url-format          :initform "https://%h/%o/%n")
      (blob-url-format            :initform "https://%h/%o/%n/blob/%r/%f")
      (create-issue-url-format    :initform "https://%h/%o/%n/issues/new")
      (create-pullreq-url-format  :initform "https://%h/%o/%n/compare")
      (pullreq-refspec            :initform "+refs/pull/*/head:refs/pullreqs/*"))))

(use-package latex)
(use-package auctex
  :ensure t
  :config
  (setq TeX-engine-alist '((default
                             "Tectonic"
                             "tectonic -X compile -f plain %T"
                             "tectonic -X watch"
                             nil)))
  (setq LaTeX-command-style '(("" "%(latex)")))
  (setq TeX-process-asynchronous t
    TeX-check-TeX nil
    TeX-engine 'default)

  (let ((tex-list (assoc "TeX" TeX-command-list))
         (latex-list (assoc "LaTeX" TeX-command-list)))
    (setf (cadr tex-list) "%(tex)"
      (cadr latex-list) "%l"))
  (TeX-source-correlate-mode)

  (when (executable-find "zathura")
    (add-to-list 'TeX-view-program-selection
      '(output-pdf "Zathura")))
  (when (executable-find "sioyek")

    (add-to-list 'TeX-view-program-selection
      '(output-pdf "Sioyek")))
  )

(defun without-flags (args-list)
  (seq-filter (lambda (args) (not (string-match "\\-" args))) args-list))

(defun without-flags-other (args-list)
  (cond
    ((seq-filter (lambda (args) (string-match "\\-" args)) args-list)
      (append (seq-filter (lambda (args) (not (string-match "\\-" args))) args-list) '("")))
    (args-list)))

(defun pcomplete/pistarchio ()
  (let*
    ((cmd (without-flags-other pcomplete-args))
      (args (string-join (butlast cmd)  " "))
      (subcmds (cdr (pcomplete-from-help (concat args " --help") :margin "^  " :argument "[a-z]+" :narrow-start "\n\n"))))
    (while (not (member (car (last cmd)) subcmds))
      (message (concat args " group: " (car (last cmd))))

      (pcomplete-here* (completion-table-merge
		        subcmds
		        (pcomplete-from-help (concat args " --help"))
		        )))
    (let ((subcmd (pcomplete-arg -1)))
      (message (concat args " subcmd: " subcmd))
      (if (pcomplete-match "\\`-" 0)
        (pcomplete-here (pcomplete-from-help
                          (concat args " --help"))
          (pcomplete-here (pcomplete-entries)))
        ))))

(defun y/auto-update-theme ()
  "Depending on time use different theme."
  ;; very early => gruvbox-light, solarized-light, nord-light
  (let* ((hour (nth 2 (decode-time (current-time))))
         (theme (cond ((<= 7 hour 8)   'doom-gruvbox-light)
                      ((= 9 hour)      'doom-solarized-light)
                      ((<= 10 hour 16) 'doom-nord-light)
                      ((<= 17 hour 18) 'doom-gruvbox-light)
                      ((<= 19 hour 22) 'doom-oceanic-next)
                      (t               'doom-laserwave))))
    (when (not (equal (car custom-enabled-themes) theme))
      (mapc #'disable-theme custom-enabled-themes)
      (load-theme theme t))
    ;; run that function again next hour
    (run-at-time (format "%02d:%02d" (+ hour 1) 0) nil 'y/auto-update-theme)))

;; (use-package gruber-darker-theme
;;   :ensure t
;;   :config
;;   (load-theme 'gruber-darker t))

(use-package lsp-pyright
  :ensure t
  :custom
  (lsp-pyright-langserver-command "pyright"))  ; or lsp-deferred

(use-package auth-source-pass
  :ensure t
  :config
  (auth-source-pass-enable))

(use-package eglot
  :ensure nil
  :custom
  (eglot-autoshutdown t)
  (eglot-events-buffer-size 0) ;; EMACS-31 -- do we still need it?
  (eglot-events-buffer-config '(:size 0 :format full))
  (eglot-prefer-plaintext nil)
  (jsonrpc-event-hook nil)
  (eglot-code-action-indications nil) ;; EMACS-31 -- annoying as hell
  :init
  ;; Plain defvars, not defcustoms: :custom silently doesn't set them.
  (setq eglot-max-file-watches 500) ;; macOS kqueue = 1 fd per watch; default 10000 hits "Too many open files"
  ;; basedpyright watches the stdlib dir, which contains global site-packages; only watch project files
  (setq eglot-watch-files-outside-project-root nil)
  (fset #'jsonrpc--log-event #'ignore)

  (setq-default eglot-workspace-configuration (quote
                                                (:basedpyright.analysis (:diagnosticMode "workspace")
                                                 :gopls (:hints (:parameterNames t)))))

  (defun emacs-solo/eglot-setup ()
    "Setup eglot mode with specific exclusions."
    (unless (memq major-mode '(emacs-lisp-mode lisp-mode))
      (eglot-ensure)))

  (add-hook 'prog-mode-hook #'emacs-solo/eglot-setup)

  (with-eval-after-load 'eglot
    (add-to-list
      'eglot-server-programs
      '((tsx-ts-mode typescript-ts-mode js-mode js-jsx-mode js-ts-mode)
         . ("rass"
             "--"
             "typescript-language-server" "--stdio"
             "--"
             "eslint-lsp" "--stdio"
             "--"
             "tailwindcss-language-server" "--stdio"))))

  :bind (:map
          eglot-mode-map
          ("C-c l a" . eglot-code-actions)
          ("C-c l o" . eglot-code-action-organize-imports)
          ("C-c l r" . eglot-rename)
          ("C-c l d" . eglot-find-typeDefinition)
          ("C-c l i" . eglot-find-implementation)
          ("C-c l g" . eglot-find-declaration)
          ("C-c l f" . eglot-format))
  :config

  (defun my/eglot-basedpyright-refresh-after-revert ()
    "basedpyright keeps stale types in importers when a buffer is reverted."
    (when-let* (((eglot-managed-p))
                 (server (eglot-current-server))
                 ((seq-contains-p (plist-get (eglot-server-capable :executeCommandProvider)
                                    :commands)
                    "basedpyright.restartserver")))
      (eglot-execute-command server "basedpyright.restartserver" [])))

  (add-hook 'after-revert-hook #'my/eglot-basedpyright-refresh-after-revert)

  ;; Python subprojects in monorepos get their own root, so basedpyright finds .venv
  (add-to-list 'project-vc-extra-root-markers "pyproject.toml")
  (add-to-list 'eglot-server-programs
    '(python-mode . ("basedpyright-langserver" "--stdio"
                      "--" :initializationOptions
                      (:pyright (:disableOrganizeImports t))))))

(defun uv-activate ()
  "Activate Python environment managed by uv based on current project directory.
Looks for .venv directory in project root and activates the Python interpreter."
  (interactive)
  (let* ((project-root default-directory)
         (venv-path (expand-file-name ".venv" project-root))
         (python-path (expand-file-name
                       (if (eq system-type 'windows-nt)
                           "Scripts/python.exe"
                         "bin/python")
                       venv-path)))
    (if (file-exists-p python-path)
        (progn
          ;; Set Python interpreter path
          (setq python-shell-interpreter python-path)

          ;; Update exec-path to include the venv's bin directory
          (let ((venv-bin-dir (file-name-directory python-path)))
            (setq exec-path (cons venv-bin-dir
                                  (remove venv-bin-dir exec-path))))

          ;; Update PATH environment variable
          (setenv "PATH" (concat (string-remove-suffix "/" (file-name-directory python-path))
                                 path-separator
                                 (getenv "PATH")))

          ;; Update VIRTUAL_ENV environment variable
          (setenv "VIRTUAL_ENV" venv-path)

          (message "Activated UV Python environment at %s" venv-path))
      (error "No UV Python environment found in %s" project-root))))

(use-package paredit
  :ensure t
  :hook (lisp-interaction-mode . paredit-mode)
  :config
  (add-hook 'lisp-interaction-mode-hook
    (lambda ()
      (local-set-key (kbd "C-c C-j") #'eval-print-last-sexp))))

(use-package vterm
  :ensure t)

(use-package acp
  :ensure t)

(use-package agent-recall
  :ensure t
  :after agent-shell
  :config
  (setq agent-recall-search-paths '("~/Programming/"))
  (setq agent-recall-extra-transcript-dirs
    '((:dir "~/Sync/my/notes/roam")))
  (add-hook 'agent-shell-mode-hook #'agent-recall-track-sessions)
  ;; Session-id matching probes the transcript's Working_Directory; for
  ;; /ssh: transcripts that opens a TRAMP connection during reindex.
  (advice-add 'agent-recall--project-root-for-session :around
              (lambda (fn file) (let ((tramp-mode nil)) (funcall fn file)))))

(use-package agent-shell-tramp
  :vc (:url "https://github.com/junyi-hou/agent-shell-tramp")
  :after agent-shell
  :config
  (agent-shell-tramp-mode 1))

(use-package agent-shell-org-transcript
  :after agent-shell)

(use-package agent-shell-manager
  :after agent-shell)

(use-package rex-agent
  :autoload rex-agent-p
  :commands (rex-agent-menu rex-agent-new))

(defun my/agent-menu ()
  "Agent menu: Rex panes in a Rex terminal frame, agent-shell elsewhere."
  (interactive)
  (require 'agent-shell)
  (call-interactively (if (rex-agent-p) #'rex-agent-menu #'agent-shell-menu)))

(use-package agent-shell
  :ensure t
  :bind ("C-c a" . my/agent-menu)
  :config
  (require 'agent-recall)
  (require 'agent-shell-manager)

  (defun my/agent-shell-review (context)
    "Review CONTEXT in a new agent: a Rex pane in Rex, else an agent-shell."
    (let ((prompt (concat "Use the code-review skill to review " context ".")))
      (if (rex-agent-p)
          (rex-agent-new prompt)
        (agent-shell-insert
         :text prompt
         :submit t
         :shell-buffer (agent-shell--new-shell
                        :location (project-root (project-current t)))))))

  (defun my/agent-shell-review-file-name ()
    (or buffer-file-name (user-error "Buffer is not visiting a file")))

  (defmacro my/def-review (name &rest context)
    "Define review command NAME; CONTEXT is evaluated when it runs."
    `(defun ,name () (interactive) (my/agent-shell-review (progn ,@context))))

  (my/def-review my/review-worktree "the uncommitted changes in this git worktree")
  (my/def-review my/review-staged "the staged changes (git diff --cached)")
  (my/def-review my/review-last-commit "the last commit (HEAD)")
  (my/def-review my/review-branch "all changes on the current branch since it diverged from the default branch")
  (my/def-review my/review-pr (format "GitHub PR #%s" (read-string "PR number: ")))
  (my/def-review my/review-file (format "the file %s" (my/agent-shell-review-file-name)))
  (my/def-review my/review-region
    (unless (use-region-p) (user-error "No active region"))
    (format "lines %d-%d of %s"
            (line-number-at-pos (region-beginning))
            (line-number-at-pos (region-end))
            (my/agent-shell-review-file-name)))

  (transient-define-prefix agent-shell-review-menu ()
    "Review different contexts with the code-review skill."
    [["Git"
      ("w" "Worktree" my/review-worktree)
      ("s" "Staged" my/review-staged)
      ("c" "Last commit" my/review-last-commit)
      ("b" "Branch" my/review-branch)
      ("p" "PR" my/review-pr)]
     ["Buffer"
      ("f" "File" my/review-file)
      ("r" "Region" my/review-region)]])

  (transient-define-infix my/agent-shell-preferred-agent ()
    :class 'transient-lisp-variable
    :variable 'agent-shell-preferred-agent-config
    :description "Agent"
    :reader (lambda (prompt _initial _history)
              (cons 'auto
                    (intern (completing-read
                             prompt
                             (mapcar (lambda (config) (map-elt config :identifier))
                                     (agent-shell--resolved-agent-configs))
                             nil t)))))

  (transient-define-prefix agent-shell-menu ()
    "Agent shell commands."
    [["Shell"
       ("a" "Start/switch" agent-shell)
       ("n" "New shell" agent-shell-new-shell)
       ("A" my/agent-shell-preferred-agent)       ("t" "Toggle" agent-shell-toggle)
       ("b" "Switch buffer" agent-shell-switch-buffer)
       ("f" "Fork" agent-shell-fork)
       ("o" "Manager" agent-shell-manager-toggle)]
      ["Send"
        ("s" "File" agent-shell-send-file-to)
        ("SPC" "Region" agent-shell-send-region-to)
        ("i" "Screenshot" agent-shell-send-screenshot-to)]
      ["Session"
        ("r" "Review…" agent-shell-review-menu)
        ("k" "Interrupt" agent-shell-interrupt)
        ("m" "Model" agent-shell-set-session-model)
        ("M" "Mode" agent-shell-set-session-mode)
        ("?" "Help" agent-shell-help-menu)]
      ["Recall"
        ("/" "Search" agent-recall-search-live)
        ("B" "Browse" agent-recall-browse)
        ("L" "Load" agent-recall-resume)]])
  (add-to-list 'exec-path "~/.opencode/bin/")
  (setq agent-shell-opencode-default-model-id "opencode-go/deepseek-v4.1-flash")
  (setq agent-shell-preferred-agent-config '(auto . claude-code))
  (setq agent-shell-pi-environment
    (agent-shell-make-environment-variables
      "PIONATIVE_AI_KEY" (auth-source-pass-get 'secret "ai.pionerds.nl"))))

(defun my/remove-labels ()
  (dolist (topic (forge--list-topics
                  (forge--topics-spec :type 'issue :state 'open)
                  (forge-get-repository "https://github.com/pionative/quickstart")))
    (let* ((labels (oref topic labels))
           (filtered (seq-remove
                      (lambda (label)
			(member (cadr label) '("infra-as-code" "business-administratie" "meerwerk")))
                      labels)))
      (when (< (length filtered) (length labels))
	(forge--set-topic-labels (forge-get-repository "https://github.com/pionative/quickstart") topic filtered)))))

;;;; The emacsclient call depends on the daemon or `server-mode' (I use the latter)
(use-package server
  :ensure nil
  :defer 1
  :config
  (setenv "EDITOR" "nemacsclient")
  (unless (server-running-p)
    (server-start)))

(use-package org-roam
  :ensure t
  :config
  (add-to-list 'org-roam-capture-templates
    '("l" "log"
       entry "* %t

%?"
       :target
       (file+head
	 "%<%Y%m%d%H%M%S>-${slug}.org" "#+title: ${title}
")
       :unnarrowed t))
  (setq org-roam-directory "~/Sync/my/notes/roam")
  (setq org-roam-db-autosync-mode nil)
  (setq org-roam-node-display-template
    (concat "${title:*} "
      (propertize "${tags:10}" 'face 'org-tag))))

(use-package yasnippet
  :config
  (setq yas-snippet-dirs
    '("~/.config/emacs/snippets"                 ;; personal snippets
       ))
  (yas-global-mode 1)
  (add-to-list 'warning-suppress-types '(yasnippet backquote-change))
  (define-key yas-minor-mode-map (kbd "<tab>") nil)
  (define-key yas-minor-mode-map (kbd "TAB") nil)
  (define-key yas-minor-mode-map (kbd "SPC") yas-maybe-expand)
  )

(use-package ghostel
  :bind (("C-x m" . ghostel-menu)
         :map ghostel-semi-char-mode-map
         ("C-s"  . consult-line)
         ("C-k"  . my/ghostel-send-C-k-and-kill)
         ;; I'm used to go up/down the shell history with M-n/p from eshell
         ;; Simulate this behavior in ghostel by sending C-p and C-n
         ("M-p" . (lambda () (interactive) (ghostel-send-key "p" "ctrl")))
         ("M-n" . (lambda () (interactive) (ghostel-send-key "n" "ctrl")))
         :map project-prefix-map
         ("m" . ghostel-project)
         ("M" . ghostel-project-list-buffers))
  :config
  (defun my/ghostel-send-C-k-and-kill ()
    "Send `C-k' to ghostel.
Like normal Emacs `C-k'.  Kill to end of line and put content in kill-ring."
    (interactive)
    (kill-ring-save (point) (line-end-position))
    (ghostel-send-key "k" "ctrl"))

  (add-to-list 'project-switch-commands '(ghostel-project "Ghostel") t)
  (add-to-list 'project-switch-commands '(ghostel-project-list-buffers "Ghostel buffers") t)
  (add-to-list 'ghostel-eval-cmds '("magit-status-setup-buffer" magit-status-setup-buffer))

  (require 'consult)
  (require 'transient)

  (defun my/ghostel-new ()
    "Create a new ghostel terminal in the current project's root."
    (interactive)
    (ghostel t))

  (defun my/ghostel-buffer-project (name)
    "Return the project root of ghostel buffer NAME, or nil."
    (when-let* ((buf (get-buffer name)))
      (or (cdr (assq 'project-root (buffer-local-value 'ghostel-identity buf)))
          (let ((dir (buffer-local-value 'default-directory buf)))
            (ignore-errors
              (when-let* ((proj (and dir (project-current nil dir))))
                (project-root proj)))))))

  (defun my/ghostel-display-name (buf)
    "Pretty display name for ghostel buffer BUF.
The terminal title if set (truncated like the picker annotation),
else the abbreviated `default-directory', else the buffer name."
    (with-current-buffer buf
      (or ghostel-title
          (abbreviate-file-name (directory-file-name default-directory))
          (buffer-name))))

  (defun my/ghostel-buffer-group-title (name)
    "Completion group title for ghostel buffer NAME."
    (if-let* ((root (my/ghostel-buffer-project name)))
        (file-name-nondirectory (directory-file-name root))
      "No project"))

  (defun my/ghostel-buffer-group (cand transform)
    "Group-function grouping ghostel buffer completions by project.
CAND is a buffer name.  TRANSFORM non-nil returns CAND's display
name; nil returns its group title."
    (if transform
        (if-let* ((buf (get-buffer cand)))
            (my/ghostel-display-name buf)
          cand)
      (my/ghostel-buffer-group-title cand)))

  (defun my/ghostel-current-project-root ()
    "Return the normalized project root of the current buffer, or nil."
    (ignore-errors
      (when-let* ((proj (project-current nil default-directory)))
        (ghostel--normalize-root (project-root proj)))))

  (defun my/ghostel-sort-buffers (bufs)
    "Sort BUFS for display: current project first, then project, then name."
    (let ((cur (my/ghostel-current-project-root)))
      (sort bufs
            (lambda (a b)
              (let ((pa (when-let* ((root (my/ghostel-buffer-project
                                            (buffer-name a))))
                          (ghostel--normalize-root root)))
                    (pb (when-let* ((root (my/ghostel-buffer-project
                                            (buffer-name b))))
                          (ghostel--normalize-root root))))
                (cond
                 ((equal pa pb)
                  (string< (buffer-name a) (buffer-name b)))
                 ((and cur (equal pa cur)) t)
                 ((and cur (equal pb cur)) nil)
                 (t (string<
                     (my/ghostel-buffer-group-title (buffer-name a))
                     (my/ghostel-buffer-group-title (buffer-name b))))))))))

  (defun my/ghostel-read-buffer (prompt bufs &optional group-p)
    "Select a ghostel buffer from BUFS with Consult preview.
BUFS is a list of live `ghostel-mode' buffers.  Returns the chosen
buffer.  Defaults to the buffer `ghostel-next' would land on, so
RET matches the forward-cycle direction.  When GROUP-P is non-nil,
display pretty names (title or directory), grouped by project,
with the current project first."
    (unless bufs
      (user-error "No ghostel buffers"))
    (let* ((current (current-buffer))
           (idx (cl-position current bufs))
           (default (buffer-name (if idx
                                     (nth (mod (1+ idx) (length bufs)) bufs)
                                   (car bufs))))
           (sorted (if group-p
                       (my/ghostel-sort-buffers (copy-sequence bufs))
                     bufs))
           (names (mapcar #'buffer-name sorted)))
      (let ((completions-group t))
        (consult--read
         names
         :prompt prompt
         :default default
         :require-match t
         :category 'buffer
         :annotate (unless group-p #'ghostel-annotate-buffer)
         :sort nil
         :group (when group-p #'my/ghostel-buffer-group)
         :state (consult--buffer-preview)
         :lookup (lambda (selected _cands _input _narrow)
                   (get-buffer selected))))))

  (defun my/ghostel-list-buffers ()
    "Pick a ghostel buffer to switch to.
Buffers are grouped by project, with the current project first."
    (interactive)
    (pop-to-buffer (my/ghostel-read-buffer "Ghostel buffer: " (ghostel-buffer-list) t)
                   (append display-buffer--same-window-action
                           '((category . comint)))))

  (defun my/ghostel-project-list-buffers ()
    "Pick a ghostel buffer in the current project to switch to."
    (interactive)
    (pop-to-buffer (my/ghostel-read-buffer "Project ghostel buffer: "
                                           (ghostel-project-buffer-list))
                   (append display-buffer--same-window-action
                           '((category . comint)))))

  (defvar-keymap my/ghostel/repeat
    :repeat t
    "o" #'ghostel-other)

  (transient-define-prefix ghostel-menu ()
    "Ghostel terminal commands."
    [["Start"
      ("a" "Start/switch" ghostel)
      ("o" "Other" ghostel-other)
      ("n" "Start" my/ghostel-new)
      ("N" "Project root" ghostel-project)]
     ["Switch"
      ;; ("b" "Project buffers" my/ghostel-project-list-buffers)
      ("b" "List buffers" my/ghostel-list-buffers)]]))

(use-package citeproc)
(use-package ox-hugo)

(defun stefanv/org-plan-next ()
  "Create a new day plan entry following on the current or previous lines's active timestamp."
  (interactive)
  (let* ((ts-found (save-excursion
                     (end-of-line)
                     (when (re-search-backward org-ts-regexp0 nil t)
                       (let ((ctx (org-element-context)))
                         (when (eq (org-element-type ctx) 'timestamp) ctx)))))
         (is-blank (string-blank-p (buffer-substring (line-beginning-position) (line-end-position))))
         (is-header (org-at-heading-p))
         ;; Check if the found timestamp is actually on the current line
         (on-current-line (and ts-found
                               (>= (org-element-property :begin ts-found)
                                   (line-beginning-position)))))
    (if (not ts-found)
        (user-error "No timestamp found above point")
      (cond
       ;; Already has TS OR is plain text -> new heading below
       ((or on-current-line (and (not is-blank) (not is-header)))
        (end-of-line)
        (org-insert-heading)
        (save-excursion (stefanv/insert-formatted-org-ts ts-found)))

       ;; Current line is blank -> turn into heading here
       (is-blank
        (org-insert-heading)
        (save-excursion (stefanv/insert-formatted-org-ts ts-found)))

       ;; Current line is a header (no TS) -> append TS and return cursor
       (t
        (save-excursion
          (end-of-line)
          (stefanv/insert-formatted-org-ts ts-found)))))))

(defun stefanv/insert-formatted-org-ts (ts)
  "Helper to insert formatted timestamp with exactly one preceding space."
  (just-one-space)
  (insert (format "<%s %02d:%02d>"
                  (org-format-timestamp ts "%Y-%m-%d %a")
                  (or (org-element-property :hour-end ts)
                      (org-element-property :hour-start ts) 0)
                  (or (org-element-property :minute-end ts)
                      (org-element-property :minute-start ts) 0))))
(keymap-set org-mode-map "C-c C-x p" #'stefanv/org-plan-next)

(defun my/markdown-indent-keep-point (fn)
  "Call FN without leaving point at indentation.
`markdown-indent-line' always jumps to indentation, so
`tab-always-indent' never falls through to completion."
  (if (eq this-command 'markdown-cycle)
      (funcall fn)
    (let ((pos (point-marker)))
      (funcall fn)
      (goto-char (max pos (save-excursion (back-to-indentation) (point)))))))

(use-package markdown-mode
  :bind (:map markdown-mode-map ("TAB" . nil))
  :config
  (advice-add 'markdown-indent-line :around #'my/markdown-indent-keep-point))

;; Glojure (Clojure on Go): no dedicated mode, clojure-mode covers the syntax
(use-package clojure-mode
  :ensure t
  :mode ("\\.glj\\'" . clojure-mode))

(use-package elixir-mode
  :ensure t)
