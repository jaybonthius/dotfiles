#!chai
(source chai (git "https://github.com/tunaverse/chai") (commit "ae8ae665577ceed5483f90255f671ca621fd3b87"))
(source kernel (git "https://github.com/tunaverse/kernel") (commit "f4121ccdeff88f7a8c58a01ef0374930a58ac7a7"))

(import (options))

(use-plugin sessions)
(use-plugin models)
(use-plugin anthropic)
(use-plugin openai)
(use-plugin chatgpt)
(use-plugin tools)
(use-plugin agent-loop)
(use-plugin bash)
(use-plugin files)
(use-plugin search)
(use-plugin context-files)
(use-plugin skills)
(use-plugin web)
(use-plugin ask)
(use-plugin compaction)
(use-plugin subagents)
(use-plugin server)

(options:set! models:model "anthropic/claude-haiku-5-5")
;; An API key, so what these models do is paid by use.
(options:set! anthropic:key '(command "sed -n 's/^ANTHROPIC_API_KEY=//p' ~/Code/workbench-tuna/.env"))
(options:set! skills:folders '("~/.pi/agent/skills" ".pi/skills"))
