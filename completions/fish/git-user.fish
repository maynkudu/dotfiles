function __git_user_profiles
    set -l cfg $GIT_USER_CONFIG
    if test -z "$cfg"
        if test -f "$HOME/.git-user-config"
            set cfg "$HOME/.git-user-config"
        else if test -f "$HOME/git-user-config"
            set cfg "$HOME/git-user-config"
        end
    end
    test -r "$cfg"; or return
    string replace -rf '^\s*\[(.+)\]\s*$' '$1' <"$cfg"
end

complete -c git-user -f
complete -c git-user -a '(__git_user_profiles)' -d 'git identity profile'
complete -c git-user -a list -d 'list profiles'
complete -c git-user -a show -d 'show current identity'
complete -c git-user -a edit -d 'edit the config file'
complete -c git-user -a path -d 'print config file path'
complete -c git-user -a help -d 'show help'
complete -c git-user -s r -l local -d 'apply to current repo only'
complete -c git-user -s g -l global -d 'apply globally (default)'
complete -c git-user -s h -l help -d 'show help'
