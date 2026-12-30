#!tuna
;;; Location history
;; The key file is on this machine only, never in this repository.
(use-plugin dawarich
  (local "~/Code/workbench-tuna/worktrees/plugins__dawarich/plugins/dawarich")
  (config
    (options:set! dawarich:address "https://dawarich.tungo.org"
                  dawarich:key '(file "~/.config/tuna/dawarich-key"))))
