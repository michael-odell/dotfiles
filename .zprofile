[[ -f ~/.zsh/debug ]] && echo "--- .zprofile" >&2

# Turn on color for BSD versions of tools like ls
export CLICOLOR=true

load_brew () {
    local brew_path

    if [[ -x /opt/homebrew/bin/brew ]] ; then
        brew_path=/opt/homebrew

    elif [[ -x /usr/local/bin/brew ]] ; then
        brew_path=/usr/local

    else
        return
    fi

    # Sets the same variables as `brew shellenv`, without running brew on every shell start (and
    # without caching its output, which bakes in whatever PATH the first shell happened to have).
    #
    # ref: https://docs.brew.sh/Manpage#shellenv
    typeset -gx HOMEBREW_PREFIX=${brew_path}
    typeset -gx HOMEBREW_CELLAR=${brew_path}/Cellar

    # Apple silicon keeps the git checkout in the prefix itself, Intel in a subdirectory
    if [[ -d ${brew_path}/Homebrew ]] ; then
        typeset -gx HOMEBREW_REPOSITORY=${brew_path}/Homebrew
    else
        typeset -gx HOMEBREW_REPOSITORY=${brew_path}
    fi

    # Brew goes first.  Removing existing entries keeps repeated loads from growing PATH.
    path=(${brew_path}/bin ${brew_path}/sbin ${path:#${brew_path}/(bin|sbin)})

    # infopath is tied to INFOPATH in .zshenv
    infopath=(${brew_path}/share/info ${infopath:#${brew_path}/share/info})

    # Shell completion for brew and brew-installed tools
    #
    # ref: https://docs.brew.sh/Shell-Completion
    fpath=(${brew_path}/share/zsh/site-functions ${fpath:#${brew_path}/share/zsh/site-functions})

    if [[ -d ${brew_path}/share/google-cloud-sdk ]] ; then
        source ${brew_path}/share/google-cloud-sdk/path.zsh.inc
        source ${brew_path}/share/google-cloud-sdk/completion.zsh.inc
    fi
}
[[ ${OSTYPE} == darwin* ]] && load_brew


path+=(
    "${HOME}/.local/bin"(N)
)

if [[ ! -d ~/.venv && -n ${commands[python3]} ]] ; then
    echo "Initializing personal python venv..." >&2
    python3 -m venv ~/.venv
fi

# Test PATH, not $VIRTUAL_ENV: tmux panes inherit VIRTUAL_ENV, but path_helper drops ~/.venv/bin from
# PATH.  `(Ie)` is an exact-match array lookup (0 if absent).
if [[ -d ~/.venv && ${path[(Ie)$HOME/.venv/bin]} -eq 0 ]] ; then
    export VIRTUAL_ENV=~/.venv
    path=(~/.venv/bin $path)
fi

[[ -f ~/.zsh/debug ]] && echo "--- END .zprofile $(declare -p path)" >&2
