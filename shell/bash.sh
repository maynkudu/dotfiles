[[ $- == *i* ]] || return
source "${DOTFILES_ROOT:-$HOME/dotfiles}/shell/common.sh"
HISTSIZE=50000
HISTFILESIZE=100000
HISTCONTROL=ignoreboth
shopt -s histappend
HISTIGNORE='&:ls:ll:la:pwd:exit:clear'
command -v fnm >/dev/null 2>&1 && eval "$(fnm env --use-on-cd --shell bash)"
if command -v starship >/dev/null 2>&1 && [[ -t 0 && -t 1 ]]; then
  eval "$(starship init bash)"
fi
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"
if command -v fzf >/dev/null 2>&1; then
  eval "$(fzf --bash)"
fi
[[ -r "${DOTFILES_ROOT:-$HOME/dotfiles}/completions/bash/git-user" ]] && source "${DOTFILES_ROOT:-$HOME/dotfiles}/completions/bash/git-user"
if command -v chafa >/dev/null 2>&1 && [[ -t 0 && -t 1 && -r "$HOME/Pantheon/great-shit.png" ]]; then
  chafa --size 60x20 "$HOME/Pantheon/great-shit.png"
fi
[[ -r "$HOME/.bashrc.local" ]] && source "$HOME/.bashrc.local"
true
