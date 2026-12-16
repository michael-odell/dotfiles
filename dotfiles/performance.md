# Shell performance

What zsh startup and each prompt cost, and why.  Measure with `zsh-bench` (see its header); its
results are kept per host.

## macOS

Rules that hold on any Mac, and matter most where starting a program is slow:

- Run `$(...)` only around builtins and functions; cache a program's output with `cached-source`.
- Under another app's `~/Library/Group Containers`, test with `-e`, `-S` or `-d` (stat), not `-r`,
  `-w` or `-x` (access, which macOS checks against its container protection).
- Each `starship` in `PROMPT` or `RPROMPT` runs on every prompt.  The right-hand fields of line 1
  come from `$fill` in the left format, so `.zshrc` drops starship's `RPROMPT`.
- Remaining execs per interactive shell: `stty -ixon`, fast-syntax-highlighting's `$(uname -a)`, and
  starship once per prompt.
- Times vary: medians move ±5% at 10 runs, so use `zsh-bench --runs 50` before trusting a small Δ.

### Work Mac

`AJJXGLCVNWP`: M3, macOS 26.  Two endpoint security agents see every exec: CrowdStrike Falcon and
BeyondTrust Endpoint Security.  So the number of **execs** decides startup time; forks of the shell
itself are cheap.  Also present, but not in the exec path: Qualys Cloud Agent (periodic scans, a
likely source of bursts of slowness), Jamf, and Zscaler and GlobalProtect (network only; Zscaler's
root CA is exported once for node, in zsh-wd-odell).

| Operation                                    | Cost    |
|----------------------------------------------|---------|
| builtin or function                          | ~0      |
| fork without exec, e.g. `$(print x)`         | ~1ms    |
| exec, e.g. `/usr/bin/true`                   | ~7ms    |
| `zsh -f -c exit`                             | ~30ms   |
| `starship prompt`                            | 25–50ms |
| first `access(2)` in `~/Library/Group Containers` | 30–40ms |
| first `$commands` lookup (hashes all of PATH) | ~11ms  |

### Personal Mac

Not measured yet, and without the work Mac's agents, so execs should be far cheaper.  Unknown
whether the Group Containers `access(2)` cost is macOS's or the agents'.  To fill in the table: time
`repeat 50 /usr/bin/true` against `repeat 50 true`, `[[ -r ]]` against `[[ -S ]]` on the 1Password
socket in a fresh `zsh -f`, and run `zsh-bench --runs 50`.

## Linux

- Debian's `/etc/zsh/zshrc` runs a full `compinit` of its own unless `skip_global_compinit` is set;
  `.zshenv` sets it.  macOS skips the global files altogether.
- Execs are cheap, so startup time is zsh's own work: loading the completion dump (hence it's
  `zcompile`d) and fast-syntax-highlighting wrapping every widget.  `zsh-bench trace` shows both.
- Files shared from another machine are slow.  A prompt inside a checkout on such a share costs twice
  what it does on local disk, because starship's git modules read the repo.

### crag pod

Host `crag`: a kind pod in Docker Desktop's Linux VM on the work Mac (linuxkit kernel, arm64,
8 CPUs).  The Mac's endpoint security agents don't see execs inside the VM.  `~` is the VM's own disk;
the workspaces (`~/src`, `~/wd`, ...) are Docker Desktop file shares from the Mac.

| Operation                                    | Cost    |
|----------------------------------------------|---------|
| builtin or function                          | ~0      |
| fork without exec, e.g. `$(print x)`         | ~0.2ms  |
| exec, e.g. `/usr/bin/true`                   | ~0.3ms  |
| `zsh -f -c exit`                             | ~0.6ms  |
| first `$commands` lookup (hashes all of PATH) | ~1ms   |
| `starship prompt`, outside a repo            | ~9ms    |
| `starship prompt`, repo on local disk        | ~11ms   |
| `starship prompt`, repo on the Mac share     | ~23ms   |
| `git status`, 3-file repo, local / share     | 0.9 / 5.8ms |

`zsh-bench --runs 50` medians at 8349282: `bare` 0.7ms, `env` 2.3, `interactive` 17.6, `login`
17.5, `prompt` 19.7.
