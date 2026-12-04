[[ -f ~/.zsh/debug ]] && echo "--- .zshenv setopt=$(setopt | tr '\n' ' ')" >&2

fpath=(~/.zsh/functions $fpath)
autoload ${fpath[1]}/*(:t)

typeset -U path fpath
typeset -xUT INFOPATH infopath

print -v HOSTNAME_SHORT -P %m     # Set HOSTNAME_SHORT in OS-independent way

# Turn on color for BSD versions of tools like ls
export CLICOLOR=true

# Skip /etc/zprofile, /etc/zshrc, and friends.  On macOS, /etc/zprofile runs path_helper, which makes it
# really difficult to keep a sane path ordering through subshells. The bits of /etc/zshrc worth having
# are copied into .zshrc.
[[ ${OSTYPE} == darwin* ]] && setopt no_global_rcs

# Homebrew: the same variables as `brew shellenv`, without running brew on every shell start.
#
# ref: https://docs.brew.sh/Manpage#shellenv
if [[ -x /opt/homebrew/bin/brew ]] ; then
    export HOMEBREW_PREFIX=/opt/homebrew HOMEBREW_REPOSITORY=/opt/homebrew
elif [[ -x /usr/local/bin/brew ]] ; then
    export HOMEBREW_PREFIX=/usr/local HOMEBREW_REPOSITORY=/usr/local/Homebrew
fi
if [[ -n ${HOMEBREW_PREFIX} ]] ; then
    export HOMEBREW_CELLAR=${HOMEBREW_PREFIX}/Cellar
    infopath=(${HOMEBREW_PREFIX}/share/info $infopath)
    # ref: https://docs.brew.sh/Shell-Completion
    fpath=(${HOMEBREW_PREFIX}/share/zsh/site-functions $fpath)
fi

# PATH is built from these lists in every shell (login or not, interactive or not), so a subshell,
# tmux pane, or ssh session ends up with the same order as a fresh terminal. ~/.zshenv.local may add
# machine-specific directories to either list.
#
#   path_front  ahead of system dirs.  Brew is here so its bash, git, etc. win over macOS's.
#   path_back   after system dirs
typeset -aU path_front path_back
path_front=(
    ~/bin(N)
    ~/.local/bin(N)
    ~/.venv/bin    # no (N): it's created below, after PATH can find brew's python3
    ~/.local/share/mise/shims(N)
    ${HOMEBREW_PREFIX:+${HOMEBREW_PREFIX}/bin}
    ${HOMEBREW_PREFIX:+${HOMEBREW_PREFIX}/sbin}
)

[[ -r ~/.zshenv.local ]] && source ~/.zshenv.local

path-rebuild

if [[ ! -d ~/.venv && -n ${commands[python3]} ]] ; then
    echo "Initializing personal python venv..." >&2
    python3 -m venv ~/.venv
    rehash    # the check above cached brew's python3
fi

# Use the personal venv unless the parent shell activated a different one
[[ -d ~/.venv ]] && export VIRTUAL_ENV=${VIRTUAL_ENV:-~/.venv}

# NOTE: The (N) in the list "nulls" the item if the directory doesn't
# exist
typeset -xUT PRJPATH prjpath
prjpath=(~/src/*/(N) ~/src(N) ~/wd/*/(N) ~/wd(N) ~/contrib/*/(N) ~/contrib(N) ~/src/learn(N) ~/.zsh/plugins(N) ~/ai)

if [[ -z "${SSH_CONNECTION}" && -r "$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock" ]] ; then
    export SSH_AUTH_SOCK="$HOME/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
fi

export TZ="America/Denver"
export ANSIBLE_NOCOWS=1
export RIPGREP_CONFIG_PATH=$HOME/.config/ripgrep/config

# Note -- overridden with nvim if available in .zshrc for interactive sessions
export EDITOR=vi

export PAGER="less"
export LESS="-RM~gIJFXQ -x4"
export LESSHISTFILE="${HOME}/.history/less.${HOST%%.*}"
export SYSTEMD_LESS="$LESS"
export KOPIA_CONFIG_PATH=$HOME/.config/kopia/$HOSTNAME_SHORT

typeset -xUT REPO_REGISTRY_PATH repo_registry_path
repo_registry_path=( ~/.config/repo/registry.toml )

# ref: https://code.claude.com/docs/en/fullscreen
export CLAUDE_CODE_NO_FLICKER=1
export CLAUDE_CODE_DISABLE_MOUSE_CLICKS=1

if [[ -z "${CLAUDECODE}" ]] ; then
    export MOLE_AGE_KEY_CMD_DEV="op read op://private/homelab-age/private_key"
    export MOLE_AGE_KEY_CMD_PROD="op read op://private/homelab-age-prod/private_key"
else
    unset MOLE_AGE_KEY_CMD_DEV
    unset MOLE_AGE_KEY_CMD_PROD
fi

# Without this, helm on macos uses a different path
export HELM_REPOSITORY_CONFIG="${HOME}/.config/helm/repositories.yaml"
