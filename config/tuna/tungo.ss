#!tuna
;;; Location history
;; The key file is on this machine only, never in this repository.
(use-plugin dawarich
  (local "~/Code/workbench-tuna/worktrees/plugins__dawarich/plugins/dawarich")
  (config
    (options:set! dawarich:address "https://dawarich.tungo.org"
                  dawarich:key '(file "~/.config/tuna/dawarich-key"))))

;;; Health data from the phone
(use-plugin health
  (local "~/Code/workbench-tuna/worktrees/plugins__health-trial/plugins/health")
  (config
    (options:set! health/receiver:public-address "https://tungo.tail464f6f.ts.net:8498")))
(use-plugin health-life-dashboard
  (local "~/Code/workbench-tuna/worktrees/plugins__health-trial/plugins/health-life-dashboard"))
