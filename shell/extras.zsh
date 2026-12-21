# Zsh key bindings, fuzzy pickers and small commands. Sourced by zshrc after
# compinit and fzf, and before the plugins that wrap line-editor widgets.
# Run `zhelp` for the list. Keep that list in sync when changing this file.

# --- Completion ---------------------------------------------------------------
# Match case-insensitively, then across separators: `d-w` completes `dev-web`.
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}' 'r:|[._-]=* r:|=*'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/completion"
zstyle ':completion:*' squeeze-slashes true
zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':completion:*:git-checkout:*' sort false
zstyle ':completion:*:git-switch:*' sort false
zstyle ':completion:*:*:*:*:processes' command 'ps -u $USER -o pid,%cpu,%mem,comm -w'

# --- Previews -----------------------------------------------------------------
# bat's ansi theme uses the terminal's own colors, so previews follow Caelestia.
_dotfiles_preview_dir='eza -1 --color=always --icons --group-directories-first'
_dotfiles_preview_file='bat --color=always --theme=ansi --style=plain --line-range=:200'
_dotfiles_preview="if [[ -d {} ]]; then $_dotfiles_preview_dir {}; else $_dotfiles_preview_file {}; fi"

if (( $+commands[fd] )); then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
  export FZF_CTRL_T_COMMAND='fd --hidden --exclude .git'
  export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'
fi
if (( $+commands[bat] && $+commands[eza] )); then
  export FZF_CTRL_T_OPTS="--height=70% --preview '$_dotfiles_preview'"
  export FZF_ALT_C_OPTS="--height=70% --preview '$_dotfiles_preview_dir {}'"
  # fzf-tab: previews while completing paths.
  zstyle ':completion:*' menu no
  zstyle ':fzf-tab:*' switch-group '<' '>'
  zstyle ':fzf-tab:complete:(cd|__zoxide_z|ls|eza):*' fzf-preview "$_dotfiles_preview_dir \$realpath"
  zstyle ':fzf-tab:complete:(bat|cat|nvim|vim|zeditor|cp|mv|rm):*' fzf-preview \
    "if [[ -d \$realpath ]]; then $_dotfiles_preview_dir \$realpath; else $_dotfiles_preview_file \$realpath; fi"
fi

# --- Keys ---------------------------------------------------------------------
# Up/Down search history for lines starting with what is already typed.
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search edit-command-line
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
zle -N edit-command-line
for key in '^[[A' '^[OA'; do bindkey "$key" up-line-or-beginning-search; done
for key in '^[[B' '^[OB'; do bindkey "$key" down-line-or-beginning-search; done
unset key
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^[[H' beginning-of-line
bindkey '^[[F' end-of-line
bindkey '^[[3~' delete-char
bindkey '^[[3;5~' kill-word
bindkey '^H' backward-kill-word
bindkey '^X^E' edit-command-line
# Word movement and deletion stop at / . - and = instead of taking whole paths.
WORDCHARS='*?_[]~&;!#$%^(){}<>'

# Esc Esc: add or remove sudo. On an empty line, use the previous command.
_dotfiles_toggle_sudo() {
  [[ -n "$BUFFER" ]] || BUFFER="$(fc -ln -1)"
  if [[ "$BUFFER" == 'sudo '* ]]; then BUFFER="${BUFFER#sudo }"; else BUFFER="sudo $BUFFER"; fi
  CURSOR=${#BUFFER}
}
zle -N _dotfiles_toggle_sudo
bindkey '^[^[' _dotfiles_toggle_sudo

# Ctrl+Z: bring the last suspended program back.
_dotfiles_resume_job() {
  (( ${#jobstates} )) || return 0
  zle push-input
  BUFFER=' fg'
  zle .accept-line
}
zle -N _dotfiles_resume_job
bindkey '^Z' _dotfiles_resume_job

# --- Pickers ------------------------------------------------------------------
# ff [text]: pick a file and open it in $EDITOR.
ff() {
  local file
  file="$(fzf --height=70% --query "$*" --preview "$_dotfiles_preview_file {}")" || return 0
  ${=EDITOR:-vi} -- "$file"
}

# fif TEXT: search inside files, then open the match at its line.
fif() {
  [[ -n "$1" ]] || { print -u2 'usage: fif TEXT'; return 2; }
  local hit
  hit="$(rg --line-number --no-heading --color=always --smart-case -- "$*" |
    fzf --ansi --height=70% --delimiter=: \
      --preview 'bat --color=always --theme=ansi --style=numbers --highlight-line {2} {1}' \
      --preview-window '+{2}/2')" || return 0
  local file="${hit%%:*}" rest="${hit#*:}"
  ${=EDITOR:-vi} "+${rest%%:*}" -- "$file"
}

# fbr: pick a branch, newest first, and switch to it.
fbr() {
  git rev-parse --git-dir >/dev/null || return
  local ref
  ref="$(git for-each-ref --sort=-committerdate --format='%(refname)' refs/heads refs/remotes |
    command grep -v '/HEAD$' | sed 's#^refs/heads/##; s#^refs/##' |
    fzf --height=70% --preview 'git log --oneline --color=always -20 {}')" || return 0
  if [[ "$ref" == remotes/* ]]; then
    local remote_branch="${ref#remotes/}"
    local name="${remote_branch#*/}"
    if git show-ref --verify --quiet "refs/heads/$name"; then
      git switch "$name"
    else
      git switch --track "$remote_branch"
    fi
  else
    git switch "$ref"
  fi
}

# flog: browse commits with their diffs. Enter prints the chosen hash.
flog() {
  git rev-parse --git-dir >/dev/null || return
  git log --color=always --format='%C(auto)%h %s %C(dim)%cr, %an' "$@" |
    fzf --ansi --no-sort --height=90% --accept-nth=1 \
      --preview 'git show --color=always --stat --patch {1}' || return 0
}

# fkill [SIGNAL]: pick your own processes (Tab marks several) and stop them.
fkill() {
  local picked
  picked="$(ps -u "$USER" -o pid,%cpu,%mem,args --sort=-%cpu |
    fzf --multi --header-lines=1 --height=70% --accept-nth=1)" || return 0
  kill -"${1:-TERM}" ${(f)picked}
}

# pkgs [text]: search repositories, preview, and install the marked packages.
if (( $+commands[paru] )); then
  pkgs() {
    local picked
    picked="$(pacman -Slq | fzf --multi --height=80% --query "$*" --preview 'pacman -Si {}')" || return 0
    paru -S -- ${(f)picked}
  }
  # pkgrm [text]: pick explicitly installed packages and remove them.
  pkgrm() {
    local picked
    picked="$(pacman -Qqe | fzf --multi --height=80% --query "$*" --preview 'pacman -Qi {}')" || return 0
    paru -Rns -- ${(f)picked}
  }
fi

# --- Small commands -----------------------------------------------------------
# up [N]: go up N directories.
up() {
  [[ "${1:-1}" == <1-> ]] || { print -u2 'usage: up [N]'; return 2; }
  local target
  repeat "${1:-1}" target+=../
  builtin cd -- "$target"
}

# tmp: make an empty temporary directory and enter it.
tmp() { cd -- "$(mktemp -d)"; }

# bak FILE: copy a file or directory beside itself with a timestamp.
bak() {
  [[ -e "$1" ]] || { print -u2 'usage: bak PATH'; return 2; }
  command cp -a -- "${1%/}" "${1%/}.$(date +%Y%m%d-%H%M%S).bak"
}

# ports [PORT]: show listening TCP ports and the programs using them.
ports() { ss -Htlnp ${1:+"sport = :$1"} | awk '{ print $4 "\t" $6 }' | sort -u | column -t -s $'\t'; }

# copy / clip: `command | copy`, `clip` to print. copypath: current directory.
if (( $+commands[wl-copy] )); then
  alias copy='wl-copy'
  alias clip='wl-paste --no-newline'
  copypath() { print -rn -- "${${1:-.}:a}" | wl-copy; }
fi

# Recoverable delete. `rm` keeps its normal meaning.
(( $+commands[trash-put] )) && alias del='trash-put'
alias lg='lazygit'
alias path='print -l $path'
alias reload='exec zsh'

# Type just a filename to open it, e.g. `notes.md`.
alias -s {md,txt,json,toml,yaml,yml,conf,log}='${EDITOR:-vi}'
# Use anywhere in a line: `git log G fix`, `cat file C`.
alias -g G='| rg' C='| wl-copy' L='| less' H='| head' F='| fzf'

zhelp() {
  cat <<'HELP'
Keys
  Tab            fuzzy completion with previews (< and > switch groups)
  Ctrl+Space     accept the grey suggestion
  Up / Down      history lines starting with what you typed
  Ctrl+R         search all history
  Ctrl+T         insert a file path
  Alt+C          jump to a folder below this one
  Esc Esc        add or remove sudo
  Ctrl+Z         return to the suspended program
  Ctrl+X Ctrl+E  edit the command in your editor
  Ctrl+arrows    move by word

Find and pick
  ff [text]      open a file          fif TEXT       search inside files
  fbr            switch git branch    flog           browse commits
  fkill          stop processes       cdi            pick a visited folder
  pkgs [text]    install packages     pkgrm [text]   remove packages

Small commands
  up [N]         go up N folders      mkcd DIR       create and enter
  tmp            new temp folder      bak PATH       timestamped copy
  ports [PORT]   listening ports      extract FILE   unpack any archive
  del PATH       move to trash        copypath       copy this folder's path
  cmd | copy     copy output          clip           print the clipboard
  reload         restart zsh          path           list PATH entries
  updateall      update everything    updateall -c   only list updates
  kudu           SSH servers, keys    kudu -l        list servers
  codex-check    test Codex models    codex-check -a print every result
  t3-recovery    T3 chat recovery     t3-recovery status

At the end of a command
  G text  filter    C  copy    L  pager    H  first lines    F  fuzzy filter
HELP
}
