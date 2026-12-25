PS1="\[\e[1;33m\][ \t ][ \u@\H ][ \w ]\n>$\[\e[0m\]"

export PATH="$PATH:$HOME/bin"

alias dobjdump='objdump -D -C --disassembler-color=terminal -Mintel'
alias gdb='gdb --quiet'
alias cmb='cmake --build build --parallel $(nproc)'
alias cmc='cmake --build build --target clean'

alias ls='ls --color=auto'
alias ll='ls -lh'

alias gs='git status'
alias gl='git log --oneline'

alias diff='diff --color=auto'

alias ssh='TERM=xterm-256color ssh'

alias codex='HTTP_PROXY=http://127.0.0.1:2080 HTTPS_PROXY=http://127.0.0.1:2080 ALL_PROXY=http://127.0.0.1:2080 NO_PROXY=localhost,127.0.0.1,::1 codex'
alias codex-full='codex --sandbox danger-full-access --ask-for-approval on-request'
