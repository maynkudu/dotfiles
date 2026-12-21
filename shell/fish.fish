if not status is-interactive
    return
end

set -g fish_greeting

if test -r "$HOME/.local/bin/env.fish"
    source "$HOME/.local/bin/env.fish"
end

for path in \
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
    "/opt/android-sdk/platform-tools"
    if test -d "$path"
        fish_add_path --prepend "$path"
    end
end

if test -d "$HOME/.bun"
    set -gx BUN_INSTALL "$HOME/.bun"
end
if test -d "/opt/android-sdk"
    set -gx ANDROID_HOME "/opt/android-sdk"
end
if test -d "$HOME/.local/share/swiftly"
    set -gx SWIFTLY_HOME_DIR "$HOME/.local/share/swiftly"
    set -gx SWIFTLY_BIN_DIR "$HOME/.local/share/swiftly/bin"
    set -gx SWIFTLY_TOOLCHAINS_DIR "$HOME/.local/share/swiftly/toolchains"
end

set -gx STARSHIP_CONFIG "$HOME/.config/starship.toml"
set -q FZF_DEFAULT_OPTS; or set -gx FZF_DEFAULT_OPTS '--height=40% --layout=reverse'
if command -sq nvim
    set -gx EDITOR nvim
else
    set -gx EDITOR vi
end
set -gx VISUAL "$EDITOR"

command -sq starship; and starship init fish | source
command -sq direnv; and direnv hook fish | source
command -sq zoxide; and zoxide init fish --cmd cd | source
command -sq fzf; and fzf --fish | source
command -sq eza; and alias ls='eza --icons --group-directories-first -1'

for abbreviation in \
    'lg lazygit' \
    'gd git diff' \
    'ga git add .' \
    'gc git commit -am' \
    'gl git log' \
    'gs git status' \
    'gst git stash' \
    'gsp git stash pop' \
    'gp git push' \
    'gpl git pull' \
    'gsw git switch' \
    'gsm git switch main' \
    'gb git branch' \
    'gbd git branch -d' \
    'gco git checkout' \
    'gsh git show' \
    'l ls' \
    'll ls -l' \
    'la ls -a' \
    'lla ls -la'
    abbr --add (string split -m1 ' ' "$abbreviation")
end

if test -r "$HOME/dotfiles/completions/fish/git-user.fish"
    source "$HOME/dotfiles/completions/fish/git-user.fish"
end

function codex-xingchi --description 'Run Codex with the XingChi configuration'
    env CODEX_HOME="$HOME/.codex-xingchi" codex $argv
end

function caelestia-colors --description 'Apply the old Caelestia terminal color sequences'
    set -l sequences "$HOME/.local/state/caelestia/sequences.txt"
    if test -r "$sequences"
        cat -- "$sequences"
    else
        printf '%s\n' 'Caelestia color sequences are unavailable.' >&2
        return 1
    end
end

function mark_prompt_start --on-event fish_prompt
    printf '\e]133;A\e\\'
end

if test -t 0; and test -t 1; and command -sq chafa; and test -r "$HOME/Pantheon/great-shit.png"
    chafa --size 60x20 "$HOME/Pantheon/great-shit.png"
end
