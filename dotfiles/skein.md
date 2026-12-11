# Skein

A skein is one piece of work that spans repos: app code in one, a helm setting in a second,
dashboards in a third.  It holds a git worktree per repo, and any number of **strands**: tmux
sessions working on it, each with its own terminals and Claude sessions.  Work rarely lines up with
repos, so strands don't either; a strand can move among the skein's worktrees freely.

## Files

- [bin/skein](../bin/skein): every command; [bin/strand](../bin/strand) runs `skein strand`.
- [_skein](../.zsh/functions/_skein), [_strand](../.zsh/functions/_strand): completion.
- [skein](../.zsh/functions/skein), [cs](../.zsh/functions/cs), [claude](../.zsh/functions/claude),
  and `_skein_follow` and `_starship_location` in `.zshrc`: the shell side.
- [colors](../.config/dotfiles/colors), read by [color-lookup](../.zsh/functions/color-lookup): the
  color names, shared with `nook`.
- `.tmux.conf`: the [directory bindings](#strands) and status bar.
- `.claude/settings.json`: the [hook](#hook).

## Relation to other tools

A [nook](../.zsh/functions/nook) says *where you act* (cluster, account) and is static, defined in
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
    color                          optional: the skein's color, a name or 256-color index
    worktrees                      written by `skein done`: each clone and branch, for restore
    strands/<strand>/
      dir                          where the strand starts, relative to the skein
      description                  optional: what the strand is for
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

`skein worktree [--branch B | --base REF] <repo>` takes `pt-helm` or `cban-ops/pt-helm`, finds the
clone through PRJPATH the way `cs` does, then:

```zsh
git -C ~/wd/cban-ops/pt-helm worktree add --relative-paths --no-track -b fix-auth \
    ~/skein/fix-auth/cban-ops/pt-helm origin/HEAD
git -C ~/wd/cban-ops/pt-helm worktree lock --reason skein ~/skein/fix-auth/cban-ops/pt-helm
```

- **A branch named for the skein.**  The clone's checkout holds the default branch, and git checks
  a branch out in only one worktree, so the worktree gets its own: new from the default branch of
  `upstream` if the clone has that remote (fork workflow), else of `origin`, as the clone last
  fetched it.  If the branch exists, it's checked out instead.  `--base` starts the new branch
  elsewhere; `--branch` checks out a different existing branch.
- **No fetch, no upstream.**  The branch tracks nothing until you push it.
- **Branches aren't tracked.**  Git knows each worktree's branch; `skein status` shows them, and
  `skein done` and `strand done` print them as a reminder.  Squash merges leave no trace in a
  branch's history, so only the pull request knows when a branch is finished.
- **Repo name.**  A bare name that matches clones under more than one owner is an error naming the
  matches.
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
it creates one: in the recorded `dir`, or for a new strand the current directory if it's in the
skein, else the skein's root.  Then it offers to resume the strand's open Claude sessions, one
window each.  So the same command starts a strand, switches to it, and brings it back after a
reboot.  `-d` starts it without switching.

`strand <name> <description>` does the same and sets the strand's description, replacing any
earlier one: `strand alpha 'How much cardinality does the alpha feature add?'`.  The description
shows in `strand` listings, completion and [Claude session names](#default-names).

New windows and panes open in the strand's directory.  `cs` sets it in the session option
`@strand_dir` and writes it to `dir`; the bindings read it, falling back to the session's working
directory, which `new-session -c` sets:

```tmux
bind c   new-window      -c "#{?@strand_dir,#{@strand_dir},#{session_path}}"
bind '"' split-window -v -c "#{?@strand_dir,#{@strand_dir},#{session_path}}"
bind %   split-window -h -c "#{?@strand_dir,#{@strand_dir},#{session_path}}"
```

`attach-session -c` would change the working directory itself, but tmux refuses it from inside a
pane.  This replaces `TMUX_PRJDIR` in `.zshrc` and [cs](../.zsh/functions/cs).

## Commands

Skeins:

- `skein new [--nook N] [--color C] [-d] <name> [repo...]`: create the skein and its worktrees,
  then its first strand, `main`.  It checks every repo before creating anything.  Run in a tmux
  session that isn't a strand, e.g. one a new terminal opened, it [takes that
  session over](#taking-over-a-session) as `main`, unless `-d`.
- `skein <name>`: switch to the skein's most recently attached strand.  If none runs, start the one
  whose record changed last, else `main`.
- `skein`: list skeins with their worktree count, running strands, and open Claude sessions.
- `skein worktree <repo>`: add a worktree to the current skein; see [worktrees](#worktrees).
- `skein worktree` or `skein worktree .`: add a worktree of the repo you're in, e.g. a clean clone
  the prompt shows in yellow, and switch to the same place in it.  If the skein already has that
  repo, just switch.
- `skein status`: branch, dirty state and ahead/behind for each worktree.
- `skein color [color]`: show or set the skein's color: 0-255, or a name from
  [colors](../.config/dotfiles/colors) such as `orange`, `light-blue` or `slate` (the default).
  `skein new --color` sets it at the start.  `nook color` does the same for the current nook.
- `skein rename [old] <new>`: see [renaming](#renaming).
- `skein done <name>`: put the skein away.  It refuses while a strand runs or a worktree is dirty.
  It prints each worktree's branch and state, records its clone and branch (or commit, when
  detached) in `.skein/worktrees`, removes the worktrees, and moves the skein to
  `~/skein/.archive/`.  Branches stay in the clones.
- `skein restore <name>`: the reverse.  It moves the skein back and recreates its worktrees from
  `.skein/worktrees`.

Strands:

- `strand <name> [description]`: see [strands](#strands).  Outside a skein, name it as
  `<skein>/<name>`.
- `strand`: list the current skein's strands, running or not, with their open Claude sessions,
  directories and descriptions.
- `strand rename [old] <new>`: see [renaming](#renaming).
- `strand done [name]`: end the strand's session and drop its record, printing the skein's
  worktree branches as a reminder.

`skein` and `strand` are scripts: switching strands changes which tmux session you see, not the
calling shell, and each session carries its own environment.  The two exceptions, switching into a
worktree and taking over a session, go through the `skein` shell function.  It passes two files:
the script names a directory in `SKEIN_CHDIR`, which the function `cs`es to, and writes `VAR=value`
lines to `SKEIN_EXPORT`, which the function exports, running `nook` if `NOOK` is among them.

Completion offers subcommands and names: skeins for `skein`, archived skeins for `skein restore`,
clones from PRJPATH for `skein worktree`, and for `strand` the current skein's strands plus
`<skein>/<strand>` for every skein, with their descriptions.

### Taking over a session

`skein new` in a tmux session without `@skein` renames it `<skein>/main`, sets its environment and
options as `strand` would for a new session, and moves the calling shell to the strand's directory
with its variables exported.  New windows and panes get the strand's environment from tmux.  Other
shells already running in the session don't: a shell sees tmux's environment only when it starts.
Their prompts show no `{skein}`, which marks them.

## Renaming

Running shells and Claude sessions hold the old names in their environment, so a rename leaves the
old name behind as a symlink to the new one:

- **`skein rename`** moves `~/skein/<old>` to `~/skein/<new>` and symlinks the old path to it.  It
  runs `git worktree repair --relative-paths` on each worktree, since the clone's link back to it
  is a path.  It renames the tmux sessions `<old>/*` and updates `SKEIN`, `SKEIN_DIR` and
  `@strand_dir` in them.
- **`strand rename`** renames the session, updates its `STRAND`, and symlinks the old strand
  directory to the new one.

`_skein_follow` in `.zshrc`, run before each prompt, notices a symlinked `SKEIN_DIR` or strand
directory, both plain `[[ -L ]]` tests, and updates the shell's variables. The symlinks stay until
`skein done`. Claude sessions keep the names they started with.

## cs in a skein

`cs` still means "change to repo". In a skein, [cs](../.zsh/functions/cs) searches the skein's
worktrees, then its root, then PRJPATH. `cs pt-helm` lands in the skein's worktree. A repo that
isn't in the skein falls through to its clean clone, which [the prompt](#prompt) flags.

## Prompt

With `SKEIN` set, the prompt shows where you are as fields instead of a full path:

```
{fix-auth::review} [acme/app  fix-auth !2] charts/x
```

- **`{skein}`:** always shown in a skein, with `::strand` added off the `main` strand.  The braces
  are bold, in the skein's color.
- **`[owner/repo <git info>]`:** in a repo, with the usual branch and status inside.  The bold
  brackets are blue in this skein's worktree, red in another skein's (named, as
  `other:acme/app`), and yellow in anything else, such as a clean clone.
- **The path:** in the directory color, relative to the repo, else to the skein, else from `~`.
  `.` stands for the repo's or skein's top.

Outside a skein the prompt is as before: the path, then git info.  `_starship_location` in `.zshrc`
computes the fields from the path alone, with no git fork, and starship shows them through
`env_var` modules.

The tmux status bar lists all the skein's strands on the left: the current one on the skein's color,
other running ones plain, ones not running in gray. The skein's name sits on that color at the far
right, after the nook. `skein` renders the list into each strand's `@strand_bar` session option
whenever strands start, end, or get renamed or recolored; tmux's `session-closed` hook calls `skein
tmux-refresh` for sessions that end on their own.

## Claude sessions

Each session run in a strand gets a directory:

```
claude/<id>/
  dir        where it runs, relative to the skein
  name       its name when it started
  open       present while it runs, or since it was cut off
  side       where it runs: `local`, or `SKEIN_SIDE`, e.g. `crag`
```

A reboot fires no `SessionEnd`, so `open` means "running when the machine went down": what
`strand` offers to resume, with `claude --resume <id>` in `dir`.  Each side has its own
`~/.claude`, so a session from another side resumes through that side's command, e.g.
`crag claude --resume <id>`.  Resuming keeps the session id
(`--fork-session` is the exception), so the record carries over.

### Default names

In a strand, the [claude](../.zsh/functions/claude) function names new sessions with `skein
claude-name`: `<skein>/<strand>`, numbered from the strand's second session on, then the strand's
description, e.g. `metrics/alpha-2: How much cardinality does the alpha feature add?`.  Calls that
name, resume, continue or print pass through unchanged.  A later `/rename` shows in Claude but not
in the record; resuming goes by id, so nothing breaks.  Wrappers such as `crag claude` use `skein
claude-name` too.

### Hook

`skein claude-hook`, on `SessionStart` and `SessionEnd` in `.claude/settings.json`, keeps the
records.  Outside a strand it does nothing.  It prints nothing, since `SessionStart` output goes to
Claude, and always exits 0.

## Crag

Crag, in zsh-wd-odell, mounts `~/skein` beside the other workspaces, at the same relative place, so
worktree links work on both sides. `crag claude` and `crag shell` pass `SKEIN`, `STRAND` and
`SKEIN_DIR` (as the pod's path) into the pod with `SKEIN_SIDE=crag`, and `crag claude` names
sessions with `skein claude-name`.

## Open questions

- Whether `strand done` should keep the strand's Claude records somewhere, rather than drop them.
- Whether one repo in two skeins at once needs anything beyond separate branches.
