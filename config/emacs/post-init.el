;;; post-init.el --- Post initialization -*- no-byte-compile: t; lexical-binding: t; -*-

;;; Code:

;;; ============================================================================
;;; Native compilation
;;; ============================================================================

;; compile-angel: ensure all packages are byte-compiled and native-compiled.
;; Must be loaded before all other packages.
(use-package compile-angel
  :ensure t
  :demand t
  :custom
  (compile-angel-verbose nil)
  :config
  (push "/init.el" compile-angel-excluded-files)
  (push "/early-init.el" compile-angel-excluded-files)
  (push "/pre-init.el" compile-angel-excluded-files)
  (push "/post-init.el" compile-angel-excluded-files)
  (push "/pre-early-init.el" compile-angel-excluded-files)
  (push "/post-early-init.el" compile-angel-excluded-files)
  (compile-angel-on-load-mode 1))

;;; ============================================================================
;;; System integration
;;; ============================================================================

;; Inherit environment variables (especially PATH) from the shell on macOS.
;; Without this, GUI Emacs won't find tools like rg, git, node, etc.
;; Only needed on macOS — on Linux the daemon inherits env from systemd.
(use-package exec-path-from-shell
  :ensure t
  :defer t
  :when (eq system-type 'darwin)
  :hook (elpaca-after-init . exec-path-from-shell-initialize))

;; macOS key modifiers: Control=Control, Option=Meta, Command=Super, Fn=Hyper.
(when (eq system-type 'darwin)
  (setq ns-command-modifier 'super
        ns-option-modifier 'meta
        ns-control-modifier 'control
        ns-function-modifier 'hyper))

;; kkp: Kitty Keyboard Protocol support for terminal Emacs.
;; The default query timeout (0.1s) is too short for SSH sessions and
;; can cause KKP negotiation to silently fail.  When that happens,
;; modifyOtherKeys CSI-u sequences arrive but nothing decodes them,
;; producing "u is undefined" errors on Ctrl+Shift combos.
(use-package kkp
  :ensure t
  :custom
  (kkp-terminal-query-timeout 0.5)
  (kkp-super-modifier 'super)
  (kkp-control-modifier 'control)
  :config
  (global-kkp-mode 1))

;; clipetty: send kills to the system clipboard over SSH via OSC 52.
;; Clipetty writes the escape sequence to $SSH_TTY to bypass multiplexers that
;; swallow OSC 52. That variable is inherited from whichever SSH session started
;; the mux server, so it goes stale on reconnect and the write fails with
;; "permission denied, /dev/pts/N" (upstream issues #15/#20). Clearing it makes
;; clipetty fall back to /dev/tty, this pane's own pty; Herdr and Zellij both
;; relay OSC 52 upward themselves.
(use-package clipetty
  :ensure t
  :demand t
  :init (setenv "SSH_TTY" nil)
  :bind ("M-w" . clipetty-kill-ring-save))

;; browse-url: open URLs via opener-open, which forwards to the local
;; browser through the opener socket (SSH RemoteForward) when available,
;; and falls back to xdg-open/open when running locally with a display.
(setq browse-url-browser-function #'browse-url-generic
      browse-url-generic-program (expand-file-name "~/bin/opener-open"))

(defun jb-parse-git-remote-url (url)
  "Convert a git remote URL to an HTTP URL."
  (let ((base (if (string-match "^http" url)
                  url
                (replace-regexp-in-string
                 "\\(.*\\)@\\(.*\\):\\(.*?\\)\\(\\.git\\)?$"
                 "https://\\2/\\3"
                 url))))
    (replace-regexp-in-string "\\.git$" "" base)))

;; Open the current file on the remote git host at the current line or
;; selection.  Uses `gh browse' for GitHub/GHE, constructs the URL
;; manually for Forgejo/Codeberg.
(defun jb-browse-file-remote ()
  "Open the current file on the remote git host at point or region."
  (interactive)
  (unless buffer-file-name
    (user-error "Buffer is not visiting a file"))
  (let* ((root (or (vc-git-root buffer-file-name)
                   (user-error "Not in a git repository")))
         (default-directory root)
         (file (file-relative-name buffer-file-name root))
         (branch (or (ignore-errors
                       (string-trim
                        (shell-command-to-string "git symbolic-ref --short HEAD")))
                     (string-trim
                      (shell-command-to-string "git rev-parse HEAD"))))
         (remote-url (string-trim
                      (shell-command-to-string "git config remote.origin.url")))
         (line (line-number-at-pos (if (use-region-p) (region-beginning) (point))))
         (end-line (when (use-region-p)
                     (line-number-at-pos (1- (region-end)))))
         (process-environment
          (cons (concat "BROWSER=" (expand-file-name "~/bin/opener-open"))
                process-environment))
         (line-spec (if end-line
                        (format "%s:%d-%d" file line end-line)
                      (format "%s:%d" file line)))
         (buf (generate-new-buffer " *gh-output*")))
    (unwind-protect
        (let ((rc (call-process "gh" nil buf nil "browse" line-spec
                                "--branch" branch)))
          (unless (= rc 0)
            (let* ((base-url (jb-parse-git-remote-url remote-url))
                   (anchor (if end-line
                               (format "#L%d-L%d" line end-line)
                             (format "#L%d" line)))
                   (url (format "%s/src/branch/%s/%s%s"
                                base-url branch file anchor)))
              (browse-url url))))
      (kill-buffer buf))))

(global-set-key (kbd "C-c g o") #'jb-browse-file-remote)

;; Ghostel: Fish terminals with automatic shell integration.
;; Hel stays off so terminal keys pass through; s-m toggles it back on.
(use-package ghostel
  :ensure (:host github :repo "dakra/ghostel"
           :ref "c2c411f2b0051465a5f5e7826ebab4ed216d4c0e")
  :bind (("C-x m" . ghostel)
         ("C-x p s" . ghostel-project)
         ("C-x p S" . ghostel-project-list-buffers)
         :map ghostel-semi-char-mode-map
         ("C-s" . consult-line))
  :custom
  (ghostel-shell (executable-find "fish"))
  ;; Keep the loaded native module outside Elpaca's rebuildable package tree.
  (ghostel-module-directory (expand-file-name "ghostel/" user-emacs-directory)))

;; Terminal mouse support.
(unless (display-graphic-p)
  (xterm-mouse-mode 1))

;; Open descriptive Org links with an ordinary left click.
(with-eval-after-load 'org
  (define-key org-mouse-map [mouse-1] #'org-open-at-mouse))

;; Nix Home Manager: apply dotfiles changes from within Emacs.
(defun jb-home-manager-switch-command ()
  "Return the platform-appropriate Home Manager switch command."
  (if (eq system-type 'darwin)
      "~/dotfiles/install.sh switch"
    (format "systemd-run --user --collect --pipe -E PATH=%s --unit=hm-switch-%s ~/dotfiles/install.sh switch"
            (shell-quote-argument (getenv "PATH"))
            (format-time-string "%s"))))

(defun jb-home-manager-switch ()
  "Run `home-manager switch' in a Ghostel terminal buffer.
Saves perspectives first in case the daemon is restarted.
Preserves rich terminal rendering (color/progress/cursor control)."
  (interactive)
  (when (bound-and-true-p persp-mode)
    (persp-save-state-to-file))
  (require 'ghostel-compile)
  (let ((ghostel-compile-buffer-name
         (format "*hm-switch:%s*" (format-time-string "%H:%M:%S"))))
    (ghostel-compile (jb-home-manager-switch-command) t)))

(global-set-key (kbd "C-c g r") #'jb-home-manager-switch)

;; Ask before quitting Emacs.
(setq confirm-kill-emacs 'y-or-n-p)

;;; ============================================================================
;;; Built-in modes
;;; ============================================================================

;; Auto-revert: automatically update buffers to reflect changes on disk.
(use-package autorevert
  :ensure nil
  :commands (auto-revert-mode global-auto-revert-mode)
  :hook (after-init . global-auto-revert-mode)
  :custom
  (auto-revert-interval 3)
  (auto-revert-remote-files nil)
  (auto-revert-use-notify t)
  (auto-revert-avoid-polling t)
  (auto-revert-verbose t))

;; Recentf: maintain a list of recently accessed files.
(use-package recentf
  :ensure nil
  :commands (recentf-mode recentf-cleanup)
  :hook (after-init . recentf-mode)
  :custom
  (recentf-auto-cleanup (if (daemonp) 300 'never))
  (recentf-exclude
   (list "\\.tar$" "\\.tbz2$" "\\.tbz$" "\\.tgz$" "\\.bz2$"
         "\\.bz$" "\\.gz$" "\\.gzip$" "\\.xz$" "\\.zip$"
         "\\.7z$" "\\.rar$"
         "COMMIT_EDITMSG\\'"
         "\\.\\(?:gz\\|gif\\|svg\\|png\\|jpe?g\\|bmp\\|xpm\\)$"
         "-autoloads\\.el$" "autoload\\.el$"))
  :config
  (add-hook 'kill-emacs-hook #'recentf-cleanup -90))

;; Savehist: preserve minibuffer history between sessions.
(use-package savehist
  :ensure nil
  :commands (savehist-mode savehist-save)
  :hook (after-init . savehist-mode)
  :custom
  (savehist-autosave-interval 600)
  (savehist-additional-variables
   '(kill-ring
     register-alist
     mark-ring global-mark-ring
     search-ring regexp-search-ring)))

;; Save-place: remember last cursor position in files.
(use-package saveplace
  :ensure nil
  :commands (save-place-mode save-place-local-mode)
  :hook (after-init . save-place-mode)
  :custom
  (save-place-limit 400))

;; EditorConfig: apply project-owned indentation and whitespace settings.
;; Built into Emacs 30; no external package or language-specific glue required.
(use-package editorconfig
  :ensure nil
  :demand t
  :config
  (editorconfig-mode 1))

;; which-key: display available keybindings in a popup.
(use-package which-key
  :ensure nil ; builtin since Emacs 30
  :commands which-key-mode
  :hook (after-init . which-key-mode)
  :custom
  (which-key-idle-delay 0.5)
  (which-key-idle-secondary-delay 0.25)
  (which-key-add-column-padding 1)
  (which-key-max-description-length 40)
  (which-key-show-remaining-keys t)
  :config
  ;; hel-leader previews these same C-c groups after pressing Space.
  (which-key-add-key-based-replacements
    "C-c a" "agents"
    "C-c b" "buffers"
    "C-c e" "workspaces"
    "C-c f" "files"
    "C-c g" "AI / system"
    "C-c l" "language"
    "C-c n" "notes"
    "C-c o" "open"
    "C-c p" "completion"
    "C-c s" "search"
    "C-c t" "TODO"
    "C-c w" "windows"))

;;; Autosave

;; Enable auto-save-mode to prevent data loss. Use `recover-file' or
;; `recover-session' to restore unsaved changes.
(setq auto-save-default t)
(setq auto-save-interval 300)
(setq auto-save-timeout 30)

;; auto-save-visited-mode: save file-visiting buffers after idle time.

(auto-save-visited-mode 1)

;;; ============================================================================
;;; UI & appearance
;;; ============================================================================

;;; Font & cursor

(set-face-attribute 'default nil
                    :family "Fira Code"
                    :height 140
                    :weight 'regular)

(set-face-attribute 'fixed-pitch nil :family "Fira Code")
(set-face-attribute 'variable-pitch nil :family "Fira Sans")

(setq-default cursor-type 'bar)

;; Terminal frames ignore `cursor-type'; mirror it with DECSCUSR escapes.
(use-package term-cursor
  :ensure (:host github :repo "denrat/term-cursor.el"
           :ref "d6c9b46c6ad73875db4ce04cac335846f86fb7e7")
  :demand t
  :config
  (global-term-cursor-mode 1))

;;; Tab bar: hidden, with history-based window undo/redo.

(use-package tab-bar
  :ensure nil
  :bind (("C-c <left>" . tab-bar-history-back)
         ("C-c <right>" . tab-bar-history-forward))
  :custom
  (tab-bar-show nil)
  :config
  (tab-bar-history-mode 1))

;;; Themes

;; twilight-bright-theme: a clean light theme (bogdan's fork).
(use-package twilight-bright-theme
  :ensure (:host github :repo "Bogdanp/twilight-bright-theme.el")
  :demand t)

;; twilight-anti-bright-theme: the dark counterpart (bogdan's fork).
(use-package twilight-anti-bright-theme
  :ensure (:host github :repo "Bogdanp/twilight-anti-bright-theme")
  :demand t)

;; gruvbox-theme: retro groove color scheme (dark & light variants).
(use-package gruvbox-theme
  :ensure t
  :demand t)

;; modus-themes: highly accessible themes (WCAG AAA contrast).
;; modus-operandi (light) / modus-vivendi (dark).
(use-package modus-themes
  :ensure t
  :demand t
  :custom
  (modus-themes-italic-constructs nil)
  (modus-themes-bold-constructs t)
  (modus-themes-mixed-fonts t)
  (modus-themes-headings
   '((1 . (1.3))
     (2 . (1.2))
     (3 . (1.1))
     (t . (1.0))))
  (modus-themes-completions '((matches . (bold))
                              (selection . (semibold))))
  (modus-themes-prompts '(bold))
  :config
  (defvar jb-modus-face-overrides
    '((keyword
       :fg fg-main
       :face font-lock-keyword-face
       :bg nil
       :weight normal)

      (builtin
       :fg fg-main
       :face font-lock-builtin-face
       :bg nil
       :weight normal)

      (preprocessor
       :fg fg-main
       :face font-lock-preprocessor-face
       :bg nil
       :weight normal)

      (fnname
       :fg red-warmer
       :face font-lock-function-name-face
       :bg bg-red-nuanced
       :weight normal)

      (fnname-call
       :fg fg-main
       :face font-lock-function-call-face
       :bg nil
       :weight normal)

      (type
       :fg fg-main
       :face font-lock-type-face
       :bg nil
       :weight normal)

      (string
       :fg green-warmer
       :face font-lock-string-face
       :bg bg-green-nuanced
       :weight normal)

      (number
       :fg magenta-warmer
       :face font-lock-number-face
       :bg nil
       :weight normal)

      (constant
       :fg magenta-warmer
       :face font-lock-constant-face
       :bg nil
       :weight normal)

      (variable
       :fg cyan-warmer
       :face font-lock-variable-name-face
       :bg nil
       :weight normal)

      (variable-use
       :fg fg-main
       :face font-lock-variable-use-face
       :bg nil
       :weight normal)

      (property
       :fg cyan-warmer
       :face font-lock-property-name-face
       :bg nil
       :weight normal)

      (property-use
       :fg fg-main
       :face font-lock-property-use-face
       :bg nil
       :weight normal)

      (rx-backslash
       :fg fg-main
       :face font-lock-regexp-grouping-backslash
       :bg nil
       :weight normal)

      (rx-construct
       :fg fg-main
       :face font-lock-regexp-grouping-construct
       :bg nil
       :weight normal)

      (docstring
       :fg yellow-warmer
       :face font-lock-doc-face
       :bg bg-yellow-nuanced
       :weight normal)

      (docmarkup
       :fg yellow-warmer
       :face font-lock-doc-markup-face
       :bg bg-yellow-nuanced
       :weight normal)

      (comment
       :fg yellow-warmer
       :face font-lock-comment-face
       :bg bg-yellow-nuanced
       :weight normal)))

  (setq modus-themes-common-palette-overrides
        (mapcar (lambda (entry) (list (car entry) (plist-get (cdr entry) :fg)))
                jb-modus-face-overrides))

  (defun jb-modus-apply-face-overrides ()
    "Apply background and weight overrides from `jb-modus-face-overrides'."
    (dolist (entry jb-modus-face-overrides)
      (let* ((props (cdr entry))
             (face (plist-get props :face))
             (bg-sym (plist-get props :bg))
             (weight (plist-get props :weight)))
        (when-let* ((bg-val (and bg-sym (modus-themes-get-color-value bg-sym))))
          (set-face-attribute face nil :background bg-val))
        (when weight
          (set-face-attribute face nil :weight weight)))))
  (defun jb-modus-dim-inner-parens ()
    "Dim inner rainbow-delimiter faces to a blend of fg-main toward bg-main."
    (when (and (fboundp 'modus-themes-get-color-value)
               (facep 'rainbow-delimiters-depth-2-face))
      (let* ((fg (color-name-to-rgb (modus-themes-get-color-value 'fg-main)))
             (bg (color-name-to-rgb (modus-themes-get-color-value 'bg-main)))
             (blend 0.30) ;; 25% fg, 75% bg — very subtle
             (dim (apply #'color-rgb-to-hex
                         (cl-mapcar (lambda (f b) (+ (* blend f) (* (- 1 blend) b)))
                                    fg bg))))
        (dolist (n (number-sequence 2 9))
          (set-face-attribute
           (intern (format "rainbow-delimiters-depth-%d-face" n))
           nil :foreground dim)))))

  ;; (add-hook 'modus-themes-after-load-theme-hook #'jb-modus-apply-face-overrides)
  (add-hook 'modus-themes-after-load-theme-hook #'jb-modus-dim-inner-parens)
  (add-hook 'enable-theme-functions
            (lambda (_theme)
              ;; (jb-modus-apply-face-overrides)
              (jb-modus-dim-inner-parens))))

;; Auto theme sync: watches ~/.local/state/theme for "dark"/"light" changes
;; written by macOS dark-notify.  Preferred theme per mode is stored in
;; ~/.local/state/emacs-preferred-themes (format: "dark:THEME\nlight:THEME").

(defvar jb-theme-state-file (expand-file-name "~/.local/state/theme")
  "File containing the current mode: \"dark\" or \"light\".
Written by the macOS sync script when system appearance changes.")

(defvar jb-theme-default-dark 'modus-vivendi-tinted
  "Theme to use in dark mode.")

(defvar jb-theme-default-light 'modus-operandi-tinted
  "Theme to use in light mode.")

(defvar jb-theme--watch-descriptor nil
  "File-notify descriptor for the theme state file watcher.")

(defvar jb-theme--apply-timer nil
  "Pending timer for applying a theme state change.")

(defun jb-theme--cancel-pending-apply ()
  "Cancel any pending theme apply."
  (when jb-theme--apply-timer
    (cancel-timer jb-theme--apply-timer)
    (setq jb-theme--apply-timer nil)))

(defun jb-theme-current-mode ()
  "Return `dark' or `light' based on `jb-theme-state-file' contents.
Falls back to `dark' if the file is missing or unreadable."
  (if (file-exists-p jb-theme-state-file)
      (let ((mode (with-temp-buffer
                    (insert-file-contents jb-theme-state-file)
                    (string-trim (buffer-string)))))
        (if (string= mode "light") 'light 'dark))
    'dark))

(defun jb-theme-apply ()
  "Load the theme for the current mode.
Disables all active themes first, then loads the appropriate one."
  (let* ((mode (jb-theme-current-mode))
         (theme (if (eq mode 'light) jb-theme-default-light jb-theme-default-dark)))
    (mapc #'disable-theme custom-enabled-themes)
    (load-theme theme t)
    (message "Theme: %s (%s mode)" theme mode)))

(defun jb-theme--on-file-change (event)
  "File-notify callback for `jb-theme-state-file' changes.
EVENT is the notification event from `file-notify-add-watch'."
  (let ((action (nth 1 event)))
    (cond
     ((memq action '(changed created renamed))
      ;; Debounce notifications and allow the file write to complete.
      (jb-theme--cancel-pending-apply)
      (setq jb-theme--apply-timer
            (run-with-timer
             0.1 nil
             (lambda ()
               (setq jb-theme--apply-timer nil)
               (jb-theme-apply)))))
     ((eq action 'deleted)
      ;; File was deleted (e.g. atomic replacement creates a new inode).
      ;; Re-establish the watch once the new file appears.
      (run-with-timer 0.5 nil #'jb-theme--setup-watch)))))

(defun jb-theme--setup-watch ()
  "Set up the file-notify watch for `jb-theme-state-file'.
On kqueue (macOS), watch the file directly since kqueue does not fire
events on a directory for in-place content changes to contained files.
On inotify (Linux), watch the directory since inotify's close_write on
a directory correctly fires when contained files are written.
Also re-applies the current theme."
  (jb-theme--cancel-pending-apply)
  ;; Remove any existing watcher.
  (when jb-theme--watch-descriptor
    (ignore-errors (file-notify-rm-watch jb-theme--watch-descriptor))
    (setq jb-theme--watch-descriptor nil))
  (when (file-exists-p jb-theme-state-file)
    (if (eq file-notify--library 'kqueue)
        ;; macOS/kqueue: watch the file directly.
        (setq jb-theme--watch-descriptor
              (file-notify-add-watch
               jb-theme-state-file
               '(change)
               #'jb-theme--on-file-change))
      ;; Linux/inotify: watch the directory, filter for our file.
      (setq jb-theme--watch-descriptor
            (file-notify-add-watch
             (file-name-directory jb-theme-state-file)
             '(change)
             (lambda (event)
               (when (string= (file-name-nondirectory (nth 2 event))
                              (file-name-nondirectory jb-theme-state-file))
                 (jb-theme--on-file-change event))))))
    (jb-theme-apply)))

(defun jb-theme-start-watcher ()
  "Start watching `jb-theme-state-file' and apply the current theme.
Ensures required directories and files exist, sets up file-notify."
  (interactive)
  (jb-theme--cancel-pending-apply)
  (let ((dir (file-name-directory jb-theme-state-file)))
    (unless (file-exists-p dir)
      (make-directory dir t)))
  (unless (file-exists-p jb-theme-state-file)
    (with-temp-file jb-theme-state-file
      (insert "dark\n")))
  (jb-theme--setup-watch))

(defun jb-theme-stop-watcher ()
  "Stop watching the theme state file."
  (interactive)
  (jb-theme--cancel-pending-apply)
  (when jb-theme--watch-descriptor
    (file-notify-rm-watch jb-theme--watch-descriptor)
    (setq jb-theme--watch-descriptor nil)
    (message "Theme watcher stopped.")))

;; Start the theme watcher after all packages are loaded.
(add-hook 'elpaca-after-init-hook #'jb-theme-start-watcher)

;;; Ligatures

(use-package ligature
  :ensure t
  :config
  (ligature-set-ligatures t '("www"))
  (ligature-set-ligatures 'eww-mode '("ff" "fi" "ffi"))
  (ligature-set-ligatures 'prog-mode
                          '("|||>" "<|||" "<==>" "<!--" "####" "~~>" "***" "||=" "||>"
                            ":::" "::=" "=:=" "===" "==>" "=!=" "=>>" "=<<" "=/=" "!=="
                            "!!." ">=>" ">>=" ">>>" ">>-" ">->" "->>" "-->" "---" "-<<"
                            "<~~" "<~>" "<*>" "<||" "<|>" "<$>" "<==" "<=>" "<=<" "<->"
                            "<--" "<-<" "<<=" "<<-" "<<<" "<+>" "</>" "###" "#_(" "..<"
                            "..." "+++" "/==" "///" "_|_" "www" "&&" "^=" "~~" "~@" "~="
                            "~>" "~-" "**" "*>" "*/" "||" "|}" "|]" "|=" "|>" "|-" "{|"
                            "[|" "]#" "::" ":=" ":>" ":<" "$>" "==" "=>" "!=" "!!" ">:"
                            ">=" ">>" ">-" "-~" "-|" "->" "--" "-<" "<~" "<*" "<|" "<:"
                            "<$" "<=" "<>" "<-" "<<" "<+" "</" "#{" "#[" "#:" "#=" "#!"
                            "##" "#(" "#?" "#_" "%%" ".=" ".-" ".." ".?" "+>" "++" "?:"
                            "?=" "?." "??" ";;" "/*" "/=" "/>" "//" "__" "~~" "(*" "*)"
                            "\\\\" "://"))
  (global-ligature-mode t))

;;; Centering

(use-package olivetti
  :ensure t
  :custom
  (olivetti-body-width 100))

(use-package auto-olivetti
  :ensure (:host sourcehut :repo "ashton314/auto-olivetti")
  :custom
  (auto-olivetti-enabled-modes '(prog-mode text-mode fundamental-mode))
  (auto-olivetti-threshold-fraction 1.0)
  :config
  (auto-olivetti-mode))

(dolist (hook '(org-mode-hook markdown-mode-hook gfm-mode-hook markdown-modern-mode-hook))
  (add-hook hook (lambda () (setq-local olivetti-body-width 80))))

;;; Org prettification: Org Modern in GUI-only sessions, Superstar in TTYs.

(use-package org-superstar
  :ensure t
  :commands org-superstar-mode
  :custom
  (org-superstar-headline-bullets-list '("◉" "○" "●" "○" "●"))
  (org-superstar-prettify-item-bullets t))

(use-package org-modern
  :ensure t
  :commands (org-modern-mode org-modern-agenda))

(load (expand-file-name "~/dotfiles/config/emacs/gui-presentation.el")
      nil 'nomessage)
(add-hook 'elpaca-after-init-hook #'jb-gui-presentation-start)

;; Built-in Org appearance settings.
(setq org-hide-leading-stars t
      org-pretty-entities t
      org-use-sub-superscripts '{}
      org-hide-emphasis-markers t
      org-ellipsis "…"
      org-tags-column 0
      org-auto-align-tags nil
      ;; Keep source-block indentation stable while typing/editing.
      org-src-preserve-indentation t
      org-edit-src-content-indentation 0
      org-src-tab-acts-natively t)

;;; Org agenda discovery and non-blocking iCalendar publishing.

(require 'org-id)

(defconst jb-org-calendar-export-script
  (expand-file-name "~/dotfiles/config/emacs/org-calendar-export.el")
  "Standalone batch exporter for Org calendar feeds.")

(defconst jb-org-calendar-export-lock
  (expand-file-name "~/.local/state/org-calendar-export.lock")
  "File used by flock to serialize calendar exporters.")

(defvar jb-org-calendar-export-process nil
  "Current background calendar export process.")

(defvar jb-org-calendar-export-pending nil
  "Non-nil when another export is needed after the current one.")

(defun jb-org-discover-agenda-files ()
  "Return personal agenda files plus every schedule.org below ~/Code."
  (let ((top-level-files
         (mapcar #'expand-file-name '("~/org/inbox.org" "~/org/leetcode.org")))
        (code-directory (expand-file-name "~/Code/")))
    (delete-dups
     (append (seq-filter #'file-exists-p top-level-files)
             (when (file-directory-p code-directory)
               (directory-files-recursively
                code-directory "\\`schedule\\.org\\'"))))))

(defun jb-org-refresh-agenda-files (&rest _)
  "Refresh `org-agenda-files' from the filesystem."
  (setq org-agenda-files (jb-org-discover-agenda-files)))

(defun jb-org-calendar-source-file-p (file)
  "Return non-nil when FILE should trigger calendar publishing."
  (when file
    (let ((path (file-truename file))
          (inbox (file-truename (expand-file-name "~/org/inbox.org")))
          (code-directory (file-truename (expand-file-name "~/Code/"))))
      (or (string= path inbox)
          (and (string= (file-name-nondirectory path) "schedule.org")
               (file-in-directory-p path code-directory))))))

(defun jb-org-calendar-ensure-ids-before-save ()
  "Give every heading in a calendar source file a stable Org ID."
  (when (and (derived-mode-p 'org-mode)
             (jb-org-calendar-source-file-p buffer-file-name))
    (save-excursion
      (save-restriction
        (widen)
        (org-map-entries #'org-id-get-create nil 'file)))))

(defun jb-org-calendar--process-sentinel (process _event)
  "Handle completion of calendar export PROCESS and any queued rerun."
  (when (memq (process-status process) '(exit signal))
    (let ((succeeded (and (eq (process-status process) 'exit)
                          (zerop (process-exit-status process))))
          (rerun jb-org-calendar-export-pending))
      (setq jb-org-calendar-export-process nil
            jb-org-calendar-export-pending nil)
      (if rerun
          (jb-org-calendar--start-export)
        (message "Org calendar export %s"
                 (if succeeded "finished" "failed; see *Org calendar export*"))))))

(defun jb-org-calendar--start-export ()
  "Start the standalone calendar exporter."
  (let ((buffer (get-buffer-create "*Org calendar export*"))
        (emacs (expand-file-name invocation-name invocation-directory))
        (flock (or (executable-find "flock")
                   (user-error "flock executable not found"))))
    (make-directory (file-name-directory jb-org-calendar-export-lock) t)
    (with-current-buffer buffer
      (erase-buffer))
    (setq jb-org-calendar-export-process
          (make-process
           :name "org-calendar-export"
           :buffer buffer
           :command (list flock jb-org-calendar-export-lock
                          emacs "--batch" "-Q" "-l"
                          jb-org-calendar-export-script)
           :connection-type 'pipe
           :noquery t
           :sentinel #'jb-org-calendar--process-sentinel))))

(defun jb-org-calendar-request-export ()
  "Queue a non-blocking calendar export."
  (if (process-live-p jb-org-calendar-export-process)
      (setq jb-org-calendar-export-pending t)
    (condition-case err
        (jb-org-calendar--start-export)
      (error
       (setq jb-org-calendar-export-process nil)
       (message "Could not start Org calendar export: %s"
                (error-message-string err))))))

(defun jb-org-calendar-export ()
  "Publish Org calendars in a separate Emacs process."
  (interactive)
  (jb-org-calendar-request-export))

(defun jb-org-calendar-export-after-save ()
  "Queue calendar publishing after saving a calendar source file."
  (when (and (derived-mode-p 'org-mode)
             (jb-org-calendar-source-file-p buffer-file-name))
    (jb-org-calendar-request-export)))

(advice-add 'org-agenda :before #'jb-org-refresh-agenda-files)
(add-hook 'before-save-hook #'jb-org-calendar-ensure-ids-before-save)
(add-hook 'after-save-hook #'jb-org-calendar-export-after-save)

;;; ============================================================================
;;; Note-taking: Denote and companion packages
;;; ============================================================================

;;; Denote: simple notes with an efficient file-naming scheme.
;; Files follow a predictable naming convention:
;;   ID--TITLE__KEYWORDS.EXT  (e.g. 20260308T142356--my-note__emacs_project.org)
;; No database required; everything is plain text and portable.

(use-package denote
  :ensure t
  :hook
  ((text-mode . denote-fontify-links-mode)
   (dired-mode . denote-dired-mode))
  :bind
  ( :map global-map
    ("C-c n n" . denote)
    ("C-c n d" . denote-dired)
    ("C-c n g" . denote-grep)
    ("C-c n l" . denote-link)
    ("C-c n L" . denote-add-links)
    ("C-c n b" . denote-backlinks)
    ("C-c n q c" . denote-query-contents-link)
    ("C-c n q f" . denote-query-filenames-link)
    ("C-c n r" . denote-rename-file)
    ("C-c n R" . denote-rename-file-using-front-matter)
    :map dired-mode-map
    ("C-c C-d C-i" . denote-dired-link-marked-notes)
    ("C-c C-d C-r" . denote-dired-rename-files)
    ("C-c C-d C-k" . denote-dired-rename-marked-files-with-keywords)
    ("C-c C-d C-R" . denote-dired-rename-marked-files-using-front-matter))
  :config
  (setq denote-directory (expand-file-name "~/org/notes/"))
  (setq denote-save-buffers nil)
  (setq denote-infer-keywords t)
  (setq denote-sort-keywords t)
  (setq denote-prompts '(title keywords))
  (setq denote-date-prompt-use-org-read-date t)
  (setq denote-rename-confirmations '(rewrite-front-matter modify-file-name))

  (denote-rename-buffer-mode 1))

;;; consult-denote: enhanced minibuffer interactions using Consult.
;; Provides live preview, narrowing, and async search for Denote prompts.
;; Integrates naturally with the Vertico + Consult + Marginalia stack.

(use-package consult-denote
  :ensure t
  :after denote
  :config
  (setq consult-denote-grep-command #'consult-ripgrep)
  (consult-denote-mode 1))

;;; denote-journal: dedicated journaling workflow.
;; Creates daily journal entries in a "journal" subdirectory with
;; a "journal" keyword automatically applied.

(use-package denote-journal
  :ensure t
  :after denote
  :bind
  ("C-c n j" . denote-journal-new-entry)
  :config
  (setq denote-journal-directory
        (expand-file-name "journal/" (denote-directory)))
  (setq denote-journal-keyword "journal"))

;;; denote-org: Org dynamic blocks for listing and aggregating notes.
;; Use #+BEGIN: denote-files / denote-links / denote-backlinks blocks
;; inside Org files to dynamically list or aggregate your notes.

(use-package denote-org
  :ensure t
  :after denote)

;;; compat: compatibility library required by newer packages on Emacs 30.

(use-package compat
  :ensure t
  :demand t)

;;; Eglot 1.27 from GNU ELPA.  Emacs 30's built-in Eglot 1.17 lacks
;;; `eglot--docver', which ion-mode's evaluation commands use.  Elpaca skips
;;; built-in dependencies unless asked, so the core packages Eglot 1.27 needs
;;; newer versions of are listed here.  Eldoc 1.16 only satisfies Elpaca's
;;; version check: Emacs preloads its own eldoc, and Eglot 1.27 uses nothing
;;; new from 1.16.  Pinned GNU ELPA tarballs: Elpaca's default recipe for a
;;; core package clones all of Emacs.
(defmacro jb-elpa-tarball (package version)
  "Install PACKAGE at VERSION from its GNU ELPA tarball with Elpaca."
  `(elpaca (,package :type tar :inherit nil :files (:defaults)
                     :url ,(format "https://elpa.gnu.org/packages/%s-%s.tar"
                                   package version))))

(jb-elpa-tarball eldoc "1.16.0")
(jb-elpa-tarball jsonrpc "1.0.31")
(jb-elpa-tarball flymake "1.4.8")
(jb-elpa-tarball project "0.12.0")
(jb-elpa-tarball xref "1.8.0")
(jb-elpa-tarball refactor "0.1.2")
(jb-elpa-tarball eglot "1.27")

;;; hl-todo: highlight TODO/FIXME/etc keywords.

(use-package hl-todo
  :ensure t
  :custom
  (hl-todo-keyword-faces
   '(("TODO"   . (:inherit error :weight bold))
     ("FIXME"  . (:inherit error :weight bold))
     ("DEBUG"  . (:inherit warning :weight bold))
     ("GOTCHA" . (:inherit warning :weight bold))
     ("STUB"   . (:inherit font-lock-keyword-face :weight bold))
     ("HACK"   . (:inherit warning :weight bold))
     ("NOTE"   . (:inherit success :weight bold))))
  :bind (:map hl-todo-mode-map
              ("C-c t p" . hl-todo-previous)
              ("C-c t n" . hl-todo-next)
              ("C-c t o" . hl-todo-occur))
  :config
  (global-hl-todo-mode 1))

;;; Page break lines: visual indicators for ^L characters.

(use-package page-break-lines
  :ensure t
  :commands (page-break-lines-mode global-page-break-lines-mode)
  :hook (emacs-lisp-mode . page-break-lines-mode))

;;; Persist text scale across sessions.

(use-package persist-text-scale
  :ensure t
  :commands (persist-text-scale-mode persist-text-scale-restore)
  :hook (after-init . persist-text-scale-mode))

;;; Modeline: doom-modeline

(use-package doom-modeline
  :ensure t
  :hook (elpaca-after-init . doom-modeline-mode)
  :custom
  (doom-modeline-icon nil)
  (doom-modeline-unicode-fallback nil)
  (doom-modeline-modal t)
  (doom-modeline-modal-icon nil)
  (doom-modeline-buffer-encoding 'nondefault)
  (doom-modeline-minor-modes nil)
  (doom-modeline-indent-info nil)
  (doom-modeline-vcs-max-length 20)
  (doom-modeline-check 'auto)
  (doom-modeline-lsp t)
  (doom-modeline-highlight-modified-buffer-name t)
  :config
  ;; Doom Modeline has no Hel segment; retain its other modal indicators.
  (define-advice doom-modeline-segment--modals
      (:filter-return (segment) jb-hel)
    (if (and doom-modeline-modal (bound-and-true-p hel-local-mode))
        (concat (hel-state-mode-line-tag) (doom-modeline-spc) segment)
      segment)))

;;; Line numbers: disabled in buffers.

(setq display-line-numbers-type nil)

;;; Tree-sitter: maximum syntax highlighting.

(setq treesit-font-lock-level 4)

;; gui-presentation.el enables precision scrolling only in GUI-only sessions;
;; terminal and mixed GUI/TTY sessions retain ordinary line-based scrolling.

;;; Built-in minor modes enabled after init.

(add-hook 'after-init-hook #'show-paren-mode)
(add-hook 'after-init-hook #'delete-selection-mode)
(add-hook 'after-init-hook #'window-divider-mode)
(add-hook 'after-init-hook #'minibuffer-depth-indicate-mode)

;;; Window splitting: always prefer vertical (side-by-side) splits.

(setq split-height-threshold nil)
(setq split-width-threshold 80)

;;; Treemacs: file/project sidebar.

(use-package treemacs
  :ensure t
  :commands (treemacs
             treemacs-select-window
             treemacs-delete-other-windows
             treemacs-select-directory
             treemacs-bookmark
             treemacs-find-file
             treemacs-find-tag)
  :bind
  (:map global-map
        ("M-0"       . treemacs-select-window)
        ("C-x t 1"   . treemacs-delete-other-windows)
        ("C-x t t"   . treemacs)
        ("C-x t d"   . treemacs-select-directory)
        ("C-x t B"   . treemacs-bookmark)
        ("C-x t C-t" . treemacs-find-file)
        ("C-x t M-t" . treemacs-find-tag))
  :init
  (with-eval-after-load 'winum
    (define-key winum-keymap (kbd "M-0") #'treemacs-select-window))
  :config
  (setq treemacs-collapse-dirs                   (if treemacs-python-executable 3 0)
        treemacs-deferred-git-apply-delay        0.5
        treemacs-directory-name-transformer      #'identity
        treemacs-display-in-side-window          t
        treemacs-eldoc-display                   'simple
        treemacs-file-event-delay                2000
        treemacs-file-extension-regex            treemacs-last-period-regex-value
        treemacs-file-follow-delay               0.2
        treemacs-file-name-transformer           #'identity
        treemacs-follow-after-init               t
        treemacs-expand-after-init               t
        treemacs-find-workspace-method           'find-for-file-or-pick-first
        treemacs-git-command-pipe                ""
        treemacs-goto-tag-strategy               'refetch-index
        treemacs-header-scroll-indicators        '(nil . "^^^^^^")
        treemacs-hide-dot-git-directory          t
        treemacs-indentation                     2
        treemacs-indentation-string              " "
        treemacs-is-never-other-window           nil
        treemacs-max-git-entries                 5000
        treemacs-missing-project-action          'ask
        treemacs-move-files-by-mouse-dragging    t
        treemacs-move-forward-on-expand          nil
        treemacs-no-png-images                   nil
        treemacs-no-delete-other-windows         t
        treemacs-project-follow-cleanup          nil
        treemacs-persist-file                    (expand-file-name ".cache/treemacs-persist" user-emacs-directory)
        treemacs-position                        'left
        treemacs-read-string-input               'from-child-frame
        treemacs-recenter-distance               0.1
        treemacs-recenter-after-file-follow      nil
        treemacs-recenter-after-tag-follow       nil
        treemacs-recenter-after-project-jump     'always
        treemacs-recenter-after-project-expand   'on-distance
        treemacs-litter-directories              '("/node_modules" "/.venv" "/.cask")
        treemacs-project-follow-into-home        nil
        treemacs-show-cursor                     nil
        treemacs-show-hidden-files               t
        treemacs-silent-filewatch                nil
        treemacs-silent-refresh                  nil
        treemacs-sorting                         'alphabetic-asc
        treemacs-select-when-already-in-treemacs 'move-back
        treemacs-space-between-root-nodes        t
        treemacs-tag-follow-cleanup              t
        treemacs-tag-follow-delay                1.5
        treemacs-text-scale                      nil
        treemacs-user-mode-line-format           nil
        treemacs-user-header-line-format         nil
        treemacs-wide-toggle-width               70
        treemacs-width                           35
        treemacs-width-increment                 1
        treemacs-width-is-initially-locked       t
        treemacs-workspace-switch-cleanup        nil)

  ;; The default width and height of the icons is 22 pixels. If you are
  ;; using a Hi-DPI display, uncomment this to double the icon size.
  ;; (treemacs-resize-icons 44)

  (treemacs-follow-mode t)
  (treemacs-filewatch-mode t)
  (treemacs-fringe-indicator-mode 'always)

  ;;(when treemacs-python-executable
  ;;  (treemacs-git-commit-diff-mode t))

  (pcase (cons (not (null (executable-find "git")))
               (not (null treemacs-python-executable)))
    (`(t . t)
     (treemacs-git-mode 'deferred))
    (`(t . _)
     (treemacs-git-mode 'simple)))

  (treemacs-hide-gitignored-files-mode nil))

;; symbols-outline: Eglot-powered document symbol tree in a right sidebar.
;; This complements Treemacs's project/file tree on the left.
(use-package symbols-outline
  :ensure t
  :commands symbols-outline-show
  :custom
  (symbols-outline-window-position 'right)
  (symbols-outline-use-nerd-icon-in-tui nil)
  :init
  (defun jb-symbols-outline-use-eglot ()
    "Use Eglot document symbols only while the buffer is managed."
    (if (eglot-managed-p)
        (setq-local symbols-outline-fetch-fn #'symbols-outline-lsp-fetch)
      (kill-local-variable 'symbols-outline-fetch-fn)))
  (add-hook 'eglot-managed-mode-hook #'jb-symbols-outline-use-eglot)
  :config
  (symbols-outline-follow-mode 1))

;; (use-package treemacs-evil
;;   :after (treemacs evil))

;; (use-package treemacs-icons-dired
;;   :hook (dired-mode . treemacs-icons-dired-enable-once))

;; (use-package treemacs-tab-bar  ; treemacs-tab-bar if you use tab-bar-mode
;;   :after (treemacs)
;;   :config (treemacs-set-scope-type 'Tabs))

;; (treemacs-start-on-boot)

;;; Uniquify: disambiguate buffer names with path components.

(use-package uniquify
  :ensure nil
  :custom
  (uniquify-buffer-name-style 'reverse)
  (uniquify-separator "•")
  (uniquify-after-kill-buffer-p t))

;;; Prevent accidental zoom via mouse wheel.

(global-unset-key (kbd "C-<wheel-up>"))
(global-unset-key (kbd "C-<wheel-down>"))

;;; M-DEL: kill previous word, but stop at whitespace/newline runs.
;; This matches common editor behavior: if point is after whitespace
;; (including newlines), delete only that whitespace and stop.
(defun jb-backward-kill-word-or-whitespace ()
  "Kill previous word, or delete contiguous whitespace before point.
If point is preceded by space/tab/newline, delete only that whitespace run.
Otherwise behave like `backward-kill-word'."
  (interactive)
  (if (and (not (bobp))
           (save-excursion
             (backward-char 1)
             (looking-at-p "[[:space:]]")))
      (let ((end (point)))
        (skip-chars-backward " \t\n\r")
        (delete-region (point) end))
    (backward-kill-word 1)))

(global-set-key (kbd "M-DEL") #'jb-backward-kill-word-or-whitespace)
(global-set-key (kbd "M-<backspace>") #'jb-backward-kill-word-or-whitespace)

;;; Terminal: map F12 as a Control modifier prefix.

(unless (display-graphic-p)
  (define-key key-translation-map (kbd "<f12>") 'event-apply-control-modifier))

;;; ============================================================================
;;; Modal editing: Symex + Hel
;;; ============================================================================

;;; Symex: structural s-expression editing via a Lithium modal interface.
;;; Uses IJKL directional keys to match the Hel layout below.

(use-package symex-core
  :ensure (:host github
                 :repo "drym-org/symex.el"
                 :files ("symex-core/symex*.el"))
  :demand t)

(use-package symex
  :after symex-core
  :demand t
  :ensure (:host github
                 :repo "drym-org/symex.el"
                 :files ("symex/symex*.el"
                         "symex/doc/*.texi"
                         "symex/doc/figures"))
  :bind ("s-;" . symex-mode-interface)
  :custom
  (symex-orientation 'inverted)
  :config
  (symex-mode 1)
  (lithium-define-keys symex-editing-mode
    (("h" symex-insert-at-beginning :exit)
     ("i" symex-go-down)
     ("j" symex-go-backward)
     ("k" symex-go-up)
     ("l" symex-go-forward)
     ("gi" symex-previous-visual-line)
     ("gj" backward-char)
     ("gk" symex-next-visual-line)
     ("C-i" symex-descend-branch)
     ("C-k" symex-climb-branch)
     ("M-i" symex-goto-lowest)
     ("M-k" symex-goto-highest)
     ("M-j" symex-goto-first)
     ("H" symex-insert-before :exit)
     ("I" symex-raise)
     ("J" symex-shift-backward)
     ("K" symex-join-lines)
     ("A" symex-append-after :exit)
     ("a" symex-append-at-end :exit)
     ("M-J" symex-shift-backward-most)
     ("C-S-j" symex-capture-backward)
     ("C-S-k" symex-emit-backward)
     ("C-S-i" symex-emit-forward))))

(use-package symex-ide
  :after symex
  :ensure (:host github
                 :repo "drym-org/symex.el"
                 :files ("symex-ide/symex*.el"))
  :config
  (symex-ide-mode 1))

;;; Hel: selection-first editing with IJKL movement and h/H for insertion.
;;; Other editing keys follow Hel defaults (v extends, m marks/surrounds).

(use-package hel
  :ensure (:host github :repo "helheim-emacs/hel"
           :ref "8e0a5cd6780cc4ec0d899632968176075d4d9ed0")
  :after clipetty
  :demand t
  :init
  ;; Keep C-h help and the existing Vertico minibuffer keys.
  (setq hel-want-C-hjkl-keys nil
        hel-want-minibuffer nil)
  :custom
  (hel-normal-state-cursor-type 'box)
  (hel-insert-state-cursor-type 'bar)
  (hel-emacs-state-cursor-type 'bar)
  :config
  (defun jb-hel-disable ()
    "Disable Hel locally so the major mode receives its native keys."
    (hel-local-mode -1)
    (setq-local cursor-type 'bar))

  (dolist (hook '(ghostel-mode-hook magit-mode-hook
                  pilish-chat-mode-hook pilish-input-mode-hook))
    (add-hook hook #'jb-hel-disable))

  (defun jb-hel-toggle ()
    "Toggle Hel in this buffer, entering Normal state when enabled."
    (interactive)
    (if hel-local-mode
        (jb-hel-disable)
      (hel-local-mode 1)
      (hel-normal-state)))
  (global-set-key (kbd "s-m") #'jb-hel-toggle)

  (hel-keymap-global-set :state 'normal
    "i" #'hel-previous-line
    "j" #'hel-backward-char
    "k" #'hel-next-line
    "l" #'hel-forward-char
    "h" #'hel-insert
    "H" #'hel-insert-line
    "I" nil
    "g i" #'hel-avy-previous-line
    "g j" nil
    "g k" #'hel-avy-next-line)

  (hel-keymap-set hel-window-map
    "h" nil
    "i" #'windmove-up
    "j" #'windmove-left
    "k" #'windmove-down
    "H" nil
    "I" #'hel-move-window-up
    "J" #'hel-move-window-left
    "K" #'hel-move-window-down
    "C-h" nil
    "C-<i>" #'windmove-up
    "C-j" #'windmove-left
    "C-k" #'windmove-down)

  ;; Hel adds HJKL and i to special-mode's base map. Match our layout
  ;; there too, without replacing Dired/Magit's own command maps.
  (hel-keymap-set special-mode-map
    "h" #'hel-normal-state
    "i" #'previous-line
    "j" #'left-char
    "k" #'next-line)

  ;; Symex's documented interop callbacks return to the right Hel state.
  (defun symex-user-defined-higher-mode ()
    "Return from Symex to Hel Normal state."
    (hel-normal-state))
  (defun symex-user-defined-lower-mode ()
    "Return from Symex to ordinary insertion."
    (hel-insert-state))
  (defun symex-user-defined-lowest-mode ()
    "Enter Hel Insert state after a Symex insertion command."
    (hel-insert-state))

  ;; Copy via Hel's per-cursor kill rings, but retain explicit OSC 52
  ;; clipboard export on y rather than exporting every deletion.
  (hel-define-command jb-hel-copy ()
    "Copy the Hel selection and export it to the system clipboard."
    ;; hel-copy already visits every cursor; do not replay the wrapper.
    :multiple-cursors nil
    (interactive)
    (let ((was-enabled clipetty-mode))
      (unwind-protect
          (progn
            (unless was-enabled (clipetty-mode 1))
            (hel-copy))
        (unless was-enabled (clipetty-mode -1)))))
  (hel-keymap-global-set :state 'normal "y" #'jb-hel-copy)
  (hel-mode 1))

;; Like Helheim, Space translates C-c bindings and previews them through
;; which-key; insert state still receives literal spaces. Keep C-c p (Cape),
;; C-c e (perspectives), C-c l (language tools), and C-c g (AI/system).
(use-package hel-leader
  :ensure (:host github :repo "helheim-emacs/hel-leader"
           :ref "32230075e01749ace44ddf2d25fca0ba6aa98fbd")
  :after hel
  :demand t
  :custom
  ;; Lowercase g/m must remain usable as native C-c command groups.
  (hel-leader-meta-prefix "M")
  (hel-leader-ctrl-meta-prefix "G")
  :config
  (hel-keymap-set mode-specific-map
    "." #'xref-find-definitions
    "," #'xref-go-back
    "/" #'consult-ripgrep
    ";" #'flash-jump
    "?" #'describe-bindings
    "b b" #'consult-buffer
    "b k" #'kill-current-buffer
    "b s" #'save-buffer
    "f f" #'find-file
    "f r" #'consult-recent-file
    "o t" #'ghostel
    "o p" #'ghostel-project
    "o m" #'magit-status
    "o s" #'symbols-outline-show
    "s l" #'consult-line
    "s r" #'query-replace
    "s R" #'query-replace-regexp
    "s t" #'flash-treesitter
    "s x" #'xref-find-references))

;;; ============================================================================
;;; Completion (minibuffer): Vertico + Orderless + Marginalia + Consult + Embark
;;; ============================================================================

;; Vertico: vertical completion interface for the minibuffer.
(use-package vertico
  :ensure t
  :custom
  (vertico-count 15)
  (vertico-resize nil)
  :config
  (vertico-mode)
  (vertico-multiform-mode)
  (vertico-buffer-mode)
  (setq vertico-multiform-commands
        '((execute-extended-command (vertico-buffer-mode . -1)))))

;; Orderless: flexible matching for completion candidates.
;; Allows space-separated patterns matched in any order.
(use-package orderless
  :ensure t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles partial-completion)))))

;; Marginalia: rich annotations in the minibuffer.
(use-package marginalia
  :ensure t
  :commands (marginalia-mode marginalia-cycle)
  :hook (elpaca-after-init . marginalia-mode))

;; Consult: enhanced search, navigation, and buffer commands.
(use-package consult
  :ensure t
  :bind (;; C-c bindings in `mode-specific-map'
         ("C-c M-x" . consult-mode-command)
         ("C-c h" . consult-history)
         ("C-c k" . consult-kmacro)
         ("C-c m" . consult-man)
         ("C-c i" . consult-info)
         ([remap Info-search] . consult-info)
         ;; C-x bindings in `ctl-x-map'
         ("C-x M-:" . consult-complex-command)
         ("C-x b" . consult-buffer)
         ("C-x 4 b" . consult-buffer-other-window)
         ("C-x 5 b" . consult-buffer-other-frame)
         ("C-x t b" . consult-buffer-other-tab)
         ("C-x r b" . consult-bookmark)
         ("C-x p b" . consult-project-buffer)
         ;; Custom M-# bindings for fast register access
         ("M-#" . consult-register-load)
         ("M-'" . consult-register-store)
         ("C-M-#" . consult-register)
         ;; Other custom bindings
         ("M-y" . consult-yank-pop)
         ;; M-g bindings in `goto-map'
         ("M-g e" . consult-compile-error)
         ("M-g f" . consult-flymake)
         ("M-g g" . consult-goto-line)
         ("M-g M-g" . consult-goto-line)
         ("M-g o" . consult-outline)
         ("M-g m" . consult-mark)
         ("M-g k" . consult-global-mark)
         ("M-g i" . consult-imenu)
         ("M-g I" . consult-imenu-multi)
         ;; M-s bindings in `search-map'
         ("M-s d" . consult-find)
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
         ("M-e" . consult-isearch-history)
         ("M-s e" . consult-isearch-history)
         ("M-s l" . consult-line)
         ("M-s L" . consult-line-multi)
         ;; Minibuffer history
         :map minibuffer-local-map
         ("M-s" . consult-history)
         ("M-r" . consult-history))

  :hook (completion-list-mode . consult-preview-at-point-mode)

  :init
  (setq register-preview-delay 0.5
        register-preview-function #'consult-register-format)
  (advice-add #'register-preview :override #'consult-register-window)
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)

  :config
  (consult-customize
   consult-theme :preview-key '(:debounce 0.2 any)
   consult-ripgrep consult-git-grep consult-grep
   consult-bookmark consult-recent-file consult-xref
   consult-source-bookmark consult-source-file-register
   consult-source-recent-file consult-source-project-recent-file
   :preview-key '(:debounce 0.4 any))
  (setq consult-narrow-key "<"))

;; Embark: context-sensitive actions on completion candidates.
(use-package embark
  :ensure t
  :commands (embark-act
             embark-dwim
             embark-export
             embark-collect
             embark-bindings
             embark-prefix-help-command)
  :bind
  (("C-." . embark-act)
   ("C-;" . embark-dwim)
   ("C-h B" . embark-bindings))

  :init
  (setq prefix-help-command #'embark-prefix-help-command)

  :config
  (add-to-list 'display-buffer-alist
               '("\\`\\*Embark Collect \\(Live\\|Completions\\)\\*"
                 nil
                 (window-parameters (mode-line-format . none)))))

;; Embark-consult: integration between Embark and Consult.
(use-package embark-consult
  :ensure t
  :hook
  (embark-collect-mode . consult-preview-at-point-mode))

;; consult-project-extra: unified consult interface for project.el
;; (project buffers, project files, and known projects via narrowing).
(use-package consult-project-extra
  :ensure t
  :bind (("C-x p f" . consult-project-extra-find)
         ("C-x p F" . consult-project-extra-find-other-window)))

;; consult-dir: multi-source directory picker for the minibuffer.
;; Provides quick access to current dir, project roots, recent dirs,
;; and bookmarks via consult narrowing.  Also works inside the
;; minibuffer (e.g. during find-file) to switch directories on the fly.
(use-package consult-dir
  :ensure t
  :bind (("C-x C-d" . consult-dir)
         :map vertico-map
         ("C-x C-d" . consult-dir)
         ("C-x C-j" . consult-dir-jump-file)))

;;;; TODO: consult-dir-jump-file doesn't seem to be working...

;; consult-eglot: narrowed, asynchronous workspace symbol search.
(use-package consult-eglot
  :ensure t
  :after (consult eglot)
  :commands consult-eglot-symbols)

;;; ============================================================================
;;; Completion (in-buffer): Corfu + Cape
;;; ============================================================================

;; Corfu: compact in-buffer completion popup.
(use-package corfu
  :ensure t
  :commands (corfu-mode global-corfu-mode)

  :hook ((prog-mode . corfu-mode)
         (shell-mode . corfu-mode)
         (eshell-mode . corfu-mode))

  :custom
  (read-extended-command-predicate #'command-completion-default-include-p)
  (text-mode-ispell-word-completion nil)
  (tab-always-indent 'complete)

  :config
  (global-corfu-mode))

;; Cape: Completion At Point Extensions.
;; Provides additional completion backends for corfu.
(use-package cape
  :ensure t
  ;; hel-leader must see a keymap here, not an unloaded prefix autoload.
  :demand t
  :commands (cape-dabbrev cape-file cape-elisp-block)
  :bind ("C-c p" . cape-prefix-map)
  :init
  (add-hook 'completion-at-point-functions #'cape-dabbrev)
  (add-hook 'completion-at-point-functions #'cape-file)
  (add-hook 'completion-at-point-functions #'cape-elisp-block))

;;; ============================================================================
;;; Help & discovery
;;; ============================================================================

;; Helpful: better *help* buffers with more contextual information.
(use-package helpful
  :ensure t
  :commands (helpful-callable
             helpful-variable
             helpful-key
             helpful-command
             helpful-at-point
             helpful-function)
  :bind
  ([remap describe-command] . helpful-command)
  ([remap describe-function] . helpful-callable)
  ([remap describe-key] . helpful-key)
  ([remap describe-symbol] . helpful-symbol)
  ([remap describe-variable] . helpful-variable)
  :custom
  (helpful-max-buffers 7))

;;; ============================================================================
;;; Undo
;;; ============================================================================

;; undo-fu: lightweight undo/redo wrapper.
(use-package undo-fu
  :ensure t
  :commands (undo-fu-only-undo
             undo-fu-only-redo
             undo-fu-only-redo-all
             undo-fu-disable-checkpoint)
  :bind (("C-z" . undo-fu-only-undo)
         ("C-S-z" . undo-fu-only-redo)))

;; undo-fu-session: persist undo history across Emacs sessions.
(use-package undo-fu-session
  :ensure t
  :commands undo-fu-session-global-mode
  :hook (elpaca-after-init . undo-fu-session-global-mode))

;;; ============================================================================
;;; Navigation
;;; ============================================================================

;; Avy: jump to visible text with minimal keystrokes.
(use-package avy
  :ensure t
  :commands (avy-gotochar
             avy-goto-char-2
             avy-next))

(use-package casual-avy
  :ensure t
  :after avy
  :bind ("s-k" . casual-avy-tmenu))

;; Flash: incremental search-based navigation with jump labels.
;; Unlike avy's fixed-length input, flash lets you type an arbitrary
;; search pattern and shows labels alongside results as you type.
(use-package flash
  :ensure (:host github :repo "Prgebish/flash")
  :commands (flash-jump flash-jump-continue flash-treesitter)
  :config
  (setq flash-multi-window t)
  (setq flash-backdrop t)
  (setq flash-rainbow t)
  (setq flash-nohlsearch t)
  (setq flash-search-history t)
  (setq flash-label-position 'overlay)
  (require 'flash-isearch)
  (flash-isearch-mode 1))

;; Switchy-window: MRU-based window switching. Pressing the key in
;; quick succession cycles windows by recency; pausing locks the
;; selection.
(use-package switchy-window
  :ensure t
  :bind ("s-o" . switchy-window)
  :init
  (switchy-window-minor-mode))

;;; ============================================================================
;;; Git
;;; ============================================================================

;; Transient: required by magit. The built-in version is too old,
;; so we install the current version from MELPA via Elpaca.
(use-package transient
  :ensure t)

;; Magit: full-featured git porcelain inside Emacs.
(use-package magit
  :ensure t
  :after transient
  :commands (magit-status
             magit-dispatch
             magit-file-dispatch)
  :bind (("C-x g" . magit-status)
         ("C-x M-g" . magit-dispatch))
  :custom
  (magit-display-buffer-function #'magit-display-buffer-fullframe-status-v1)
  :config
  ;; Native Magit keys are preserved by the Hel exclusions above.

  (defun jb-magit-open-repo ()
    "Open the remote origin repo URL in a browser."
    (interactive)
    (if-let ((url (magit-get "remote" "origin" "url")))
        (browse-url (jb-parse-git-remote-url url))
      (user-error "No remote.origin.url configured")))

  (defun jb-magit-open-pr ()
    "Open the PR for the current branch, or create one if none exists.
Uses `gh' for GitHub/GHE remotes, `fj' for Forgejo/Codeberg."
    (interactive)
    (let ((toplevel (magit-toplevel)))
      (unless toplevel
        (user-error "Not in a git repository"))
      (let* ((default-directory toplevel)
             (process-environment
              (cons (concat "BROWSER=" (expand-file-name "~/bin/opener-open"))
                    process-environment))
             (buf (generate-new-buffer " *gh-output*")))
        (unwind-protect
            (let ((rc (call-process "gh" nil buf nil
                                    "pr" "view" "--web")))
              (if (= rc 0)
                  nil
                (let ((output (with-current-buffer buf (buffer-string))))
                  (if (string-match-p "none of the git remotes" output)
                      (call-process "fj" nil nil nil "pr" "create" "--web")
                    (call-process "gh" nil nil nil "pr" "create" "--web")))))
          (kill-buffer buf)))))

  (define-key magit-status-mode-map (kbd "o") #'jb-magit-open-repo)
  (define-key magit-status-mode-map (kbd "O") #'jb-magit-open-pr)

  ;; Hide nested-repo clone dirs from the untracked-files section in the VDR
  ;; workbench.  Those dirs (see repos.json) are intentionally untracked so
  ;; search tools can read them, but that means they show up under "Untracked
  ;; files" where `k' (magit-discard) would recursively delete a whole clone.
  ;; This is a display-only filter: it touches nothing in git's index or ignore
  ;; machinery, so ripgrep/search still see everything.
  (defvar jb-magit-hidden-untracked-dirs '("services" "habitat" "tools" "docs")
    "Top-level dirs (nested repo clones) to hide from Magit's untracked section.")

  (define-advice magit-list-untracked-files
      (:filter-return (files) jb-hide-nested-repo-clones)
    "Hide the nested-repo clone dirs, but only in the VDR workbench repo."
    (if-let ((top (magit-toplevel)))
        (if (file-exists-p (expand-file-name "repos.json" top))
            (let ((re (concat "\\`\\(" (regexp-opt jb-magit-hidden-untracked-dirs)
                              "\\)/")))
              (seq-remove (lambda (f) (string-match-p re f)) files))
          files)
      files)))

;; difftastic: structural diffs (via difft CLI) inside Emacs.
;; Integrates with magit-diff, magit-blame, and dired.
(use-package difftastic
  :ensure t
  :defer t
  :config
  ;; Default to unified one-column output (avoids narrow side-by-side issues).
  (add-to-list 'difftastic-difft-environment "DFT_DISPLAY=inline"))

;; Render structural diffs as native Magit sections, retaining file, chunk,
;; and selected-line staging.  Keep the existing one-column preference.
(use-package magit-difftastic
  :ensure (:host github :repo "rschmukler/magit-difftastic")
  :if (executable-find "difft")
  :after magit
  :custom
  (magit-difftastic-display "inline")
  :config
  ;; Difftastic paints changed tokens itself. Magit's generic body highlight
  ;; masks their red/green backgrounds; keep focus on these hunk headings only.
  (cl-defmethod magit-section-highlight :around ((section magit-section))
    (if (eq (oref section type) 'magit-difftastic-hunk)
        (magit-section-highlight-range
         (oref section start) (or (oref section content) (oref section end))
         (oref section heading-highlight-face))
      (cl-call-next-method)))
  (magit-difftastic-mode +1))

(use-package difftastic-bindings
  :ensure nil
  :after difftastic
  :config (difftastic-bindings-mode))

;;; ============================================================================
;;; Snippets
;;; ============================================================================

;; yasnippet-snippets: official collection of snippets.
;; Declared before yasnippet so it's available when yas-global-mode loads.
(use-package yasnippet-snippets
  :ensure t
  :after yasnippet)

;; YASnippet: template expansion system.
(use-package yasnippet
  :ensure t
  :commands (yas-minor-mode
             yas-global-mode)
  :hook (elpaca-after-init . yas-global-mode)
  :custom
  (yas-also-auto-indent-first-line t)
  (yas-also-indent-empty-lines t)
  (yas-snippet-revival nil)
  (yas-wrap-around-region nil)
  :init
  (setq yas-verbosity 0))

;;; ============================================================================
;;; Tree-sitter
;;; ============================================================================

;; treesit-auto: keep the package for grammar installation only.
;; `global-treesit-auto-mode' is intentionally disabled because
;; `treesit-auto--ready-p' runs on every `find-file' and takes ~1.8s
;; per call (known issue: treesit-auto#135).  Instead, remap modes
;; manually via `major-mode-remap-alist'.
(use-package treesit-auto
  :ensure t
  :custom
  (treesit-auto-install 'prompt))

(setq major-mode-remap-alist
      '((c-mode         . c-ts-mode)
        (c++-mode       . c++-ts-mode)
        (python-mode    . python-ts-mode)
        (json-mode      . json-ts-mode)
        (sh-mode        . bash-ts-mode)
        (css-mode       . css-ts-mode)
        (yaml-mode      . yaml-ts-mode)
        (toml-mode      . toml-ts-mode)))

;; kdl-mode: major mode for KDL document language files (.kdl).
;; Uses tree-sitter for highlighting (auto-installs grammar), derives from
;; prog-mode so auto-olivetti picks it up.
(use-package kdl-mode
  :ensure t)

;;; ============================================================================
;;; Code navigation
;;; ============================================================================

;; breadcrumb: project and Eglot/Imenu symbol paths in the header line.
(use-package breadcrumb
  :ensure t
  :hook (elpaca-after-init . breadcrumb-mode))

;; dumb-jump: jump-to-definition using ripgrep/grep heuristics.
;; Falls back gracefully when no LSP is available.
(use-package dumb-jump
  :ensure t
  :commands dumb-jump-xref-activate
  :init
  (add-hook 'xref-backend-functions #'dumb-jump-xref-activate 90)
  (setq dumb-jump-aggressive nil)
  (setq dumb-jump-max-find-time 3)
  (setq dumb-jump-selector 'completing-read)
  (when (executable-find "rg")
    (setq dumb-jump-force-searcher 'rg)
    (setq dumb-jump-prefer-searcher 'rg)))

;;; ============================================================================
;;; Session & buffer management
;;; ============================================================================

;; Kill the current buffer immediately instead of prompting.
(keymap-global-set "C-x k" #'kill-current-buffer)

;; persp-mode: named buffer/window workspaces shared among frames. Each host
;; keeps its own state under var/persp-confs/ (never in the dotfiles checkout).
;; Use C-c e rather than upstream's C-c p, which belongs to Cape here.
(use-package persp-mode
  :ensure (:host github :repo "Bad-ptr/persp-mode.el")
  :demand t
  :custom
  (persp-keymap-prefix (kbd "C-c e"))
  (persp-auto-save-opt 3)       ; Save on exit, disable, and last client frame.
  (persp-auto-resume-time 3.0)  ; Upstream handles the first daemon client frame.
  (persp-autokill-buffer-on-remove nil)
  :config
  (persp-mode 1))

;; buffer-terminator: automatically kill inactive buffers to keep the
;; buffer list clean and reduce resource usage.
(use-package buffer-terminator
  :ensure t
  :custom
  (buffer-terminator-verbose nil)
  (buffer-terminator-inactivity-timeout (* 30 60)) ; 30 minutes
  (buffer-terminator-interval (* 10 60))           ; 10 minutes
  :config
  (buffer-terminator-mode 1))

;;; ============================================================================
;;; Formatting
;;; ============================================================================

;; format-all: auto-format buffers on save using external tools.
;; Used for languages where the LSP server does not provide formatting
;; (Python via basedpyright, Racket, Emacs Lisp).  Languages with LSP
;; formatting (Go, Terraform, Typst) keep using eglot-format-buffer.
(use-package format-all
  :ensure t
  :commands (format-all-mode
             format-all-ensure-formatter
             format-all-buffer)
  :hook ((python-ts-mode . format-all-mode)
         (emacs-lisp-mode . format-all-mode))
  :config
  (setq-default format-all-formatters
                '(("Python" ruff)
                  ("Emacs Lisp" emacs-lisp))))

;;; ============================================================================
;;; Languages
;;; ============================================================================

;;; Clojure: tree-sitter syntax/indentation, Eglot + clojure-lsp for static
;;; language intelligence and Flymake diagnostics, and CIDER for REPL work.
;;; Structural editing remains owned by Symex.

(defun jb-clojure-setup ()
  "Enable static tooling and Eglot formatting for Clojure buffers."
  (eglot-ensure)
  (add-hook 'before-save-hook #'eglot-format-buffer -10 t))

(use-package clojure-mode
  :ensure t
  :defer t)

(use-package clojure-ts-mode
  :ensure t
  :defer t
  :mode (("\\.clj\\'" . clojure-ts-mode)
         ("\\.cljs\\'" . clojure-ts-clojurescript-mode)
         ("\\.cljc\\'" . clojure-ts-clojurec-mode)
         ("\\.edn\\'" . clojure-ts-mode))
  :hook ((clojure-ts-mode . jb-clojure-setup))
  :config
  ;; Symex currently lists only the classic Clojure modes.  Register the
  ;; tree-sitter modes with both its structural and CIDER runtime interfaces.
  (let ((modes '(clojure-ts-mode
                 clojure-ts-clojurescript-mode
                 clojure-ts-clojurec-mode)))
    (with-eval-after-load 'symex-primitives-lisp
      (dolist (mode modes)
        (add-to-list 'symex-lisp-modes mode)
        (add-hook (intern (format "%s-hook" mode)) #'symex-lisp-mode)))
    (with-eval-after-load 'symex-interface-clojure
      (dolist (mode modes)
        (add-to-list 'symex-clojure-modes mode))
      (symex-interface-register-clojure))))

(use-package cider
  :ensure t
  :after clojure-mode
  :commands (cider-connect-clj cider-jack-in-clj cider-jack-in-cljs)
  :hook ((clojure-ts-mode . cider-mode))
  :custom
  ;; Keep clojure-lsp as the primary xref backend; CIDER remains a fallback
  ;; when its live REPL can answer something static analysis cannot.
  (cider-xref-fn-depth 90))

;;; Chez Scheme: Geiser for the REPL, evaluation, documentation and
;;; navigation.  Structural editing is provided by Symex above.
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs '(scheme-mode . ("czlsp" "--stdio"))))
(add-hook 'scheme-mode-hook #'eglot-ensure)

;; Chez top-level programs.  .sls is already in scheme-mode's default entry;
;; .ss is dispatched between Chez and Gerbil below.
(add-to-list 'auto-mode-alist '("\\.sps\\'" . scheme-mode))


(use-package geiser
  :ensure t
  :demand t
  :custom
  ;; Chez is the only Scheme implementation Geiser should consider.
  (geiser-active-implementations '(chez))
  (geiser-default-implementation 'chez)
  ;; Enable Geiser in Scheme buffers; start the REPL on demand (M-x geiser).
  (geiser-mode-auto-p t)
  (geiser-mode-start-repl-p nil)
  ;; Keep dependencies and load paths isolated between projects.
  (geiser-repl-per-project-p t))

(use-package geiser-chez
  :ensure t
  :demand t
  :after geiser
  :custom
  ;; /usr/bin/scheme is Chez 9.5.8; use the threaded 10.4.1 build.
  (geiser-chez-binary "/usr/lib/csv10.4.1/ta6le/scheme")
  (geiser-chez-csug-url "https://cisco.github.io/ChezScheme/csug/"))

;;; Gerbil Scheme: load the editing mode from the local lsp-for-reals checkout
;;; (indentation that agrees with gxfmt, .gxfmt rules, here-strings).  To go
;;; back to upstream, restore
;;;   :ensure (:host github :repo "mighty-gerbils/gerbil" :files ("etc/gerbil-mode.el"))
;;; `gerbil-mode' uses `gxi' for its inferior Scheme process; launch one with
;;; M-x run-scheme from a Gerbil buffer.  Eglot starts gxlsp automatically.

(defun jb-scheme-or-gerbil-mode ()
  "Open a .ss file in `gerbil-mode' if it is Gerbil code, else `scheme-mode'.
Gerbil and Chez Scheme both use .ss.  Gerbil code sits under a gerbil.pkg,
or (Gerbil's own bootstrap sources) declares a prelude, package or
namespace, or imports a :module path, which Chez code never does."
  (if (or (and buffer-file-name
               (locate-dominating-file buffer-file-name "gerbil.pkg"))
          (save-excursion
            (goto-char (point-min))
            (re-search-forward
             "^\\(?:prelude\\|package\\|namespace\\):\\|(import :"
             (min (point-max) 4000) t)))
      (gerbil-mode)
    (scheme-mode)))

(use-package gerbil-mode
  :ensure nil
  :load-path "~/Code/workbench-gerbil/gerbil__v0.19-lsp-for-reals/etc"
  :demand t
  :hook (gerbil-mode . eglot-ensure)
  :mode (("\\.pkg\\'" . gerbil-mode))
  :config
  ;; gerbil-mode.el claims every .ss file when it loads; replace its entry.
  (setq auto-mode-alist
        (cons '("\\.ss\\'" . jb-scheme-or-gerbil-mode)
              (seq-remove (lambda (entry) (equal (car entry) "\\.ss\\'"))
                          auto-mode-alist)))
  :custom
  (gerbil-program-name (or (executable-find "gxi") "gxi")))

;;; Stardust: dust-mode, ron-mode, REPL and Eglot client from the release's
;;; editors/emacs, per its README.  ~/Code/stardust/current links to the
;;; active release's bin/<os>_<arch>, so the release root is two levels up;
;;; re-pointing that link upgrades the editor support too.  Start the server
;;; with `stardust run' and M-x dust-connect, or C-c M-j to do both.
(let* ((current "~/Code/stardust/current")
       (release (and (file-directory-p current)
                     (expand-file-name "../.." (file-truename current))))
       (emacs-dir (and release (expand-file-name "editors/emacs" release))))
  (when (and emacs-dir (file-directory-p emacs-dir))
    (add-to-list 'load-path (expand-file-name "ron-mode" emacs-dir))
    (add-to-list 'load-path (expand-file-name "dust-mode" emacs-dir))
    (add-to-list 'load-path emacs-dir)
    (with-eval-after-load 'treesit
      (add-to-list 'treesit-extra-load-path
                   (expand-file-name "grammars" emacs-dir)))
    ;; stardust.el requires eglot, which requires compat.  Before Elpaca
    ;; activates packages that resolves to Emacs's built-in compat stub and
    ;; blocks Compat 31, so wait until Elpaca has finished.
    (add-hook 'elpaca-after-init-hook (lambda () (require 'stardust)))))

;;; Ion: ion-mode and its Eglot client from the release's editors/emacs.
;;; Loads lazily on the first .ion file, after Elpaca has activated compat.
(let ((ion-release "~/Code/workbench-stardust/spikes/ion/ion-2026.12.21-x86_64-linux"))
  (when (file-directory-p ion-release)
    (add-to-list 'load-path (expand-file-name "editors/emacs" ion-release))
    (autoload 'ion-mode "ion-mode" "Major mode for Ion source." t)
    (add-to-list 'auto-mode-alist '("\\.ion\\'" . ion-mode))
    (add-hook 'ion-mode-hook #'eglot-ensure)
    (setq ion-server-program (expand-file-name "bin/ion" ion-release))))

;;; Eglot workspace configuration (global, all languages).
;;; gopls: enable staticcheck linting and auto-complete unimported packages.
;;; basedpyright: default settings (works well out of the box).

(with-eval-after-load 'eglot
  ;; Register gxlsp (Gerbil language server, with gxlint diagnostics and
  ;; gxfmt formatting) for `gerbil-mode'.  The snapshot is a frozen build,
  ;; independent of rebuilds in the checkout.
  (add-to-list 'eglot-server-programs
               '(gerbil-mode . ("/home/jay/Code/workbench-gerbil/scratch/gxlsp-snapshot/gxlsp")))

  ;; Register basedpyright as the Python LSP server.
  (add-to-list 'eglot-server-programs
               '((python-mode python-ts-mode)
                 . ("basedpyright-langserver" "--stdio")))

  ;; Register terraform-ls as the LSP server for terraform-mode.
  (add-to-list 'eglot-server-programs
               '(terraform-mode . ("terraform-ls" "serve")))

  ;; Register tinymist as the Typst LSP server.
  ;; initializationOptions are required so that formatterMode is set
  ;; before the first workspace/didChangeConfiguration clobbers it.
  (add-to-list 'eglot-server-programs
               '(typst-ts-mode . ("tinymist" "lsp"
                                  :initializationOptions
                                  (:formatterMode "typstyle"
                                                  :formatterPrintWidth 80))))

  ;; Register nixd as the Nix LSP server.
  (add-to-list 'eglot-server-programs
               '(nix-ts-mode . ("nixd")))

  ;; Register sourcekit-lsp as the Swift LSP server.
  (add-to-list 'eglot-server-programs
               '(swift-mode . ("xcrun" "sourcekit-lsp")))

  ;; Show clangd's parameter/type hints in C/C++ while keeping the quieter
  ;; no-inlay-hints default for other language servers.
  ;; Stardust's server reports evaluation results as inlay hints.
  (defun jb-eglot-configure-inlay-hints ()
    "Enable Eglot inlay hints only in managed C, C++ and DUST buffers."
    (if (and (eglot-managed-p)
             (derived-mode-p 'c-mode 'c++-mode 'c-ts-mode 'c++-ts-mode
                             'dust-mode))
        (eglot-inlay-hints-mode 1)
      (eglot-inlay-hints-mode -1)))
  (add-hook 'eglot-managed-mode-hook #'jb-eglot-configure-inlay-hints)

  ;; Eldoc: single-line echo area by default; full docs on demand via C-c d.
  ;; Prevents the echo area from resizing and the *eldoc* buffer from
  ;; stealing windows.  Press C-c d to open the full documentation buffer
  ;; when the one-liner isn't enough.
  (setq eldoc-echo-area-use-multiline-p nil)
  (global-set-key (kbd "C-c d") #'eldoc-doc-buffer)

  ;; Pin the *eldoc* buffer to the bottom of the frame so it never
  ;; hijacks an existing code window.
  (add-to-list 'display-buffer-alist
               '("^\\*eldoc for" display-buffer-at-bottom))

  ;; Disable the JSONRPC events buffer to avoid logging overhead.
  (setq eglot-events-buffer-size 0)

  ;; Workspace configuration: dispatched per-server.
  ;; tinymist's workspace/didChangeConfiguration handler calls
  ;; `update_by_map' (not `update'), which does NOT unwrap a
  ;; "tinymist" namespace.  We must therefore send flat keys for
  ;; tinymist while keeping the usual namespaced plist for other
  ;; servers.
  (setq-default eglot-workspace-configuration
                (lambda (server)
                  (let ((modes (mapcar #'car (eglot--languages server))))
                    (cond
                     ((memq 'typst-ts-mode modes)
                      '(:formatterMode "typstyle"
                                       :formatterPrintWidth 80))
                     ((or (memq 'go-ts-mode modes)
                          (memq 'go-mode modes)
                          (memq 'templ-ts-mode modes))
                      '(:gopls (:staticcheck t
                                             :completeUnimported t)))
                     ((or (memq 'python-ts-mode modes)
                          (memq 'python-mode modes))
                      '(:basedpyright.analysis (:typeCheckingMode "basic")))
                     (t nil))))))

;;; Go

;; Teach project.el to find go.mod as project root so Eglot scopes
;; the workspace correctly for Go modules.
(with-eval-after-load 'project
  (defun jb-project-find-go-module (dir)
    "Find the nearest parent directory containing go.mod."
    (when-let ((root (locate-dominating-file dir "go.mod")))
      (cons 'go-module root)))

  (cl-defmethod project-root ((project (head go-module)))
    (cdr project))

  (add-hook 'project-find-functions #'jb-project-find-go-module)

  ;; Project dispatch menu: shown after selecting a project via
  ;; `project-switch-project'.  Wire up consult-based commands so
  ;; the dispatch menu matches our C-x p keybindings.
  (setq project-switch-commands
        '((consult-project-extra-find "Find file" ?f)
          (consult-project-buffer "Buffer" ?b)
          (consult-ripgrep "Ripgrep" ?r)
          (project-find-dir "Find directory" ?d)
          (magit-project-status "Magit" ?m)
          (project-vc-dir "VC-Dir" ?v)
          (ghostel-project "Shell" ?s)
          (ghostel-project-list-buffers "Shell buffers" ?S)
          (project-eshell "Eshell" ?e)))

  )

;; Load project.el at startup to register Go module roots and dispatch commands.
;; Wait for Elpaca so the GNU ELPA project.el that Eglot needs loads, not the
;; built-in one.
(add-hook 'elpaca-after-init-hook (lambda () (require 'project)))

;;; Language tools

;; Discoverable Eglot/Dape command group; which-key labels the C-c l prefix.
(defvar-keymap jb-language-tools-map
  :doc "Language intelligence and debugging commands."
  "a" #'eglot-code-actions
  "b" #'flymake-show-buffer-diagnostics
  "B" #'dape-breakpoint-toggle
  "d" #'xref-find-definitions
  "e" #'flymake-show-project-diagnostics
  "f" #'eglot-format-buffer
  "h" #'eldoc-doc-buffer
  "i" #'eglot-find-implementation
  "o" #'symbols-outline-show
  "r" #'xref-find-references
  "R" #'eglot-rename
  "s" #'consult-eglot-symbols
  "t" #'eglot-find-typeDefinition
  "x" #'dape)

(keymap-global-set "C-c l" jb-language-tools-map)

;;; C / C++

(defun jb-c-cpp-enable-auto-completion ()
  "Enable prompt Corfu completion in C and C++ buffers."
  (setq-local corfu-auto t
              corfu-auto-delay 0.1
              corfu-auto-prefix 2))

;; c-ts-mode and c++-ts-mode: tree-sitter based C/C++ modes (built-in).
;; Eglot automatically selects clangd when it is available on PATH.
(use-package c-ts-mode
  :ensure nil
  :defer t
  :hook ((c-mode . jb-c-cpp-enable-auto-completion)
         (c++-mode . jb-c-cpp-enable-auto-completion)
         (c-ts-mode . jb-c-cpp-enable-auto-completion)
         (c++-ts-mode . jb-c-cpp-enable-auto-completion)
         (c-mode . eglot-ensure)
         (c++-mode . eglot-ensure)
         (c-ts-mode . eglot-ensure)
         (c++-ts-mode . eglot-ensure)))

;;; Debugging

;; dape: Emacs-native Debug Adapter Protocol client.  GDB 14.1+ provides
;; the adapter directly on Linux; lldb-dap is used on macOS.
(use-package dape
  :ensure t
  :commands (dape dape-breakpoint-toggle dape-kill dape-restart)
  :custom
  (dape-buffer-window-arrangement 'right)
  :config
  (dape-breakpoint-global-mode 1)
  (repeat-mode 1))

;;; LeetCode

;; Browse problems, run test cases, and submit solutions from Emacs.
(use-package leetcode
  :ensure (:host github :repo "kaiwk/leetcode.el")
  :commands (leetcode leetcode-try leetcode-submit)
  :custom
  (leetcode-prefer-language "python3")
  (leetcode-save-solutions t)
  (leetcode-directory "~/leetcode")
  :init
  (dolist (command '(jb-leetcode-new-attempt jb-leetcode-view-attempts
                     jb-leetcode-open-notes))
    (autoload command (expand-file-name "~/dotfiles/config/emacs/leetcode-workflow.el") nil t))
  :config
  (load (expand-file-name "~/dotfiles/config/emacs/leetcode-session.el")
        nil 'nomessage)
  (require 'leetcode-workflow
           (expand-file-name "~/dotfiles/config/emacs/leetcode-workflow.el")))

;;; Go

;; go-ts-mode: tree-sitter based Go major mode (built-in).
;; Hooks: eglot for LSP, format + organize imports on save.
(use-package go-ts-mode
  :ensure nil
  :defer t
  :mode "\\.go\\'"
  :hook ((go-ts-mode . eglot-ensure))
  :config
  (setq go-ts-mode-indent-offset tab-width)
  (defun jb-go-before-save-hooks ()
    "Set up format-on-save and organize-imports-on-save for Go."
    (add-hook 'before-save-hook #'eglot-format-buffer -10 t)
    (add-hook 'before-save-hook
              (lambda ()
                (when (eglot-managed-p)
                  (call-interactively #'eglot-code-action-organize-imports)))
              nil t))
  (add-hook 'go-ts-mode-hook #'jb-go-before-save-hooks))

;;; Templ (Go HTML templating)

;; templ-ts-mode: tree-sitter based major mode for templ template files.
;; Provides syntax highlighting, indentation, and eglot integration
;; with the templ LSP server (`templ lsp`).  The package automatically
;; registers .templ in auto-mode-alist and eglot-server-programs.
(use-package templ-ts-mode
  :ensure t
  :defer t
  :mode "\\.templ\\'"
  :hook ((templ-ts-mode . eglot-ensure))
  :custom
  (templ-ts-mode-grammar-install 'auto)
  :config
  (defun jb-templ-before-save-hooks ()
    "Set up format-on-save for templ via eglot (templ lsp)."
    (add-hook 'before-save-hook #'eglot-format-buffer -10 t))
  (add-hook 'templ-ts-mode-hook #'jb-templ-before-save-hooks))

;;; Jinja templates

;; Jinja recommends a double extension (user.html.jinja); Ansible and the
;; Nomad generators use .j2.  Strip the template suffix so the inner
;; extension picks the host mode, the same way Emacs treats .in and .orig:
;; default.nomad.j2 opens in hcl-mode, Makefile.j2 in makefile-mode.
(defconst jb-jinja-file-regexp "\\.\\(?:j2\\|jinja2?\\)\\'"
  "Regexp matching the suffix of Jinja template file names.")

(add-to-list 'auto-mode-alist (list jb-jinja-file-regexp nil t))

(defconst jb-jinja-font-lock-keywords
  '(("{#\\(?:[^#]\\|#[^}]\\)*#}" 0 'font-lock-comment-face t)
    ("{%\\(?:[^%]\\|%[^}]\\)*%}" 0 'font-lock-preprocessor-face t)
    ("{{\\(?:[^}]\\|}[^}]\\)*}}" 0 'font-lock-preprocessor-face t))
  "Font-lock rules that paint Jinja tags over the host mode's faces.")

(define-minor-mode jb-jinja-mode
  "Highlight Jinja tags on top of the buffer's major mode."
  :lighter " Jinja"
  (if jb-jinja-mode
      (font-lock-add-keywords nil jb-jinja-font-lock-keywords 'append)
    (font-lock-remove-keywords nil jb-jinja-font-lock-keywords))
  (font-lock-flush))

(defun jb-jinja-maybe-enable ()
  "Enable `jb-jinja-mode' in buffers visiting Jinja template files."
  (when (and buffer-file-name
             (string-match-p jb-jinja-file-regexp buffer-file-name))
    (jb-jinja-mode 1)))

(add-hook 'after-change-major-mode-hook #'jb-jinja-maybe-enable)

;;; Python

(defun jb-insert-python-section (section)
  "Insert a Python section header comment for SECTION at point.
Produces a line like: # Input ----------------------------------------------"
  (interactive "sSection: ")
  (let ((suffix (make-string (max 0 (- 72 (length section) 3)) ?-)))
    (insert (format "# %s %s\n" section suffix))))

;; python-ts-mode: tree-sitter based Python major mode (built-in).
;; Hooks: eglot for LSP (basedpyright), compile-command for M-x compile.
;; Format-on-save via format-all (ruff) — see Formatting section above.
(use-package python
  :ensure nil
  :defer t
  :hook ((python-ts-mode . eglot-ensure))
  :bind (:map python-ts-mode-map
              ("C-c C-s" . jb-insert-python-section))
  :config
  (defun jb-python-compile-command ()
    "Set compile-command to run the current Python file."
    (setq-local compile-command
                (concat "python3 "
                        (when buffer-file-name
                          (shell-quote-argument
                           (file-name-nondirectory buffer-file-name))))))
  (add-hook 'python-ts-mode-hook #'jb-python-compile-command))

;;; JSON

;; json-ts-mode: tree-sitter based JSON major mode (built-in).
;; treesit-auto handles auto-mode-alist and grammar installation.
;; Eglot has built-in server registration for vscode-json-language-server.
(use-package json-ts-mode
  :ensure nil
  :defer t
  :hook ((json-ts-mode . eglot-ensure))
  :custom
  (json-ts-mode-indent-offset 2))

;;; SSH configuration

;; ssh-config-mode: major modes for SSH client/server configuration,
;; known_hosts, and authorized_keys files.
(use-package ssh-config-mode
  :ensure (:host github :repo "peterhoeg/ssh-config-mode-el")
  :defer t)

;;; Terraform

;; terraform-mode: major mode for Terraform/HCL configuration files.
;; Provides syntax highlighting, indentation, and imenu.
;; hcl-mode is pulled in automatically as a dependency.
(use-package terraform-mode
  :ensure t
  :defer t
  :hook ((terraform-mode . eglot-ensure))
  :custom
  (terraform-indent-level 2)
  (terraform-format-on-save nil)
  :config
  (defun jb-terraform-before-save-hooks ()
    "Set up format-on-save for Terraform via eglot (terraform-ls)."
    (add-hook 'before-save-hook #'eglot-format-buffer -10 t))
  (add-hook 'terraform-mode-hook #'jb-terraform-before-save-hooks))

;;; Nix

;; nix-ts-mode: tree-sitter based major mode for Nix expressions.
;; Provides syntax highlighting and indentation via tree-sitter-nix.
;; LSP provided by nixd via eglot; formatting via nixfmt (eglot).
(use-package nix-ts-mode
  :ensure t
  :defer t
  :mode "\\.nix\\'"
  :hook ((nix-ts-mode . eglot-ensure))
  :config
  (defun jb-nix-before-save-hooks ()
    "Set up format-on-save for Nix via eglot (nixd/nixfmt)."
    (add-hook 'before-save-hook #'eglot-format-buffer -10 t))
  (add-hook 'nix-ts-mode-hook #'jb-nix-before-save-hooks))

;;; Swift

;; swift-mode: major mode for Swift source files.
;; Provides syntax highlighting, indentation, imenu, and REPL support.
;; LSP provided by sourcekit-lsp via eglot; formatting on save via eglot.
(use-package swift-mode
  :ensure t
  :defer t
  :mode "\\.swift\\'"
  :hook ((swift-mode . eglot-ensure))
  :config
  (defun jb-swift-before-save-hooks ()
    "Set up format-on-save for Swift via eglot (sourcekit-lsp)."
    (add-hook 'before-save-hook #'eglot-format-buffer -10 t))
  (add-hook 'swift-mode-hook #'jb-swift-before-save-hooks))

;;; D2 diagrams

(use-package d2-mode
  :ensure (:host github :repo "andorsk/d2-mode")
  :mode "\\.d2\\'")

;;; Markdown

;; markdown-mode: syntax highlighting, editing commands, and preview for
;; Markdown documents.  Also provides faces used by punct highlighting.
(use-package markdown-mode
  :ensure t
  :commands (gfm-mode
             gfm-view-mode
             markdown-mode
             markdown-view-mode)
  :custom
  (markdown-fontify-code-blocks-natively t)
  :bind
  (:map markdown-mode-map
        ("C-c C-e" . markdown-do)))

;; markdown-modern is a separate major mode, not a markdown-mode minor mode.
(use-package markdown-modern
  :ensure (:host github :repo "rjprins/markdown-modern")
  :commands markdown-modern-mode
  :custom
  (markdown-modern-variable-pitch t))

;; Select the major mode when opening files; the frame hooks also update
;; already open Markdown buffers when GUI/TTY eligibility changes.
(jb-markdown-register-mode)
;; markdown-mode's generated autoload also prepends its own association.
(add-hook 'elpaca-after-init-hook #'jb-markdown-register-mode)

;;; Djot

;; Home Manager supplies the pinned grammar required by djot-mode.
(use-package djot-mode
  :ensure (:host github :repo "jaybonthius/djot-mode.el")
  :custom
  (djot-hide-markup t)
  (djot-descriptive-links t)
  (djot-src-fontify-natively t)
  :mode (("\\.dj\\'" . djot-mode)
         ("\\.djot\\'" . djot-mode))
  :hook (djot-mode . visual-line-mode))

(use-package djot-modern
  :ensure (:host github :repo "jaybonthius/djot-modern.el")
  :custom
  (djot-modern-prose-face 'variable-pitch)
  :commands djot-modern-mode
  :hook (djot-mode . jb-djot-apply-presentation))

;;; Racket

;; Helper functions defined before use-package forms so they are
;; available immediately at init time, avoiding Elpaca's deferred
;; evaluation race condition where hooks fire before the use-package
;; body has been evaluated.

(defun jb-insert-lisp-section (section)
  "Insert a Lisp section header comment for SECTION at point.
Produces a line like: ;; Foo ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;"
  (interactive "sSection: ")
  (let ((suffix (make-string (max 0 (- 72 (length section) 4)) ?\;)))
    (insert (format ";; %s %s\n" section suffix))))

(defun jb-racket-mode-hook ()
  "Set up Flymake and format-on-save for Racket buffers."
  (add-hook 'flymake-diagnostic-functions #'jb-flymake-racket-review nil t)
  (flymake-mode 1)
  (add-hook 'after-save-hook #'jb-racket-fixw-on-save nil t))

;; Register hooks immediately — these run at init time, before Elpaca
;; processes its queue, so they're in place when racket-mode activates.
(defun jb-racket-fixw-on-save ()
  "Run `raco fixw' on the file after save, then revert."
  (when (and buffer-file-name (executable-find "raco"))
    (call-process "raco" nil nil nil "fixw" "--ensure-newline-eof" buffer-file-name)
    (revert-buffer t t t)))

(defun jb-racket-fmt ()
  "Format the current buffer using `raco fmt' (full reformatter)."
  (interactive)
  (unless (executable-find "raco")
    (user-error "Cannot find `raco' on exec-path"))
  (let ((point-pos (point))
        (win-start (window-start))
        (temp-buf (generate-new-buffer " *raco-fmt*")))
    (unwind-protect
        (if (zerop (call-process-region (point-min) (point-max)
                                        "raco" nil temp-buf nil "fmt"))
            (let ((formatted (with-current-buffer temp-buf (buffer-string))))
              (erase-buffer)
              (insert formatted)
              (goto-char (min point-pos (point-max)))
              (set-window-start (selected-window) (min win-start (point-max))))
          (user-error "raco fmt failed"))
      (kill-buffer temp-buf))))

(add-hook 'racket-mode-hook #'jb-racket-mode-hook)
(add-hook 'racket-mode-hook #'racket-xp-mode)
(add-hook 'racket-hash-lang-mode-hook #'racket-xp-mode)

;; Enable upstream semantic binding faces for hash-lang buffers.
;; This uses racket-xp/check-syntax annotations only; no regex hacks.
(defun jb-racket-hash-lang-semantic-hook (_module-language)
  "Prefer XP semantic binding faces in `racket-hash-lang-mode' buffers."
  (setq-local racket-xp-add-binding-faces t))

(add-hook 'racket-hash-lang-module-language-hook
          #'jb-racket-hash-lang-semantic-hook)

;; Punct (.punct) markdown highlighting for racket-hash-lang-mode.
;;
;; Punct files are CommonMark markdown with inline Racket via #lang punct.
;; racket-hash-lang-mode provides Racket back-end integration but its
;; color-lexer treats prose as undifferentiated text.  We layer markdown
;; font-lock keywords on top so headings, bold, italic, links, etc. are
;; visually highlighted while keeping full Racket tooling.
;;
;; This works because racket-hash-lang-mode explicitly supports
;; font-lock-add-keywords: it applies back-end token faces first (setting
;; syntax-table properties for comments/strings), then runs
;; font-lock-fontify-keywords-region for any added keyword rules.

(defvar jb-punct-markdown-keywords
  '(;; YAML front matter: --- delimiters and key: value pairs
    ("^---$" 0 'markdown-markup-face prepend)
    ("^\\([[:alpha:]][[:alnum:]_-]*\\):\\s-+\\(.*\\)$"
     (1 'markdown-metadata-key-face prepend)
     (2 'markdown-metadata-value-face prepend))

    ;; ATX headings: # through ######
    ;; Ordered long-to-short so ###### matches before #.
    ("^\\(######\\)\\s-+\\(.*\\)$"
     (1 'markdown-header-delimiter-face prepend)
     (2 'markdown-header-face-6 prepend))
    ("^\\(#####\\)\\s-+\\(.*\\)$"
     (1 'markdown-header-delimiter-face prepend)
     (2 'markdown-header-face-5 prepend))
    ("^\\(####\\)\\s-+\\(.*\\)$"
     (1 'markdown-header-delimiter-face prepend)
     (2 'markdown-header-face-4 prepend))
    ("^\\(###\\)\\s-+\\(.*\\)$"
     (1 'markdown-header-delimiter-face prepend)
     (2 'markdown-header-face-3 prepend))
    ("^\\(##\\)\\s-+\\(.*\\)$"
     (1 'markdown-header-delimiter-face prepend)
     (2 'markdown-header-face-2 prepend))
    ("^\\(#\\)\\s-+\\(.*\\)$"
     (1 'markdown-header-delimiter-face prepend)
     (2 'markdown-header-face-1 prepend))

    ;; Horizontal rules: three or more -, *, or _ (possibly spaced)
    ("^\\s-*\\([-*_]\\s-*\\)\\{3,\\}$" 0 'markdown-hr-face prepend)

    ;; Blockquotes: > at start of line
    ("^\\s-*\\(>\\)\\s-?\\(.*\\)$"
     (1 'markdown-markup-face prepend)
     (2 'markdown-blockquote-face prepend))

    ;; Unordered list markers: -, *, + at start of line
    ("^\\s-*\\([-*+]\\)\\s-+" 1 'markdown-list-face prepend)
    ;; Ordered list markers: 1. 2. etc.
    ("^\\s-*\\([0-9]+\\.\\)\\s-+" 1 'markdown-list-face prepend)

    ;; Fenced code block delimiters: ``` or ~~~
    ;; Captures optional language identifier separately.
    ("^\\s-*\\(```\\|~~~\\)\\([[:alpha:]][[:alnum:]_+-]*\\)?\\s-*$"
     (1 'markdown-markup-face prepend)
     (2 'markdown-language-keyword-face prepend t))

    ;; Inline code: `code`
    ("\\(`\\)\\([^`\n]+?\\)\\(`\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-inline-code-face prepend)
     (3 'markdown-markup-face prepend))

    ;; Bold: **text** or __text__
    ("\\(\\*\\*\\)\\([^*\n]+?\\)\\(\\*\\*\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-bold-face prepend)
     (3 'markdown-markup-face prepend))
    ("\\(__\\)\\([^_\n]+?\\)\\(__\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-bold-face prepend)
     (3 'markdown-markup-face prepend))

    ;; Italic: *text* or _text_ (but not ** or __)
    ("\\(?:^\\|[^*]\\)\\(\\*\\)\\([^*\n]+?\\)\\(\\*\\)\\(?:[^*]\\|$\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-italic-face prepend)
     (3 'markdown-markup-face prepend))
    ("\\(?:^\\|[^_]\\)\\(_\\)\\([^_\n]+?\\)\\(_\\)\\(?:[^_]\\|$\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-italic-face prepend)
     (3 'markdown-markup-face prepend))

    ;; Strikethrough: ~~text~~
    ("\\(~~\\)\\([^~\n]+?\\)\\(~~\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-strike-through-face prepend)
     (3 'markdown-markup-face prepend))

    ;; Links: [text](url) with optional "title"
    ("\\(\\[\\)\\([^]\n]*\\)\\(\\]\\)(\\([^)\" \t\n]*\\)\\(?:\\s-+\"\\([^\"]*\\)\"\\)?)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-link-face prepend)
     (3 'markdown-markup-face prepend)
     (4 'markdown-url-face prepend)
     (5 'markdown-link-title-face prepend t))

    ;; Images: ![alt](url) with optional "title"
    ("\\(!\\[\\)\\([^]\n]*\\)\\(\\]\\)(\\([^)\" \t\n]*\\)\\(?:\\s-+\"\\([^\"]*\\)\"\\)?)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-link-face prepend)
     (3 'markdown-markup-face prepend)
     (4 'markdown-url-face prepend)
     (5 'markdown-link-title-face prepend t))

    ;; Reference links: [text][ref]
    ("\\(\\[\\)\\([^]\n]*\\)\\(\\]\\)\\(\\[\\)\\([^]\n]*\\)\\(\\]\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-link-face prepend)
     (3 'markdown-markup-face prepend)
     (4 'markdown-markup-face prepend)
     (5 'markdown-reference-face prepend)
     (6 'markdown-markup-face prepend))

    ;; Reference definitions: [ref]: url "title"
    ("^\\s-*\\(\\[\\)\\([^]\n]+\\)\\(\\]\\):\\s-+\\(\\S-+\\)\\(?:\\s-+\"\\([^\"]*\\)\"\\)?$"
     (1 'markdown-markup-face prepend)
     (2 'markdown-reference-face prepend)
     (3 'markdown-markup-face prepend)
     (4 'markdown-url-face prepend)
     (5 'markdown-link-title-face prepend t))

    ;; Footnote markers: [^label]
    ("\\(\\[\\^\\)\\([^]\n]+\\)\\(\\]\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-footnote-marker-face prepend)
     (3 'markdown-markup-face prepend))

    ;; GFM tables: lines with | delimiters
    ("^\\s-*|.*|\\s-*$" 0 'markdown-table-face prepend)

    ;; HTML comments: <!-- ... -->
    ("\\(<!--\\)\\(\\(?:.\\|\n\\)*?\\)\\(-->\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-comment-face prepend)
     (3 'markdown-markup-face prepend))

    ;; Angle-bracket URLs: <http://...>
    ("\\(<\\)\\(https?://[^>\n]+\\)\\(>\\)"
     (1 'markdown-markup-face prepend)
     (2 'markdown-plain-url-face prepend)
     (3 'markdown-markup-face prepend))

    ;; Backslash escapes: \* \[ \] etc.
    ("\\(\\\\\\)[\\\\`*_{}\\[\\]()#+.!~|>-]"
     1 'markdown-markup-face prepend)

    ;; Task list checkboxes: - [ ] or - [x] or - [X]
    ("^\\s-*[-*+]\\s-+\\(\\[[ xX]\\]\\)"
     1 'markdown-gfm-checkbox-face prepend)

    ;; Punct inline Racket: •(...) — highlight the bullet marker
    ("\\(•\\)" 1 'markdown-markup-face prepend))
  "Font-lock keywords for CommonMark constructs in Punct files.
Uses `prepend' so markdown faces override the back-end's `text' token
face while respecting syntax-table properties that prevent matches
inside comments and strings.")

(defun jb-punct-hash-lang-hook (module-language)
  "Add or remove markdown font-lock keywords based on MODULE-LANGUAGE.
When the hash-lang is punct, layer CommonMark highlighting on top of
racket-hash-lang-mode's token-based fontification."
  (if (or (and (stringp module-language)
               (string-match-p "punct" module-language))
          ;; Fallback: detect via buffer file extension when the lang
          ;; doesn't supply module-language info.
          (and (null module-language)
               buffer-file-name
               (string-match-p "\\.punct\\'" buffer-file-name)))
      (progn
        (require 'markdown-mode)
        (font-lock-add-keywords nil jb-punct-markdown-keywords 'append)
        (font-lock-flush))
    ;; Non-punct lang: remove markdown keywords if present.
    (font-lock-remove-keywords nil jb-punct-markdown-keywords)
    (font-lock-flush)))

(add-hook 'racket-hash-lang-module-language-hook #'jb-punct-hash-lang-hook)

;; rainbow-delimiters: colorize nested delimiters for visual depth cues.
(use-package rainbow-delimiters
  :ensure t
  :hook ((racket-mode
          racket-hash-lang-mode
          emacs-lisp-mode
          scheme-mode
          geiser-mode
          gerbil-mode
          clojure-ts-mode
          clojure-ts-clojurescript-mode
          clojure-ts-clojurec-mode) . rainbow-delimiters-mode)
  :config
  (jb-modus-dim-inner-parens))

;; Flymake backend for raco review: lint Racket source files.
;; Calls `flymake--log-1', the expansion of `flymake-log', because expanding
;; that macro while this file loads would load the built-in Flymake before
;; Elpaca activates GNU ELPA's.
(defvar-local jb-flymake-racket-review--proc nil
  "The running raco-review process for the current buffer, if any.")

(defun jb-flymake-racket-review (report-fn &rest _args)
  "Flymake backend that runs `raco review' on the current file.
REPORT-FN is the Flymake callback for reporting diagnostics."
  (unless (executable-find "raco")
    (error "Cannot find `raco' on exec-path"))
  (let ((source (current-buffer))
        (filename (buffer-file-name)))
    (when filename
      ;; Kill any previous running process.
      (when (process-live-p jb-flymake-racket-review--proc)
        (kill-process jb-flymake-racket-review--proc))
      (setq jb-flymake-racket-review--proc
            (make-process
             :name "flymake-racket-review"
             :noquery t
             :connection-type 'pipe
             :buffer (generate-new-buffer " *flymake-racket-review*")
             :command (list "raco" "review" filename)
             :sentinel
             (lambda (proc _event)
               (when (memq (process-status proc) '(exit signal))
                 (unwind-protect
                     (if (with-current-buffer source
                           (eq proc jb-flymake-racket-review--proc))
                         (with-current-buffer (process-buffer proc)
                           (goto-char (point-min))
                           (let ((diags nil))
                             (while (search-forward-regexp
                                     "^.+?:\\([0-9]+\\):\\([0-9]+\\):\\(error\\|warning\\):\\(.*\\)$"
                                     nil t)
                               (let* ((line (string-to-number (match-string 1)))
                                      (col (string-to-number (match-string 2)))
                                      (severity (match-string 3))
                                      (msg (string-trim (match-string 4)))
                                      (type (if (string= severity "error") :error :warning))
                                      (region (flymake-diag-region source line col)))
                                 (when region
                                   (push (flymake-make-diagnostic
                                          source (car region) (cdr region) type msg)
                                         diags))))
                             ;; Non-zero exit with no diagnostics: tool error.
                             (when (and (not diags)
                                        (not (zerop (process-exit-status proc)))
                                        (not (eq (process-status proc) 'signal)))
                               (goto-char (point-min))
                               (funcall report-fn :panic
                                        :explanation
                                        (buffer-substring
                                         (point-min)
                                         (min (point-max)
                                              (line-end-position)))))
                             (unless (eq (process-status proc) 'signal)
                               (funcall report-fn diags))))
                       (flymake--log-1 :warning 'post-init
                                       "Canceling obsolete raco review check %s" proc))
                   (kill-buffer (process-buffer proc))))))))))

;; scribble-mode: dedicated major mode for Scribble docs (.scrbl).
(use-package scribble-mode
  :ensure (:host github :repo "priime0/scribble-mode")
  :defer t
  :mode ("\\.scrbl\\'" . scribble-mode))

;; racket-hash-lang: major mode for Racket hash-lang files (.rhm, .punct).
(use-package racket-hash-lang
  :ensure (racket-mode :host github :repo "greghendershott/racket-mode")
  :defer t
  :mode (("\\.rhm\\'" . racket-hash-lang-mode)
         ("\\.punct\\'" . racket-hash-lang-mode))
  :bind (:map racket-hash-lang-mode-map
              ("C-c C-d" . racket-xp-describe)
              ("C-c C-r" . racket-xp-rename)
              ("C-c ."   . xref-find-definitions)
              ("C-c ,"   . xref-go-back)))

;; racket-mode: major mode for Racket source files.
(use-package racket-mode
  :ensure nil
  :defer t
  :mode (("\\.rkt\\'" . racket-mode))
  :config
  (setq racket-repl-buffer-name-function #'racket-repl-buffer-name-project
        racket-show-functions '(racket-show-echo-area))
  :bind (:map racket-mode-map
              ("C-c C-d" . racket-xp-describe)
              ("C-c C-r" . racket-xp-rename)
              ("C-c C-s" . jb-insert-lisp-section)
              ("C-c r t" . racket-tidy-requires)
              ("C-c r i" . racket-add-require-for-identifier)
              ("C-c r f" . jb-racket-fmt)
              ("C-c ."   . xref-find-definitions)
              ("C-c ,"   . xref-go-back)))

;; racket-xp-mode: cross-reference and analysis annotations.
;; Hooks registered above via standalone add-hook calls.
(use-package racket-xp
  :ensure nil
  :defer t)

;;; Typst

;; typst-ts-mode: tree-sitter based major mode for Typst documents.
;; Provides syntax highlighting, indentation, imenu, and raw block
;; highlighting.  LSP provided by tinymist via eglot.
(use-package typst-ts-mode
  :ensure (:host codeberg :repo "meow_king/typst-ts-mode")
  :defer t
  :mode "\\.typ\\'"
  :hook ((typst-ts-mode . eglot-ensure))
  :custom
  (typst-ts-mode-enable-raw-blocks-highlight t)
  :config
  (defun jb-typst-before-save-hooks ()
    "Set up format-on-save for Typst via eglot (tinymist/typstyle)."
    (add-hook 'before-save-hook #'eglot-format-buffer -10 t))
  (add-hook 'typst-ts-mode-hook #'jb-typst-before-save-hooks))

;; typst-preview: live preview of Typst documents via tinymist.
;; Fixed ports allow SSH port forwarding so the preview can be viewed
;; in a local browser while editing remotely in terminal Emacs.
;; Forward the data-plane port: ssh -L 23625:127.0.0.1:23625 remote-host
;; Then open http://localhost:23625 in your local browser.
(use-package typst-preview
  :ensure t
  :custom
  (typst-preview-open-browser-automatically nil)
  :init
  ;; The upstream package hardcodes random ports (127.0.0.1:0) for the
  ;; --host, --data-plane-host, and --control-plane-host flags, and
  ;; tinymist rejects duplicate flags.  This advice rewrites the
  ;; hardcoded values to fixed ports so we can set up SSH port
  ;; forwarding in advance.  Placed in :init so the advice is active
  ;; before typst-preview-start is ever called.
  (defvar jb-typst-preview-data-plane-host "127.0.0.1:23625"
    "Fixed data-plane host:port for typst-preview SSH forwarding.")
  (defvar jb-typst-preview-control-plane-host "127.0.0.1:23626"
    "Fixed control-plane host:port for typst-preview SSH forwarding.")

  (define-advice start-process (:filter-args (args) jb-typst-preview-fixed-ports)
    "Rewrite typst-preview process args to use fixed ports.
Also remove the deprecated --host flag so tinymist does not start a
redundant static file server on a random port."
    (when (string= (car args) "typst-preview-proc")
      (let ((result nil)
            (rest (cddr args)))
        ;; Walk the CLI args, dropping --host and its value, rewriting
        ;; --data-plane-host and --control-plane-host values.
        (while rest
          (cond
           ((string= (car rest) "--host")
            (setq rest (cddr rest)))           ; skip flag + value
           ((string= (car rest) "--data-plane-host")
            (push (pop rest) result)           ; keep flag
            (push jb-typst-preview-data-plane-host result) ; replace value
            (pop rest))                        ; skip original value
           ((string= (car rest) "--control-plane-host")
            (push (pop rest) result)           ; keep flag
            (push jb-typst-preview-control-plane-host result)
            (pop rest))
           (t
            (push (pop rest) result))))
        (setq args (append (list (car args) (cadr args)) (nreverse result)))))
    args))

;;; Org-mode live preview: impatient-mode + simple-httpd.
;; M-x jb-org-preview-start, then http://localhost:8080/imp/live/<buffer>/
;; SSH forwarding: ssh -L 8080:127.0.0.1:8080 remote-host

(use-package simple-httpd
  :ensure t
  :defer t
  :custom
  (httpd-port 8080)
  (httpd-host 'local))

(use-package htmlize
  :ensure t
  :defer t)

(use-package impatient-mode
  :ensure t
  :defer t
  :init
  (defun jb-org-impatient-filter (buffer)
    "Export BUFFER as Org HTML for impatient-mode browser preview."
    (let ((html (with-current-buffer buffer
                  (org-export-as 'html nil nil t))))
      (princ html (current-buffer))))

  (defun jb-org-preview-start ()
    "Start a live HTML preview of the current Org buffer in a browser."
    (interactive)
    (unless (derived-mode-p 'org-mode)
      (user-error "Not an Org buffer"))
    (httpd-start)
    (impatient-mode 1)
    (setq-local impatient-mode-delay 1)
    (imp-set-user-filter #'jb-org-impatient-filter)
    (message "Org preview: http://localhost:%d/imp/live/%s/"
             httpd-port (url-hexify-string (buffer-name))))

  (defun jb-org-preview-stop ()
    "Stop the live HTML preview for the current Org buffer."
    (interactive)
    (impatient-mode -1)
    (message "Org preview stopped.")))

(with-eval-after-load 'org
  (define-key org-mode-map (kbd "C-c C-v h") #'jb-org-preview-start))

;;; ============================================================================
;;; AI agent interfaces
;;; ============================================================================

;; agent-shell: native Emacs buffer to interact with LLM agents via ACP.
;; Dependencies (shell-maker, acp) are pulled automatically from MELPA.
(use-package agent-shell
  :ensure t
  :ensure-system-package
  (claude-agent-acp . "npm install -g @zed-industries/claude-agent-acp")
  :commands (agent-shell
             agent-shell-anthropic-start-agent
             agent-shell-send-region
             agent-shell-send-current-file)
  :bind (("C-c a a" . agent-shell)
         ("C-c a A" . agent-shell-anthropic-start-agent))
  :custom
  (agent-shell-anthropic-authentication
   (agent-shell-anthropic-make-authentication :login t))
  (agent-shell-anthropic-default-model-id "claude-opus-4-6")
  (agent-shell-preferred-agent-config
   (agent-shell-anthropic-make-claude-code-config))
  :config
  (defun my/agent-shell-send-file-fallback (orig-fn &optional prompt-for-file pick-shell)
    "Fall back to `read-file-name' when no project files are available."
    (if (and (or (derived-mode-p 'agent-shell-mode) prompt-for-file)
             (not (agent-shell--project-files)))
        (let* ((file (read-file-name "Send file: "))
               (shell-buffer (when pick-shell
                               (completing-read "Send file to shell: "
                                                (mapcar #'buffer-name
                                                        (or (agent-shell-buffers)
                                                            (user-error "No shells available")))
                                                nil t))))
          (agent-shell-insert :text (agent-shell--get-files-context :files (list file))
                              :shell-buffer shell-buffer))
      (funcall orig-fn prompt-for-file pick-shell)))
  (advice-add 'agent-shell-send-file :around #'my/agent-shell-send-file-fallback))

;;; gptel: LLM client for Emacs — chat, rewrite, and query from any buffer.
;; Uses GitHub Copilot as the backend, providing access to Claude, GPT,
;; Gemini, and other models via your Copilot subscription.
;; First-time setup: M-x gptel-gh-login (authorizes via GitHub device flow).
(use-package gptel
  :ensure t
  :commands (gptel gptel-send gptel-menu gptel-rewrite gptel-gh-login)
  :bind (("C-c g g" . gptel)
         ("C-c g s" . gptel-send)
         ("C-c g m" . gptel-menu)
         ("C-c g w" . gptel-rewrite))
  :config
  (setq gptel-backend (gptel-make-gh-copilot "Copilot")
        gptel-model 'claude-opus-4.6
        gptel-stream t
        gptel-default-mode 'org-mode)

  ;; Auto-scroll the buffer as the LLM streams its response.
  (add-hook 'gptel-post-stream-hook 'gptel-auto-scroll)
  ;; Move cursor to the next prompt position after the response finishes.
  (add-hook 'gptel-post-response-functions 'gptel-end-of-response)
  ;; Org branching: each outline path is a separate conversation fork.
  (setq gptel-org-branching-context t))

;; gptel-agent: agentic tools and sub-agents for gptel.
;; Provides file read/write/edit, web search, Bash, and Emacs
;; introspection tools.  Use M-x gptel-agent for a dedicated session,
;; or include @gptel-agent in any prompt for one-shot agent capabilities.
;; Includes plan vs agent presets: gptel-plan (read-only, planning) and
;; gptel-agent (full read/write agent).  Switch via gptel's menu.
(use-package gptel-agent
  :ensure t
  :after gptel
  :commands (gptel-agent)
  :bind ("C-c g A" . gptel-agent)
  :config
  (gptel-agent-update))

;; md-ts-mode: tree-sitter Markdown mode required by Pilish.
;; Use explicit recipe because Elpaca can fail to resolve `md-ts-mode'
;; from archive metadata (`:source`-only recipe).
(use-package md-ts-mode
  :ensure (:host github :repo "dnouri/md-ts-mode"))

;; markdown-table-wrap: table wrapping helper required by Pilish.
(use-package markdown-table-wrap
  :ensure (:host github :repo "dnouri/markdown-table-wrap"))

;; Pilish: native Emacs frontend for the pi coding agent.
;; Uses the same pi CLI already installed via Home Manager (PNPM global).
(use-package pilish
  :ensure (:host github :repo "dnouri/pilish")
  :after (md-ts-mode markdown-table-wrap)
  :commands (pilish pilish-toggle)
  :bind (("C-c a p" . pilish)
         ("C-c a t" . pilish-toggle))
  :init
  (defalias 'pi 'pilish)
  :custom
  ;; Emacs daemon PATH in systemd may not include PNPM_HOME.  Fall back
  ;; to the canonical pnpm global binary path when plain "pi" is missing.
  (pilish-executable
   (let ((pnpm-pi (expand-file-name "~/.local/share/pnpm/pi")))
     (if (and (not (executable-find "pi"))
              (file-executable-p pnpm-pi))
         (list pnpm-pi)
       '("pi")))))

(with-eval-after-load 'gptel-agent-tools
  (defun gptel-agent--glob (pattern &optional path depth)
    "Find files matching PATTERN using the `tree' command.
Fixed version that includes --matchdirs so directories appear in results."
    (when (string-empty-p pattern)
      (error "Error: pattern must not be empty"))
    (if path
        (unless (and (file-readable-p path) (file-directory-p path))
          (error "Error: path %s is not readable" path))
      (setq path "."))
    (unless (executable-find "tree")
      (error "Error: Executable `tree` not found.  This tool cannot be used"))
    (let ((full-path (expand-file-name path)))
      (with-temp-buffer
        (let* ((args (list "-l" "-f" "-i" "-I" ".git"
                           "--sort=mtime" "--ignore-case"
                           "--prune" "--matchdirs" "-P" pattern full-path))
               (args (if (natnump depth)
                         (nconc args (list "-L" (number-to-string depth)))
                       args))
               (exit-code (apply #'call-process "tree" nil t nil args)))
          (when (/= exit-code 0)
            (goto-char (point-min))
            (insert (format "Glob failed with exit code %d\n.STDOUT:\n\n"
                            exit-code))))
        (when (> (buffer-size) 20000)
          (let* ((temp-dir (expand-file-name "gptel-agent-temp"
                                             (temporary-file-directory)))
                 (temp-file (expand-file-name
                             (format "glob-%s-%s.txt"
                                     (format-time-string "%Y%m%d-%H%M%S")
                                     (random 10000))
                             temp-dir)))
            (unless (file-directory-p temp-dir) (make-directory temp-dir t))
            (write-region nil nil temp-file)
            (let ((max-lines 50)
                  (orig-size (buffer-size))
                  (orig-lines (line-number-at-pos (point-max))))
              (goto-char (point-min))
              (insert (format "Glob results too large (%d chars, %d lines)\
 for context window.\nStored in: %s\n\nFirst %d lines:\n\n"
                              orig-size orig-lines temp-file max-lines))
              (forward-line max-lines)
              (delete-region (point) (point-max))
              (goto-char (point-max))
              (insert (format "\n\n[Use Read tool with file_path=\"%s\" to view full results]"
                              temp-file)))))
        (buffer-string)))))

;;; ============================================================================
;;; Load custom.el
;;; ============================================================================

;; Load custom.el after Elpaca has activated all packages.
(add-hook 'elpaca-after-init-hook
          (lambda () (load custom-file 'noerror 'no-message)))

;;; post-init.el ends here
