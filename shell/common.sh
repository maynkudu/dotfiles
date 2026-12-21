# Compatible with Bash and Zsh. Keep standard commands available under their names.
for dotfiles_bin in \
  "$HOME/.local/bin" \
  "$HOME/.bun/bin" \
  "$HOME/.cargo/bin" \
  "$HOME/.elan/bin" \
  "$HOME/.local/share/fnm" \
  "$HOME/.local/share/swiftly/bin" \
  "$HOME/.nub/bin" \
  "$HOME/.turso" \
  "$HOME/.spicetify" \
  "/opt/android-sdk/emulator" \
  "/opt/android-sdk/cmdline-tools/latest/bin" \
  "/opt/android-sdk/platform-tools"; do
  [ -d "$dotfiles_bin" ] || continue
  case ":$PATH:" in
    *":$dotfiles_bin:"*) ;;
    *) export PATH="$dotfiles_bin:$PATH" ;;
  esac
done
unset dotfiles_bin

[[ -d "$HOME/.bun" ]] && export BUN_INSTALL="$HOME/.bun"
[[ -d "/opt/android-sdk" ]] && export ANDROID_HOME="/opt/android-sdk"
if [[ -d "$HOME/.local/share/swiftly" ]]; then
  export SWIFTLY_HOME_DIR="$HOME/.local/share/swiftly"
  export SWIFTLY_BIN_DIR="$HOME/.local/share/swiftly/bin"
  export SWIFTLY_TOOLCHAINS_DIR="$HOME/.local/share/swiftly/toolchains"
fi

command -v nvim >/dev/null 2>&1 && export EDITOR=nvim
export VISUAL="${EDITOR:-vi}"

codex-xingchi() {
  CODEX_HOME="$HOME/.codex-xingchi" command codex "$@"
}

caelestia-colors() {
  local sequences="$HOME/.local/state/caelestia/sequences.txt"
  [[ -r "$sequences" ]] || { printf '%s\n' 'Caelestia color sequences are unavailable.' >&2; return 1; }
  cat -- "$sequences"
}

__dotfiles_mark_prompt_start() {
  printf '\033]133;A\033\\'
}
if [[ -n ${ZSH_VERSION:-} ]]; then
  autoload -Uz add-zsh-hook
  add-zsh-hook precmd __dotfiles_mark_prompt_start
elif [[ -n ${BASH_VERSION:-} ]]; then
  case ";${PROMPT_COMMAND:-};" in
    *";__dotfiles_mark_prompt_start;"*) ;;
    *) PROMPT_COMMAND="__dotfiles_mark_prompt_start${PROMPT_COMMAND:+;$PROMPT_COMMAND}" ;;
  esac
fi

alias pn='pnpm'
alias pni='pnpm install'
alias pnd='pnpm dev'
alias pnb='pnpm build'
alias pnl='pnpm lint'
alias pnt='pnpm test'
alias pns='pnpm start'
alias buni='bun install'
alias bunr='bun run'
alias bund='bun dev'
alias bunb='bun run build'
alias gst='git status --short'
alias gd='git diff'
alias gpl='git pull'
alias gplr='git pull --rebase'
alias gp='git push'
alias gc='git commit'
if command -v eza >/dev/null 2>&1; then
  alias ll='eza -lah --git'
  alias lt='eza --tree --level=2'
else
  alias ll='ls -lah'
fi

# Do not alias codex, cd, cat, grep or find: scripts and CLI flags depend on them.
