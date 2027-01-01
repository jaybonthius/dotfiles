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
  (config
    ;; Caddy runs in a container, which cannot reach 127.0.0.1, and its own
    ;; network's address may not be up yet when Tuna starts.
    (options:set! health/receiver:address "0.0.0.0"
                  health/receiver:public-address "https://health.tungo.org"
                  health:units 'imperial)))
(use-plugin health-life-dashboard)
