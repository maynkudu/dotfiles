# Shared aliases and paths, with optional integrations loaded only when installed.
[[ -o interactive ]] || return
source "${DOTFILES_ROOT:-$HOME/dotfiles}/shell/common.sh"
HISTFILE="$HOME/.zsh_history"
HISTSIZE=100000
SAVEHIST=100000
setopt APPEND_HISTORY SHARE_HISTORY HIST_IGNORE_DUPS HIST_IGNORE_ALL_DUPS HIST_SAVE_NO_DUPS HIST_FIND_NO_DUPS HIST_IGNORE_SPACE EXTENDED_HISTORY AUTO_CD AUTO_PUSHD PUSHD_IGNORE_DUPS AUTO_MENU COMPLETE_IN_WORD INTERACTIVE_COMMENTS NO_BEEP
[[ -r "$HOME/.local/bin/env" ]] && source "$HOME/.local/bin/env"
[[ -r "$HOME/.local/share/swiftly/env.sh" ]] && source "$HOME/.local/share/swiftly/env.sh"
export STARSHIP_CONFIG="$HOME/.config/starship.toml"
export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:---height=40% --layout=reverse}"
fpath=(
  "${DOTFILES_ROOT:-$HOME/dotfiles}/completions/zsh"
  "$HOME/.local/share/dotfiles/zsh/zsh-completions/src"
  $fpath
)
autoload -Uz compinit
compinit
zstyle ':completion:*' menu select
bindkey -e
command -v fnm >/dev/null 2>&1 && eval "$(fnm env --use-on-cd --shell zsh)"
if command -v starship >/dev/null 2>&1 && [[ -t 0 && -t 1 ]]; then
  eval "$(starship init zsh)"
else
  autoload -Uz colors && colors
  PROMPT='%F{cyan}%n%f %F{blue}%~%f %# '
fi
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init zsh --cmd cd)"
command -v direnv >/dev/null 2>&1 && eval "$(direnv hook zsh)"
if command -v fzf >/dev/null 2>&1 && [[ -t 0 && -t 1 ]]; then
  eval "$(fzf --zsh)"
fi
if [[ -t 0 && -t 1 && -r "$HOME/.local/state/caelestia/sequences.txt" ]]; then
  caelestia-colors
fi
if command -v chafa >/dev/null 2>&1 && [[ -t 0 && -t 1 && -r "$HOME/Pantheon/great-shit.png" ]]; then
  chafa --size 60x20 "$HOME/Pantheon/great-shit.png"
fi

alias ls='eza --icons --group-directories-first -1'
alias l='ls'
alias ll='ls -l'
alias la='ls -a'
alias lla='ls -la'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias cp='cp -i'
alias mv='mv -i'
alias rm='rm -i'
alias grep='grep --color=auto'
mkcd() {
  [[ -n "$1" ]] || { print -u2 'usage: mkcd DIRECTORY'; return 2; }
  mkdir -p -- "$1" && cd -- "$1"
}
extract() {
  [[ -f "$1" ]] || { print -u2 'usage: extract ARCHIVE'; return 2; }
  case "$1" in
    *.tar.bz2|*.tbz2) tar -xjf "$1" ;;
    *.tar.gz|*.tgz) tar -xzf "$1" ;;
    *.tar.xz|*.txz) tar -xJf "$1" ;;
    *.tar.zst|*.tzst) tar --zstd -xf "$1" ;;
    *.zip) unzip "$1" ;;
    *.7z) 7z x "$1" ;;
    *.rar) unrar x "$1" ;;
    *) print -u2 "extract: unsupported archive: $1"; return 2 ;;
  esac
}
typeset -gA fish_abbreviations=(
  lg lazygit
  gd 'git diff'
  ga 'git add .'
  gc 'git commit -am'
  gl 'git log'
  gs 'git status'
  gst 'git stash'
  gsp 'git stash pop'
  gp 'git push'
  gpl 'git pull'
  gsw 'git switch'
  gsm 'git switch main'
  gb 'git branch'
  gbd 'git branch -d'
  gco 'git checkout'
  gsh 'git show'
  l ls
  ll 'ls -l'
  la 'ls -a'
  lla 'ls -la'
)
_dotfiles_expand_fish_abbreviation_buffer() {
  local buffer="$1"
  local token replacement prefix
  local -i prefix_end

  # Expand only where a command can start, so `echo l` and commit messages stay as typed.
  if [[ "$buffer" =~ '(^|[;&|])[[:space:]]*([^[:space:];&|]+)$' ]]; then
    token="${match[2]}"
    replacement="${fish_abbreviations[$token]-}"
    if [[ -n "$replacement" ]]; then
      prefix_end=$(( ${#buffer} - ${#token} ))
      if (( prefix_end > 0 )); then
        prefix="${buffer[1,$prefix_end]}"
      else
        prefix=""
      fi
      REPLY="${prefix}${replacement}"
      return 0
    fi
  fi

  REPLY="$buffer"
}
_dotfiles_expand_fish_abbreviation() {
  _dotfiles_expand_fish_abbreviation_buffer "$LBUFFER"
  LBUFFER="$REPLY"
  zle self-insert
}
_dotfiles_accept_fish_abbreviation() {
  _dotfiles_expand_fish_abbreviation_buffer "$LBUFFER"
  LBUFFER="$REPLY"
  zle .accept-line
}
zle -N _dotfiles_expand_fish_abbreviation
zle -N _dotfiles_accept_fish_abbreviation
bindkey ' ' _dotfiles_expand_fish_abbreviation
bindkey '^M' _dotfiles_accept_fish_abbreviation
source "${DOTFILES_ROOT:-$HOME/dotfiles}/shell/extras.zsh"
# fzf-tab must load before the two plugins that wrap widgets.
for plugin in fzf-tab zsh-autosuggestions zsh-syntax-highlighting; do
  plugin_path="$HOME/.local/share/dotfiles/zsh/$plugin/$plugin.zsh"
  [[ -r "$plugin_path" ]] && source "$plugin_path"
done
unset plugin plugin_path
if (( $+widgets[autosuggest-accept] )); then
  bindkey '^@' autosuggest-accept
  # Enter runs a custom widget here, so tell the plugin to erase the suggestion first.
  ZSH_AUTOSUGGEST_CLEAR_WIDGETS+=(_dotfiles_accept_fish_abbreviation)
fi
# Untracked, machine-specific configuration and secrets belong here.
[[ -r "$HOME/.zshrc.local" ]] && source "$HOME/.zshrc.local"
true
