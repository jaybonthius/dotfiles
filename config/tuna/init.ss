#!tuna
(source plugins (git "https://github.com/tunaverse/plugins") (commit "8b7a1ca34946bd84e6ed6a63049fb995099b4936"))
(source kernel (git "https://github.com/tunaverse/kernel") (commit "f4121ccdeff88f7a8c58a01ef0374930a58ac7a7"))
(import (tuna) (hooks) (options) (tables) (only (host) host-name))

;;; Core
(use-plugin jobs)
(use-plugin document)
(use-plugin commands)
(use-plugin buffers)
(use-plugin web
  (config
    (options:set! web:port 9450)
    (when (string=? (host-name) "tungo")
      (options:set! web:hosts '("tuna.tungo.org" "tuna-authelia.tungo.org")
                    web:listen-also "172.17.0.1"
                    web:proxy-secret-file "/home/jay/.config/tuna/proxy-secret"))
    (tables:set! web:stylesheets 'user "user.css")))
(use-plugin keys)
(use-plugin ending
  (config
    (options:set! ending:confirm-exit? #t)))
(use-plugin faces)
(use-plugin views
  (config
    (options:set! views:wrap-lines #f)
    (options:set! views:page-scroll-to-ends #t)
    (options:set! views:page-scroll-keeps-row #t)))
(use-plugin modes)
(use-plugin processes)
(use-plugin files
  (config
    (options:set! files:recent-limit 300)
    (options:set! files:buffer-name-style
      (lambda (base folders)
        (fold-left (lambda (name folder) (string-append name " — " folder)) base (reverse folders))))
    (options:set! files:delete-by-moving-to-trash? #t)
    (options:set! files:require-final-newline #t)))

;;; Display
(use-plugin design-tokens)
(use-plugin inter)
(use-plugin jetbrains-mono)
(use-plugin icons)
(use-plugin codicons)
(use-plugin material-icons)
;; (use-plugin modus) 
(use-plugin ui)
(use-plugin layout
  (config
    (options:set! layout:page-title (lambda (name) (string-append name " – Tuna")))))
(use-plugin layout-split)
(use-plugin layout-tabs)
(use-plugin layout-float)
(use-plugin echo-area
  (config
    (options:set! echo-area:echo-keystrokes 0.125)))
(use-plugin status-bar)
(use-plugin connection
  (config
    (tables:set! status-bar:segments connection:status (status-bar:right 30))))
(use-plugin mode-icons)
(use-plugin title-bar)
(use-plugin key-bar
  (config
    (tables:set! status-bar:segments key-bar:toggle (status-bar:right 40))))
(use-plugin status-line
  (config
    (tables:remove! status-line:segments status-line:minor-modes)))
(use-plugin repeat)
(use-plugin transient)
(use-plugin browse-url)

;;; Editing
(use-plugin kill-ring
  (config
    (options:set! kill-ring:skip-duplicates #t)))
(use-plugin undo
  (config
    (keys:bind! keys:global "C-z" undo:undo)
    (keys:bind! keys:global "C-Z" undo:redo)))
(use-plugin undo-log)
(use-plugin syntax)
(use-plugin indentation)
(use-plugin jump-history)
(use-plugin editing
  (config
    (options:set! editing:delete-selection #t)
    (options:set! editing:tab-always-indent 'complete)
    (options:set! editing:tab-first-completion 'word-or-paren-or-punct)
    (commands:define-command (insert-space [n (commands:prefix-number)])
      "Inserts N spaces at each cursor."
      (editing:self-insert n #\space))
    (keys:bind! keys:global "S-SPC" insert-space)))
(use-plugin comment-syntax)
(use-plugin comment)
(use-plugin sexp)
(use-plugin clipboard)
(use-plugin scratch)
(use-plugin command-line)

;;; Completion
(use-plugin minibuffer
  (config
    (options:set! minibuffer:history-length 300)
    (options:set! ask:yes-or-no-reader minibuffer:ask-y-or-n)))
(use-plugin completion
  (config
    (options:set! completion:styles (list completion:any-order))))
(use-plugin completion-list
  (config
    (options:set! completion-list:fixed-height? #t)
    (options:set! completion-list:lines 15)))
(use-plugin completion-popup)
(use-plugin completion-popup-docs)
(use-plugin completion-annotations)
(use-plugin file-picker
  (config
    (hooks:add! completion:find-region file-picker:file-name-region 20)
    (options:set! file-picker:preview-delay 0.4)
    (keys:bind! keys:global "C-x C-r" file-picker:find-recent-file)))
(use-plugin buffer-picker)
(use-plugin command-picker)
(use-plugin dabbrev
  (config
    (hooks:add! completion:find-region dabbrev:word-region 30)))
(use-plugin actions)

;;; Search
(use-plugin isearch)
(use-plugin replace)
(use-plugin occur)
(use-plugin line-picker)
(use-plugin grep
  (config
    (options:set! grep:preview-delay 0.4)))

;;; Navigation
(use-plugin recent-views
  (config
    (keys:bind! keys:global "s-o" recent-views:select-recent-view)))
(use-plugin flash
  (config
    (options:set! flash:rainbow #t)
    (keys:bind! keys:global "C-c ;" flash:jump)))
(use-plugin outline
  (config
    (options:set! outline:idle-delay 1)))
(use-plugin outline-picker)
(use-plugin outline-list
  (config
    (options:set! outline-list:follow? #t)
    (keys:bind! keys:global "C-c o s" outline-list:show)))
(use-plugin layout-tree
  (config
    (buffers:with-buffer (layout-tree:buffer "Windows")
      (options:set-local! layout-tree:root layout-tree:windows))
    (keys:bind! keys:global "C-c o l" layout-tree:show)))
(use-plugin file-tree)
(use-plugin syntax-tree-panel
  (config
    (keys:bind! keys:global "C-c o t" syntax-tree-panel:show)))
(use-plugin breadcrumb
  (config
    (tables:set! status-line:segments breadcrumb:path (status-line:left 40))))

;;; Files
(use-plugin auto-mode)
(use-plugin auto-revert
  (config
    (options:set! auto-revert:non-file-buffers? #t)
    (options:set! auto-revert:interval 3)))
(use-plugin save-place)
(use-plugin persist-text-scale)
(use-plugin editorconfig)
(use-plugin file-icons)
(use-plugin file-operations
  (config
    (options:set! file-operations:deletion-confirmer ask:y-or-n?)
    (options:set! file-operations:target-in-other-view? #t)
    (options:set! file-operations:recursive-copies (file-operations:recursion always))
    (options:set! file-operations:create-destination-folders (file-operations:folder-creation ask))))
(use-plugin dired
  (config
    (options:set! dired:refresh-when-revisited? #t)
    (options:set! dired:free-space? #f)))
(use-plugin remote)
(use-plugin denote
  (config
    (options:set! denote/notes:folders '("~/org/notes/"))
    (keys:bind! keys:global "C-c n" denote:keymap)))

;;; Processes
(use-plugin ansi-colors)
(use-plugin runs
  (config
    (options:set! runs:follow-output? #t
                  runs:always-stop? #t)
    (tables:set! status-bar:segments runs:going (status-bar:right 10))))
(use-plugin shell-commands
  (config
    (override-set! shell-commands:save-buffers
      (lambda () (for-each files:save-buffer (filter buffers:modified? (files:buffers)))))))
(use-plugin terminal
  (config
    (keys:bind! keys:global "C-x m" terminal:open)))
(use-plugin project-commands
  (config
    (keys:bind! project-commands:keymap "s" terminal:open-in-project)
    (options:set! project-commands:file-sources (list project-commands:buffers project-commands:files))
    (options:set! buffer-picker:sources
      (list buffer-picker:buffers buffer-picker:excluded-buffers buffer-picker:modified-buffers
            file-picker:recent-files
            project-commands:current-project-buffers project-commands:current-project-recent-files))))
(use-plugin server)
(use-plugin proced)
(use-plugin top)

;;; Programming
(use-plugin prog)
(use-plugin text)
(use-plugin treesit
  (config
    (options:set! treesit:excluded-captures '())))
(use-plugin show-paren)
(use-plugin electric-pair)
(use-plugin strict-balance)
(use-plugin rainbow-delimiters
  (config
    (options:set! rainbow-delimiters:outermost-only-face-count 1)))

;;; Code tools
;; Before the languages, whose configs start lsp in their mode hooks.
(use-plugin docs-at-point)
(use-plugin docs-at-point-display
  (config
    (options:set! docs-at-point-display:echo-lines 1)
    (keys:bind! keys:global "C-c d" docs-at-point-display:show-docs)
    (tables:set! layout:display-rules
      (lambda (b) (string=? (buffers:name b) "*Docs*"))
      layout-split:display-below)))
(use-plugin diagnostics
  (config
    (options:set! diagnostics:wrap-around? #f)
    (keys:bind! prog:keymap "M-n" diagnostics:next)
    (keys:bind! prog:keymap "M-p" diagnostics:previous)))
(use-plugin diagnostics-list
  (config
    (keys:bind! keys:global "C-c l b" diagnostics-list:show-buffer-diagnostics)
    (keys:bind! keys:global "C-c l e" diagnostics-list:show-project-diagnostics)))
(use-plugin diagnostic-picker)
(use-plugin xref
  (config
    (keys:bind! keys:global "C-c ." xref:find-definitions)
    (keys:bind! keys:global "C-c ," jump-history:go-back)
    (keys:bind! keys:global "C-c s x" xref:find-references)
    (keys:bind! keys:global "C-c l d" xref:find-definitions)
    (keys:bind! keys:global "C-c l r" xref:find-references)))
(use-plugin xref-picker
  (config
    (options:set! xref-picker:preview-delay 0.4)
    (keys:bind! keys:global "C-c l s" xref-picker:find-apropos)))
(use-plugin lsp
  (config
    (tables:set! lsp:servers lsp:basedpyright
      (lsp:server '("basedpyright-langserver" "--stdio")
        (configuration '(("basedpyright" ("analysis" ("typeCheckingMode" . "basic")))))))
    (tables:set! lsp:servers lsp:ruff
      (lsp:server '("ruff" "server")
        (ignored-capabilities (lsp:capabilities hover))))
    (tables:set! lsp:language-servers "python" (list lsp:basedpyright lsp:ruff))
    (keys:bind! keys:global "C-c l a" lsp:code-actions)
    (keys:bind! keys:global "C-c l f" lsp:format-buffer)
    (keys:bind! keys:global "C-c l i" lsp:find-implementation)
    (keys:bind! keys:global "C-c l R" lsp:rename)
    (keys:bind! keys:global "C-c l t" lsp:find-type-definition)))
(use-plugin stardust)

;;; Languages
(use-plugin languages)
(use-plugin treesit-install)
(use-plugin c
  (config
    (hooks:add! c:mode-hook lsp:ensure)))
(use-plugin clojure
  (config
    (hooks:add! clojure:mode-hook lsp:ensure)))
(use-plugin cpp
  (config
    (hooks:add! cpp:mode-hook lsp:ensure)))
(use-plugin css
  (config
    (hooks:add! css:mode-hook lsp:ensure)))
(use-plugin d2)
(use-plugin diff-mode)
(use-plugin dingo
  (config
    (tables:set! dingo:languages "guide/page" #\◊)))
(use-plugin djot)
(use-plugin dockerfile
  (config
    (hooks:add! dockerfile:mode-hook lsp:ensure)))
(use-plugin dotenv)
(use-plugin dust
  (config
    (languages:define-grammar dust
      (file "/home/jay/Code/stardust/stardust-alpha-261216022135/editors/emacs/grammars/libtree-sitter-dust.so"))
    (languages:define-language "dust" (grammar dust))
    (hooks:add! dust:mode-hook
      (lambda () (options:set-local! strict-balance:mode #t)))
    (hooks:add! dust:mode-hook
      (lambda () (options:set-local! rainbow-delimiters:mode #t)))))
(use-plugin ion
  (config
    (hooks:add! ion:mode-hook lsp:ensure)
    (hooks:add! ion:mode-hook
      (lambda () (options:set-local! strict-balance:mode #t electric-pair:mode #t)))))
(use-plugin emacs-lisp)
(use-plugin fish
  (config
    (hooks:add! fish:mode-hook lsp:ensure)))
(use-plugin gitattributes)
(use-plugin gitignore)
(use-plugin go
  (config
    (hooks:add! go:mode-hook lsp:ensure)
    (hooks:add! go:mod-mode-hook lsp:ensure)
    (hooks:add! go:work-mode-hook lsp:ensure)))
(use-plugin hcl
  (config
    (hooks:add! hcl:terraform-mode-hook lsp:ensure)))
(use-plugin html
  (config
    (hooks:add! html:mode-hook lsp:ensure)))
(use-plugin ini)
(use-plugin javascript
  (config
    (hooks:add! javascript:mode-hook lsp:ensure)))
(use-plugin json-language
  (config
    (hooks:add! json-language:mode-hook lsp:ensure)))
(use-plugin kdl)
(use-plugin lua
  (config
    (hooks:add! lua:mode-hook lsp:ensure)))
(use-plugin makefile)
(use-plugin rich-text)
(use-plugin markdown
  (config
    (hooks:add! markdown:mode-hook lsp:ensure)
    (options:set! markdown:indent-on-enter 'indent-and-new-item)
    (options:set! markdown:delete-markup-backward #t)))
(use-plugin markdown-completion)
(use-plugin nix
  (config
    (tables:set! lsp:language-servers "nix" (list lsp:nixd))
    (hooks:add! nix:mode-hook lsp:ensure)))
(use-plugin org)
(use-plugin python
  (config
    (hooks:add! python:mode-hook
      (lambda ()
        (hooks:add-local! files:before-save lsp:format-buffer)
        (lsp:ensure)))))
(use-plugin racket
  (config
    (hooks:add! racket:mode-hook lsp:ensure)))
(use-plugin ron
  (config
    (languages:define-grammar ron
      (file "/home/jay/Code/stardust/stardust-alpha-261216022135/editors/emacs/grammars/libtree-sitter-ron.so"))
    (languages:define-language "ron" (grammar ron))
    (hooks:add! ron:mode-hook
      (lambda () (options:set-local! strict-balance:mode #t)))
    (hooks:add! ron:mode-hook
      (lambda () (options:set-local! rainbow-delimiters:mode #t)))))
(use-plugin rust
  (config
    (hooks:add! rust:mode-hook lsp:ensure)))
(use-plugin scribble
  (config
    (hooks:add! scribble:mode-hook lsp:ensure)))
(use-plugin sh-script
  (config
    (hooks:add! sh-script:mode-hook lsp:ensure)))
(use-plugin sql)
(use-plugin ssh-config)
(use-plugin swift
  (config
    (hooks:add! swift:mode-hook lsp:ensure)))
(use-plugin templ
  (config
    (hooks:add! templ:mode-hook lsp:ensure)))
(use-plugin toml
  (config
    (hooks:add! toml:mode-hook lsp:ensure)))
(use-plugin typescript
  (config
    (hooks:add! typescript:mode-hook lsp:ensure)))
(use-plugin typst
  (config
    (hooks:add! typst:mode-hook lsp:ensure)))
(use-plugin xml)
(use-plugin yaml
  (config
    (hooks:add! yaml:mode-hook lsp:ensure)))
(use-plugin zig
  (config
    (hooks:add! zig:mode-hook lsp:ensure)))

;;; Scheme
(use-plugin chez-scheme
  (config
    (hooks:add! chez-scheme:mode-hook
      (lambda () (options:set-local! rainbow-delimiters:mode #t)))
    (hooks:add! chez-scheme:mode-hook lsp:ensure)
    (hooks:add! chez-scheme:mode-hook
      (lambda () (options:set-local! strict-balance:mode #t)))))
(use-plugin chez-scheme-completion)
(use-plugin eval
  (config
    (options:set! eval:print-length #f)
    (options:set! eval:print-level #f)))
(use-plugin profiler-commands)
(use-plugin profiler-report)

;;; Help
(use-plugin lossage)
(use-plugin help
  (config
    (options:set! help:select-view? #t)))
(use-plugin which-key
  (config
    (options:set! which-key:delay 0.5)))
(use-plugin exit-errors)
(use-plugin plugin-commands)

;;; Git
(use-plugin git-status
  (config
    (tables:set! layout:display-rules git-status:buffer? layout:display-zoomed)))
(use-plugin git-commit)
(use-plugin git-changes)
;; After every plugin with a panel in it, so the panels are listed here in their order.
(use-plugin sidebar
  (config
    (sidebar:add! "Explorer" 'files file-tree:buffer (sidebar:collapsed outline-list:buffer))
    (sidebar:add! "Source Control" 'source-control (list git-changes:message git-changes:buffer) (sidebar:collapsed git-changes:graph))
    (sidebar:add! "Windows" 'layout (lambda () (layout-tree:buffer "Windows")))
    (sidebar:add! "Syntax tree" 'list-tree syntax-tree-panel:buffer)
    (keys:bind! keys:global "C-c w s" sidebar:toggle)
    (keys:bind! keys:global "M-0" sidebar:focus)))
(use-plugin git-diff)
(use-plugin git-file)
(use-plugin diff-gutter)
(use-plugin conflicts)
(use-plugin git-remotes)
(use-plugin git-blame)
(use-plugin git-dired)
(use-plugin git-file-tree)
(use-plugin git-sequence)
(use-plugin git-stash)
(use-plugin git-tags)
(use-plugin git-notes)
(use-plugin git-patches)
(use-plugin git-links)
(use-plugin git-worktrees)
(use-plugin git-submodules)
(use-plugin git-bisect)
(use-plugin git-subtree)
(use-plugin git-sparse-checkout)
(use-plugin git-ignore)
(use-plugin git-clone)
(use-plugin difftastic)

;;; Mail
(use-plugin mail
  (config
    (sidebar:add! "Mail" 'mail mail/folders:buffer)
    ;; Turning to a mail buffer from another opens the panel.
    (hooks:add! mail:entered mail:show-folders)))

;;; Databases
(use-plugin database
  (config
    (sidebar:add! "Databases" 'database database/tree:buffer)))

;;; Calendar
(use-plugin calendar
  (config
    ;; M-x calendar:accounts adds an account.
    (sidebar:add! "Calendar" 'calendar calendar/panel:buffer)))

;;; Workouts
(use-plugin map)
(use-plugin activities
  (config
    (options:set! activities/text:units 'imperial)))
(use-plugin activities-fit)
(use-plugin activities-gpx)
(use-plugin activities-tcx)

;;; Only on tungo
;; A use-plugin line cannot stand inside another form, but a loaded file may hold one.
(when (string=? (host-name) "tungo")
  (load (string-append (getenv "HOME") "/dotfiles/config/tuna/tungo.ss")))

;;; One day in one list
(use-plugin life (local "~/Code/workbench-tuna/worktrees/plugins__life/plugins/life"))
(use-plugin life-calendar (local "~/Code/workbench-tuna/worktrees/plugins__life/plugins/life-calendar"))
(use-plugin life-activities (local "~/Code/workbench-tuna/worktrees/plugins__life/plugins/life-activities"))
(use-plugin life-denote (local "~/Code/workbench-tuna/worktrees/plugins__life/plugins/life-denote"))

;;; Chats
(use-plugin chat
  (config
    (keys:bind! keys:global "C-c a t" chat:toggle)
    (keys:bind! keys:global "C-c a r" chat:add-region)))
(use-plugin pi
  (config
    (options:set! pi/client:command '("pi" "--approve"))
    (keys:bind! keys:global "C-c a p" pi:open)))
(use-plugin chai
  (config
    ;; The service's PATH has no ~/.local/bin.
    (options:set! chai/client:command (list (string-append (getenv "HOME") "/.local/bin/chai")))
    (keys:bind! keys:global "C-c a c" chai:open)))
(use-plugin acp
  (config
    (keys:bind! keys:global "C-c a a" acp:open)
    (keys:bind! keys:global "C-c a A" acp:start)))
(use-plugin agents
  (config
    (keys:bind! keys:global "C-c a d" agents:next)))
(use-plugin terminal-agents)
(use-plugin agent-picker
  (config
    (keys:bind! keys:global "C-c a s" agent-picker:switch-to-agent)))
(use-plugin agent-list
  (config
    (sidebar:add! "Agents" 'robot agent-list:buffer)
    (tables:set! status-bar:segments agent-list:attention (status-bar:right 20))))

;;; Voice
(use-plugin voice
  (config
    (options:set! voice:model "~/.cache/chez-parakeet/models/nemotron-3.5-asr-streaming-0.6b-q8_0.gguf")))
(use-plugin voice-dictation
  (config
    (keys:bind! keys:global "C-c v" voice-dictation:dictate)))

;;; Local modules
(import (mixed-buffer))
