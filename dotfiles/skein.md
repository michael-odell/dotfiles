# Skein

A skein is one piece of work that spans repos: app code in one, a helm setting in a second,
dashboards in a third.  It holds a git worktree per repo, and any number of **strands**: tmux
sessions working on it, each with its own terminals and Claude sessions.  Work rarely lines up with
repos, so strands don't either; a strand can move among the skein's worktrees freely.

Crag support comes later; [configuration](#configuration) lists what it will need.

## Relation to other tools

A [nook](.zsh/functions/nook) says *where you act* (cluster, account) and is static, defined in
code.  A skein says *what you're working on* and is data, created and archived.  They're
independent: a skein may name a default nook, and its strands show both.

[repo](https://github.com/michael-odell/repo) keeps clones updated and in sync, and makes sure
branches don't get lost.  Skein only borrows clones from it, and the two stay separate.

## Layout

```
~/skein/<skein>/
  <owner>/<repo>/                  worktree of a clean clone found through PRJPATH
  .skein/
    nook                           optional: the nook strands start in
    worktrees                      written by `skein done`: each clone and branch, for restore
    strands/<strand>/
      dir                          where the strand starts, relative to the skein
      claude/<id>/                 one Claude session; see Claude sessions
~/skein/.archive/<skein>/          skeins put away by `skein done`
```

The skein's root lists only its worktrees, so it shows at a glance what's in progress, and an agent
started there sees all of them.

Clones live at `<root>/<owner>/<repo>` under each PRJPATH root (`~/wd`, `~/src`, ...).  A worktree
keeps that `<owner>/<repo>`: `~/wd/cban-ops/pt-helm` becomes `cban-ops/pt-helm`, and
`~/src/michael-odell/dotfiles` becomes `michael-odell/dotfiles`.  It's also the repo's canonical
name, the form `cs` takes.

## State format

State is a directory of small plain files.  zsh reads them with `$(<file)` and hooks write them
without a parser.  TOML and YAML would both need an external tool (`yq` for YAML) and earn nothing
here: what the skein tracks is flat, and the rest comes from git.  YAML through `yq` is the choice
if nested data turns up.

Git is the truth for worktrees and branches.  The skein doesn't record them: its worktrees are the
directories under it with a `.git` file, each of which names its clone.

## Worktrees

`skein worktree <repo> [--branch B] [--base REF]` takes `pt-helm` or `cban-ops/pt-helm`, finds the
clone through PRJPATH the way `cs` does, then:

```zsh
git -C ~/wd/cban-ops/pt-helm fetch origin
git -C ~/wd/cban-ops/pt-helm worktree add --relative-paths \
    -b fix-auth ~/skein/fix-auth/cban-ops/pt-helm origin/HEAD
git -C ~/wd/cban-ops/pt-helm worktree lock --reason skein ~/skein/fix-auth/cban-ops/pt-helm
```

- **Repo name.**  A bare name that matches clones under more than one owner is an error naming the
  matches.
- **Branch** defaults to the skein's name.  `--branch` picks another, for repos with naming rules.
  If the branch already exists, it's checked out rather than created.  To rename later, use git
  (`git branch --move`); the skein tracks nothing that would go stale.
- **Base** defaults to the default branch of `upstream` if the clone has that remote (fork
  workflow), else of `origin`, freshly fetched.  Where branches get pushed is the clone's own
  configuration.
- **Relative paths** (git 2.48+) keep clone and worktree linked wherever `~` is, as long as
  `~/skein` and the PRJPATH roots keep their relative layout.
- **The lock** stops `git worktree prune` and `git gc` in the clone from deleting the worktree's
  metadata when it can't see `~/skein`, e.g. on a machine without it.
- **Shared refs.**  The clone sees the skein's branches.  A branch checked out in a worktree can't
  also be checked out in the clone.

## Strands

A strand is a tmux session named `<skein>/<strand>`.  Its environment carries `SKEIN`, `SKEIN_DIR`
and `STRAND`, and it runs `nook` when the skein names one.

`strand <name>` switches to the strand, attaching from outside tmux.  If its session isn't running,
it creates one: in the recorded `dir`, or the current directory for a new strand.  Then it offers
to resume the strand's open Claude sessions, one window each.  So the same command starts a strand,
switches to it, and brings it back after a reboot.

New windows and panes open in the strand's directory.  `cs` sets it in the session option
`@strand_dir` and writes it to `dir`; the bindings read it, falling back to the session's working
directory, which `new-session -c` sets:

```tmux
bind c   new-window      -c "#{?@strand_dir,#{@strand_dir},#{session_path}}"
bind '"' split-window -v -c "#{?@strand_dir,#{@strand_dir},#{session_path}}"
bind %   split-window -h -c "#{?@strand_dir,#{@strand_dir},#{session_path}}"
```

`attach-session -c` would change the working directory itself, but tmux refuses it from inside a
pane.  This replaces `TMUX_PRJDIR` in `.zshrc` and [cs](.zsh/functions/cs).

## Commands

Skeins:

- `skein new <name> [repo...]`: create the skein and its worktrees, then its first strand, `main`.
- `skein <name>`: switch to the skein's most recently used strand, or create `main` if none runs.
- `skein`: list skeins with their worktree count, running strands, and open Claude sessions.
- `skein worktree <repo>`: add a worktree to the current skein; see [worktrees](#worktrees).
- `skein status`: branch, dirty state and ahead/behind for each worktree.
- `skein rename [old] <new>`: see [renaming](#renaming).
- `skein done <name>`: put the skein away.  It records each worktree's clone and branch in
  `.skein/worktrees`, removes the worktrees (git refuses while one is dirty), and moves the skein to
  `~/skein/.archive/`.  Branches stay in the clones.
- `skein restore <name>`: the reverse.  It moves the skein back and recreates its worktrees from
  `.skein/worktrees`.

Strands:

- `strand <name>`: see [strands](#strands).  Outside a skein, name it as `<skein>/<name>`.
- `strand`: list the current skein's strands, running or not, with their open Claude sessions.
- `strand rename [old] <new>`: see [renaming](#renaming).
- `strand done [name]`: end the strand's session and drop its record.

`skein` and `strand` are zsh functions, because they change the shell's directory and environment,
as `nook` does.

Completion offers subcommands and names: skeins for `skein`, archived skeins for `skein restore`,
clones from PRJPATH for `skein worktree`, and for `strand` the current skein's strands plus
`<skein>/<strand>` for every skein.

## Renaming

Running shells and Claude sessions hold the old names in their environment, so a rename leaves the
old name behind as a symlink to the new one:

- **`skein rename`** moves `~/skein/<old>` to `~/skein/<new>` and symlinks the old path to it.  It
  runs `git worktree repair` on each worktree, since the clone's link back to it is a path.  It
  renames the tmux sessions `<old>/*` and updates `SKEIN` and `SKEIN_DIR` in their environments.
- **`strand rename`** renames the session, updates its `STRAND`, and symlinks the old strand
  directory to the new one.

`precmd` notices a symlinked `SKEIN_DIR` or strand directory, both plain `[[ -L ]]` tests, and
updates the shell's variables.  The symlinks stay until `skein done`.  Claude sessions keep the
names they started with.

## cs in a skein

`cs` still means "change to repo".  In a skein, worktrees shadow clean clones:

```zsh
# Worktrees first, then the skein root, then the usual project path.
local cdpath=${PRJPATH}
[[ -n ${SKEIN_DIR:-} ]] && cdpath=${SKEIN_DIR}/*(/N:j/:/):${SKEIN_DIR}:${cdpath}
CDPATH=${cdpath} cd "$@" >/dev/null
```

`cs pt-helm` lands in the skein's worktree.  A repo that isn't in the skein falls through to its
clean clone, which [the prompt](#prompt) flags.

## Prompt

The prompt shows the repo as `owner/name`, separately from the path within it, e.g.
`cban-ops/pt-helm charts/foo` instead of the full path.  Branch display stays as it is.

A single sign beside the repo and branch, in a warning color, marks a checkout where edits are
likely a mistake:

- a clean clone, while in a skein
- a worktree of a different skein than `SKEIN`

The sign and its colors aren't chosen yet.  It's computed in `precmd` from the path alone, with no
git fork, and handed to starship through `env_var` like `STARSHIP_NOOK`.

## Claude sessions

Each session run in a strand gets a directory:

```
claude/<id>/
  dir        where it runs, relative to the skein
  name       its name when it started
  open       present while it runs, or since it was cut off
```

A reboot fires no `SessionEnd`, so `open` means "running when the machine went down": what
`strand` offers to resume, with `claude --resume <id>` in `dir`.  Resuming keeps the session id
(`--fork-session` is the exception), so the record carries over.

### Default names

In a strand, a `claude` function names new sessions `<skein>/<strand>-<n>`, e.g.
`fix-auth/main-2`, numbered from the strand's session count:

```zsh
# In a strand, name new Claude sessions `<skein>/<strand>-<n>`, unless the call names or resumes one.
claude() {
    if [[ -n ${STRAND:-} ]] && (( ! ${argv[(I)(-n|--name|-r|--resume|-c|--continue|-p|--print)*]} )) ; then
        local sessions=( ${SKEIN_DIR}/.skein/strands/${STRAND}/claude/*(/N) )
        local name="${SKEIN}/${STRAND}-$(( ${#sessions} + 1 ))"
        SKEIN_CLAUDE_NAME=$name command claude --name "$name" "$@"
    else
        command claude "$@"
    fi
}
```

A later `/rename` shows in Claude but not in the record; resuming goes by id, so nothing breaks.

### Hook

A hook on `SessionStart` and `SessionEnd`, in `~/.claude/settings.json`, keeps the records:

```zsh
#!/usr/bin/env zsh
# Record Claude sessions against the current strand so `strand` can offer to resume them.
[[ -n ${SKEIN_DIR:-} && -n ${STRAND:-} ]] || exit 0
local input=$(< /dev/stdin)
local dir=${SKEIN_DIR}/.skein/strands/${STRAND}/claude/$(jq --raw-output .session_id <<<$input)
case $(jq --raw-output .hook_event_name <<<$input) in
    SessionStart)
        mkdir -p $dir
        jq --raw-output --arg root ${SKEIN_DIR}/ '.cwd | ltrimstr($root)' <<<$input >$dir/dir
        [[ -n ${SKEIN_CLAUDE_NAME:-} && ! -e $dir/name ]] && print -r -- $SKEIN_CLAUDE_NAME >$dir/name
        touch $dir/open ;;
    SessionEnd)
        rm -f $dir/open ;;
esac
```

## Configuration

Values crag will need to override:

- **`SKEIN_ROOT`**, default `~/skein`.
- **Which side ran a session.**  Each side has its own `~/.claude`, so a session must resume where
  it ran.  The hook will need to record a side (`SKEIN_SIDE`, default `local`), and `strand` a
  resume command per side.
- **Relative paths** in session records and worktree links, since `~` differs between sides.

## Open questions

- Which danger sign, and what colors.
- Whether `strand done` should keep the strand's Claude records somewhere, rather than drop them.
- Whether one repo in two skeins at once needs anything beyond separate branches.
