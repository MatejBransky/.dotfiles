# Workstation Dotfiles

Single bare Git repository for the workstation configuration.

The repository uses:

- `~/.cfg` as the Git directory
- `$HOME` as the Git work tree
- `Brewfile` as the list of direct Homebrew dependencies
- `node-globals` as the list of global npm/pnpm CLI packages
- `git-exclude` as an explicit allowlist of tracked files

## Contents

- `~/.zshrc` and `~/.zprofile`
- `~/.gitconfig`
- `~/.wezterm.lua`
- `~/.config/zsh/`
- `~/.config/nvim/`
- `~/.config/wezterm/`
- `~/.config/lazygit/`
- `~/.config/yazi/`
- `~/.config/opencode/`
- `~/.config/cursor/cli-config.json`
- `~/.config/workstation/`
- `~/.config/raycast/README.md`
- `~/.t3/userdata/` (three settings files, see [Agent Tooling Configs](#agent-tooling-configs))
- `~/Library/Application Support/Cursor/User/` (settings and keybindings)
- `~/.finicky.ts`

Local data, secrets, `.claude` overrides, Node dependencies, screenshots, Raycast
extension builds and vendored Neovim `externals/` are not tracked.

`~/.config/opencode/package-lock.json` is deliberately untracked. It pins 289
transitive packages for the two plugin files in `plugins/`, and while it was
tracked it made GitHub's dependency graph report an npm ecosystem for this
repository — which turned Dependabot into 35 alerts about the dependencies of a
local tool's plugins. Run `npm install` in `~/.config/opencode` when you change
`package.json`; the resulting lockfile stays local.

The tracked `package.json` is what actually declares those imports, so it stays.
`@opencode-ai/plugin` is a peer of `opencode-pty` — its compiled output imports
from it, so it has to stay declared — while `@types/bun` is only for editor types.
`opencode-pty` has to be physically installed in `~/.config/opencode/node_modules`;
before `npm install` ran there, the plugin failed with
`Cannot find package 'opencode-pty'`.

### Two CLIs, one database

OpenCode 1 and OpenCode 2 share the same config, cache, state and **database**
paths, but they are separate products living on separate npm names:

| Product | npm package | Installed by |
| --- | --- | --- |
| OpenCode 1 | `opencode-ai` | `curl https://opencode.ai/install`, `pnpm add -g` |
| OpenCode 2 | `@opencode/cli` | the desktop app, or the same installer pinned to a v2 tag |

`opencode-ai` is frozen at 1.19.6 and the installer picks it by default (`latest`
on that name is still v1), so a plain install gets **OpenCode 1**. The desktop app
(`opencode-desktop` cask) bundles OpenCode 2 and runs it as `serve --service`
against the shared database, and OpenCode 2 migrated the schema: sessions live in
`session_v2` now, and there is no `session` table at all.

That combination breaks v1's CLI outright:

```text
$ opencode run "..."
Error: Unexpected error
Database is not empty and has no session table
```

So the rule is: **the CLI and the desktop app must be the same major version.**
`~/.zshrc` puts `~/.opencode/bin` on PATH for exactly this reason; the installer
writes the standalone binary there. If that directory is missing or empty, PATH
falls through to any other `opencode` on the box — which on this machine was a
pnpm-global `opencode-ai@1.19.6` — and `opencode run` breaks again.

Current state: `~/.opencode/bin/opencode` is a standalone OpenCode 2 binary
installed with `opencode upgrade <version> --method curl`, and no v1 package
remains. `doctor.sh` checks both — the major version and the absence of a v1
package — so this cannot silently regress.

The v2 CLI rewrote nothing on its own during this investigation. While a v1 CLI
was running in `~/.config/opencode`, the plugin dependencies appeared in
`node_modules` and `@opencode-ai/plugin` in `package.json` moved from `1.14.40` to
`1.19.6`. The bump was reverted with `cfg checkout`; the installed `node_modules`
stayed, and that is what lets both plugins load now.

`~/.wezterm.lua` is the WezTerm entry point and must stay in `$HOME`, not in
`~/.config/wezterm/`: a `wezterm.lua` there lands on `package.path` and shadows
`require("wezterm")`, which every module in that config uses. See
[`.config/wezterm/README.md`](.config/wezterm/README.md#entry-point-why-the-shim-lives-in-home-not-here).

## New Machine

Git access and repository access are required. On macOS, Git is usually provided by the Command Line Tools.

```bash
git clone --bare git@github.com:MatejBransky/.dotfiles.git "$HOME/.cfg"
git --git-dir="$HOME/.cfg" --work-tree="$HOME" checkout main
```

Apply the allowlist and install Homebrew packages:

```bash
cp "$HOME/.config/workstation/git-exclude" "$HOME/.cfg/info/exclude"
brew bundle --file="$HOME/.config/workstation/Brewfile" --no-upgrade
source "$HOME/.zshrc"
```

Once the repository has been checked out, the same steps can be repeated with the bootstrap script:

```bash
sh "$HOME/.config/workstation/bootstrap.sh" \
  git@github.com:MatejBransky/.dotfiles.git
```

The script installs Homebrew, clones the bare repository when needed, checks out the files and runs `brew bundle`. On a completely empty machine, obtain the script separately or use the manual sequence above first.

## Daily Use

The `cfg` shell function operates on the bare repository from any directory:

```bash
cfg status
cfg log --oneline
cfg diff
cfg add .config/zsh/dev.zsh
cfg commit -m "feat: update shell configuration"
cfg push
```

Open the dotfiles repository in LazyGit:

```bash
cfgui
```

Open the dotfiles work tree in Neovim:

```bash
cfgvim
```

`cfgvim` opens Neovim with `$HOME` as the work tree and sets `GIT_DIR` to `~/.cfg`. Inside Neovim, `<leader>gD` opens LazyGit for the dotfiles repository. `<leader>gg` remains assigned to the current project/root repository.

## Browsers

Work and personal browsing are two separate Brave builds, not two profiles inside one app:

- **Work** — stable Brave (`com.brave.Browser`, cask `brave-browser`), profile `Profile 1`.
- **Personal** — Brave Beta (`com.brave.Browser.beta`, cask `brave-browser@beta`), single profile.

Two applications instead of one, because activating a browser raises all of its windows in every Space; with both profiles in stable Brave, focusing work dragged the personal window over the terminal on the other display.

Finicky (`~/.finicky.ts`, cask `finicky`) is the default browser and the registered handler for `public.html`. Stable Brave is the default; Brave Beta takes the exceptions that grow one app at a time:

| URL opened from | Browser |
| --- | --- |
| apps listed in `BETA_APP_BUNDLE_IDS` (currently WhatsApp) | personal (Beta) |
| Slack channels listed in `BETA_SLACK_CHANNELS` | personal (Beta) |
| everything else, including terminal/CLI URLs with no opener | work (stable Brave) |

Adding an exception is a one-line edit of `BETA_APP_BUNDLE_IDS`; the bundle id is matched as a prefix, so helpers of the app are covered too.

The default is addressed by bundle id (`com.brave.Browser`) with no `profile` option. Finicky implements `profile` as `open -n --args --profile-directory=…`, and `-n` makes Chromium open a new window whenever the last active Brave window is an app-mode/PWA window. A plain `open -b com.brave.Browser <url>` lands the URL in the existing normal window as a tab and leaves app-mode windows alone. Stable Brave has a single profile, so nothing needs steering. An AppleScript applet, `Brave Work Opener.app`, existed to work around that `-n` behaviour by raising an existing normal window first; it is gone, because the applet only ever routed work URLs and stable Brave has a single profile now.

Browser switching is app-level only: work is stable Brave, personal is Brave
Beta, and clicking a link never moves focus between them. There is no hotkey
helper for toggling a Brave window — the former `~/.local/src/brave-focus.swift`
was removed as obsolete once the two builds lived in separate apps and the
app-mode/PWA window problem stopped mattering for link routing.

## Adding Configuration

1. Add the path to `.config/workstation/git-exclude`.
2. Add the same path to `~/.cfg/info/exclude` so the protection applies immediately.
3. Add the file with `cfg add`.
4. Review the diff and commit the change.

Example:

```gitignore
!.config/tmux/
!.config/tmux/**
```

```bash
cfg add .config/tmux/tmux.conf
cfg diff --cached
cfg commit -m "feat: add tmux configuration"
```

The allowlist starts with `*`, so a new file cannot be committed accidentally without being explicitly enabled. `cfg add -f` bypasses this protection and should only be used deliberately.

## Homebrew

`Brewfile` contains the direct tools required by the configuration. Maintain the list manually:

```bash
brew bundle add ripgrep --file="$HOME/.config/workstation/Brewfile"
brew bundle check --file="$HOME/.config/workstation/Brewfile" --no-upgrade
brew bundle install --file="$HOME/.config/workstation/Brewfile" --no-upgrade
```

Homebrew is rolling release and `Brewfile` is not an exact version lockfile. Adding a tool declares its presence, not a specific historical version.

## Global Node Packages

`node-globals` lists the global CLI packages installed with npm and pnpm. Each line has the form `<npm|pnpm> <package>`:

```text
pnpm varlock
npm vercel
```

`bootstrap.sh` installs every entry after `brew bundle`. To apply the list to an existing machine:

```bash
while read -r manager package _; do
  case "$manager" in '' | '#'*) continue ;; esac
  case "$manager" in
    npm) npm install --global "$package" ;;
    pnpm) pnpm add --global "$package" ;;
  esac
done <"$HOME/.config/workstation/node-globals"
```

The pnpm global prefix is version-specific (`~/Library/pnpm/global/v11`), so it is recreated by the current pnpm major instead of being tracked. Versions are not pinned; add a package name with `@version` when a specific release matters.

npm and corepack ship with Node, which `fnm` manages, and therefore are not listed.

## Updates and Maintenance

After changes from another machine:

```bash
cfg pull --ff-only
cfg checkout
brew bundle install --file="$HOME/.config/workstation/Brewfile" --no-upgrade
```

Global npm/pnpm packages are restored by `bootstrap.sh`; re-run the loop from [Global Node Packages](#global-node-packages) after editing `node-globals`.

Run the local health check:

```bash
sh "$HOME/.config/workstation/doctor.sh"
```

Inspect tracked files:

```bash
cfg status
cfg ls-files
```

Neovim plugins have their own lockfile at `~/.config/nvim/lazy-lock.json`, which is part of this repository. Commit plugin updates together with the configuration that uses them.

## Git Identity and SSH

The global `~/.gitconfig` uses `includeIf` to keep work and personal identities separate. Git selects an included config based on the path of the repository's Git directory. Git applies the matching includes in the order they appear, and a later one wins, so the broad work rule comes first as the fallback and the personal rules narrow it:

```ini
[includeIf "gitdir:**/"]
    path = ~/Developer/work/.gitconfig
[includeIf "gitdir:~/Developer/personal/"]
    path = ~/Developer/personal/.gitconfig
[includeIf "gitdir:~/.cfg"]
    path = ~/Developer/personal/.gitconfig
```

Anything that is not under `~/Developer/personal/`, including scratch repositories in `$TMPDIR` and T3 worktrees under `~/.t3/worktrees`, therefore gets the work identity.

The expected layout is:

```text
~/.gitconfig
~/Developer/work/.gitconfig
~/Developer/personal/.gitconfig
~/.cfg
~/.ssh/config
~/.ssh/id_pub_work
~/.ssh/id_pub_personal
~/.ssh/allowed_signers
```

The global config contains shared Git behavior and routing rules:

```ini
[gpg]
    format = ssh
[core]
    editor = nvim

[includeIf "gitdir:**/"]
    path = ~/Developer/work/.gitconfig
[includeIf "gitdir:~/Developer/personal/"]
    path = ~/Developer/personal/.gitconfig
[includeIf "gitdir:~/.cfg"]
    path = ~/Developer/personal/.gitconfig
```

The work and personal files contain identity-specific settings:

```ini
# ~/Developer/work/.gitconfig
[user]
    name = Matej Bransky
    email = matej.bransky@momence.com
    signingkey = ssh-ed25519 WORK_PUBLIC_KEY
[core]
    sshCommand = "ssh -i ~/.ssh/id_pub_work -o IdentitiesOnly=yes"
[commit]
    gpgsign = true
```

```ini
# ~/Developer/personal/.gitconfig
[user]
    name = Matej Bransky
    email = matej.bransky@gmail.com
    signingkey = ssh-ed25519 PERSONAL_PUBLIC_KEY
[core]
    sshCommand = "ssh -i ~/.ssh/id_pub_personal -o IdentitiesOnly=yes"
[commit]
    gpgsign = true
```

The dotfiles repository is personal, so `~/.cfg` loads `~/Developer/personal/.gitconfig` and uses the personal name, email, SSH signing key and SSH command. The `gitdir:~/.cfg` rule intentionally has no trailing slash because `~/.cfg` is the bare Git directory itself.

## SSH Config

`~/.ssh/config` maps host aliases to the matching key, which is what makes the work fork remote work:

```sshconfig
Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_pub_personal
  IdentitiesOnly yes

Host github.com-momence
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_pub_work
  IdentitiesOnly yes
```

Work remotes use the alias, for example `git@github.com-momence:Ribbon-Experiences/momence-monorepo.git`. Plain `git@github.com:...` always resolves to the personal key, so a work repository that still uses the plain host relies on the `core.sshCommand` fallback above. Without `~/.ssh/config` the alias cannot be resolved at all and every fetch fails with `Could not resolve hostname github.com-momence`.

`IdentitiesOnly yes` keeps OpenSSH from offering every key the agent holds, which is what makes a failed authentication report the missing key instead of silently trying the other account.

## Bitwarden SSH Agent

SSH private keys are stored in Bitwarden and are never committed or kept as ordinary files in `~/.ssh/`. The Bitwarden SSH agent provides the private key when OpenSSH uses the matching public-key identity:

```text
~/.ssh/id_pub_work      # public key only
~/.ssh/id_pub_personal  # public key only
```

The SSH agent must be running and unlocked before Git operations that use SSH. The socket is a stable name under the home directory, `~/.bitwarden-ssh-agent.sock`, so it is tracked rather than kept machine-local:

- `~/.zshenv` exports it as `SSH_AUTH_SOCK`, which covers interactive shells and every process that inherits the shell environment.
- `~/.ssh/config` sets `IdentityAgent` on both hosts, which covers the processes that never see the shell — GUI apps and agent daemons (T3, editors) start from launchd's `SSH_AUTH_SOCK`, which points at the system agent and has no identities loaded.

`IdentityAgent` is the one that matters for a bare repository in `$HOME`: a fetch started by a GUI process without it fails, even though the same command works in a terminal.

The `core.sshCommand` setting selects the correct public-key identity for each repository scope. Bitwarden then supplies the corresponding private key through its agent.

### Commit Signing

Both profiles set `commit.gpgsign = true` and sign with the agent key. `~/.gitconfig` points `gpg.ssh.allowedSignersFile` at `~/.ssh/allowed_signers`, which lists both public keys against the email that owns them:

```text
matej.bransky@momence.com ssh-ed25519 WORK_PUBLIC_KEY ...
matej.bransky@gmail.com   ssh-ed25519 PERSONAL_PUBLIC_KEY ...
```

The principal must equal the committer's `user.email`, otherwise `git log --show-signature` prints `No principal matched` even though the signature itself is valid. That file is only needed for local verification; GitHub verifies against the keys registered on the account.

## gh CLI

`gh` resolves its accounts from the keyring, but it only looks there for the hostnames listed in `~/.config/gh/hosts.yml`. A machine restored from this repository that is missing that file reports `You are not logged into any GitHub hosts` even though the keyring still holds both tokens, and `gh auth token --user ...` fails, which in turn breaks the `.envrc` profiles. The tracked file is therefore minimal and holds no secrets:

```yaml
github.com:
    git_protocol: https
    users:
        MatejBransky:
        MatejBransky-Momence:
    user: MatejBransky-Momence
```

The active account is work. The per-directory profiles override it through `GH_TOKEN`, and `~/.zshenv` sets the same work token as the fallback for processes that never reach an interactive shell.

`GH_TOKEN` takes precedence over the active account, so the token in the environment always decides which account `gh` and `git` use over HTTPS.

## Agent Tooling Configs

Several agents run on this machine and each keeps settings in a different place. The tracked subset is the part that changes behaviour rather than machine state, and none of it holds credentials: API keys come from the keyring or the environment, and everything sensitive lands either in `~/.t3/userdata/secrets/` or in a signed, remotely-managed file.

| Agent | Tracked | Untracked |
|---|---|---|
| Cursor CLI / `@cursor/sdk` | `~/.config/cursor/cli-config.json` | `statsig-cache.json` |
| Cursor desktop | `User/settings.json`, `User/keybindings.json` | the SQLite state, `History/`, `workspaceStorage/`, caches |
| T3 Code | `~/.t3/userdata/settings.json`, `client-settings.json`, `keybindings.json` | `secrets/`, `statev2.sqlite`, `logs/`, `worktrees/`, caches, connection catalog |
| OpenCode | everything under `~/.config/opencode/` | `service.json`, `page.png`, lockfile, `node_modules/` |
| Claude Code | nothing user-level | `~/.claude/`, `~/.claude.json`, `~/.claude-personal/` |

### Why `~/.config/cursor/cli-config.json`

This file is the one setting that decides whether agent-authored commits carry a `Co-authored-by` trailer. It is read by Cursor's own CLI and by `@cursor/sdk`, which is the runtime behind T3 Code's `cursor`/Grok Build provider. The SDK resolves it as `CURSOR_CONFIG_DIR`, else `$XDG_CONFIG_HOME/cursor/cli-config.json`, else `~/.cursor/cli-config.json`; with `XDG_CONFIG_HOME` set by `path.zsh`, the effective path is `~/.config/cursor/cli-config.json`.

The desktop app's own "commit attribution" toggles are a separate store: they live in `~/Library/Application Support/Cursor/User/globalStorage/state.vscdb` under `cursor/attributeCommitsToAgent`, and no agent runtime reads them. Turning the toggle off in the GUI therefore does not stop T3 sessions from attributing commits. `attributeCommitsToAgent` and `attributePRsToAgent` in this file are the flags that actually apply, and tracking the file is what keeps them from silently reverting to the `true` defaults when the CLI first writes it.

### Why Claude Code and OpenCode add nothing

Claude Code keeps no user-level settings file here — there is no `~/.claude/settings.json`, `CLAUDE.md` or `agents/`. Its `~/.claude/skills/` is managed by its own sync and must not be tracked. The global skills that are worth keeping live in `~/.agents/skills/`, which is tracked instead.

OpenCode's configuration is already tracked in full under `~/.config/opencode/`.

### T3 Code settings

`~/.t3/userdata/settings.json` holds the favourites, the default and fallback model selections, the enabled provider instances and the per-project run scripts; `client-settings.json` holds UI and behaviour preferences; `keybindings.json` holds the 96 overrides. All three are plain JSON with no credentials.

Machine-specific pieces deliberately stay local: `statev2.sqlite` (threads, messages), `logs/`, `worktrees/`, the usage caches, `server-runtime.json`, `environment-id`, and `connection-catalog.json`, which is an encrypted credential blob. The `secrets/` directory holds binary keys.

`settings.json` does embed a project UUID (`378fda0b-…`) for the Momence monorepo so its run scripts restore with it. That UUID is only meaningful on machines that have the project open; on a fresh machine T3 assigns a new one and the scripts need re-entering.

`desktop-settings.json` is not tracked because it is only the window bounds.

## Directory Profiles

Direnv is installed through `Brewfile` and loaded at the end of `~/.config/zsh/zshrc`. The profile files are intentionally outside Git, like the rest of the per-machine state under `~/Developer`, because direnv authorizes each of them per machine anyway:

```text
~/.envrc                         # default work profile
~/Developer/personal/.envrc      # personal override
```

The work profile is sourced before the direnv hook and reapplied when direnv unloads the last `.envrc`, so directories outside any `.envrc` ancestry (for example `/tmp`) still use work. Entering `~/Developer/personal` loads the personal override; leaving it restores work. Create the files from the snippets below and authorize each on every machine:

```bash
direnv allow ~/.envrc
direnv allow ~/Developer/personal/.envrc
```

Both profiles obtain the GitHub token from the existing `gh` keyring login and export it as both `GH_TOKEN` and `GITHUB_TOKEN`. No token is stored in `.envrc`, so the file never holds a secret and the token cannot go stale; `watch_file` on `~/.config/gh/hosts.yml` reloads the profile when the account list changes. If the keyring has no token for the profile's account, the file prints a hint instead of aborting the shell.

The work profile, `~/.envrc`:

```bash
export WORKSTATION_PROFILE=work
export GH_HOST=github.com

if command -v watch_file >/dev/null 2>&1; then
  watch_file "$HOME/.config/gh/hosts.yml"
fi

_gh_token="$(gh auth token --user MatejBransky-Momence 2>/dev/null)" || _gh_token=
if [ -n "$_gh_token" ]; then
  export GH_TOKEN="$_gh_token" GITHUB_TOKEN="$_gh_token"
else
  echo "envrc: no gh keyring token for MatejBransky-Momence; run 'gh auth login'" >&2
fi
unset _gh_token

unset CLAUDE_CONFIG_DIR
```

The personal override, `~/Developer/personal/.envrc`, is the same with `WORKSTATION_PROFILE=personal`, `MatejBransky` as the account, and `export CLAUDE_CONFIG_DIR="$HOME/.claude-personal"` instead of the `unset`.

The personal profile also selects `~/.claude-personal`. Work leaves `CLAUDE_CONFIG_DIR` unset so Claude uses its normal `~/.claude` and `~/.claude.json` layout. Cursor currently remains work-only: `CURSOR_CONFIG_DIR` separates settings but not browser authentication, so a future personal Cursor account needs its own `CURSOR_API_KEY`.

Git keeps identity, signing and SSH routing in the existing `includeIf` files. A broad work fallback appears before the specific personal rules, so scratch repositories default to work without duplicating `GIT_AUTHOR_*` variables in direnv.

`~/.zshenv` is tracked and holds no secrets. It exports `SSH_AUTH_SOCK` and reads the work GitHub token from the `gh` keyring for processes that start outside an interactive shell, where the direnv hook never runs — GUI applications, agent daemons, and the T3 worktree provisioning that fetches the base branch. It sources `~/.zshenv.local`, which is ignored by Git and holds the machine-local values: `BWS_ACCESS_TOKEN`, `MOMENCE_PROD_DB_PASS` and `HOME_ASSISTANT_WEBHOOK_ID`.

A work token written directly into `~/.zshenv` is the wrong place for it: the file is read before the shell and before direnv, so it becomes the baseline every profile has to override, and a hardcoded token goes stale the moment it is rotated. Reading the token from the keyring removes both problems.

OpenCode is personal-only. New worktrees are created under each canonical checkout's `.git/opencode-worktrees`, and the `workstation.direnv` V2 plugin loads the nearest profile for shell commands and MCP servers. For older linked worktrees outside the personal tree, the plugin resolves the canonical worktree before falling back to the home-level work profile.

Direnv affects interactive shells and processes that explicitly use `direnv exec`. GUI applications and daemons need their own launch environment; the OpenCode plugin covers OpenCode's shell and MCP processes specifically.

## Environment Variables

Most variables are set by the shell configuration, direnv, or macOS.

| Variable | Required | Purpose | Source |
|---|---:|---|---|
| `HOME` | Yes | User home directory used by all dotfiles paths | macOS |
| `PATH` | Yes | Finds Homebrew and the installed tools | macOS, Homebrew and shell setup |
| `SSH_AUTH_SOCK` | For SSH | Points Git/OpenSSH to the Bitwarden SSH agent socket | `~/.zshenv` |
| `GH_TOKEN`, `GITHUB_TOKEN` | For GitHub API access | Selected personal/work GitHub token | `.envrc` profiles and `~/.zshenv`, read from the `gh` keyring |
| `WORKSTATION_PROFILE` | Recommended | Explicit `work` or `personal` profile marker | `.envrc` profiles |
| `CLAUDE_CONFIG_DIR` | Personal Claude only | Uses `~/.claude-personal`; unset for work | `.envrc` profiles |
| `BWS_ACCESS_TOKEN` | Bitwarden Secrets Manager | Authenticates `bws` | `~/.zshenv.local`, never Git |
| `MOMENCE_PROD_DB_PASS` | Work DB helpers | Read-only production database credential | `~/.zshenv.local`, never Git |
| `HOME_ASSISTANT_WEBHOOK_ID` | Home automation | Webhook used by local helpers | `~/.zshenv.local`, never Git |
| `CURSOR_CONFIG_DIR` | Recommended | Cursor settings directory; not an authentication boundary | Local `.envrc` |
| `DEV_DB_HOST`, `DEV_DB_PORT`, `DEV_DB_USER`, `DEV_DB_NAME` | Work DB helpers | Local PostgreSQL connection settings | Work `.envrc` |
| `MOMENCE_USER_EMAIL`, `MOMENCE_USER_PASSWORD` | Work integrations only | Momence test credentials; removed in personal mode | Work shell environment, never Git |
| `EDITOR` | Recommended | Default editor; set to `nvim` | `~/.config/zsh/dev.zsh` |
| `XDG_CONFIG_HOME` | Recommended | Configuration root; set to `$HOME/.config` | `~/.config/zsh/path.zsh` |
| `PYENV_ROOT` | If using pyenv | pyenv installation path; defaults to `$HOME/.pyenv` | `~/.config/zsh/path.zsh` |
| `PNPM_HOME` | If using pnpm | pnpm executable directory; set to `$HOME/Library/pnpm` | `~/.config/zsh/dev.zsh` |
| `FZF_DEFAULT_COMMAND` | No | Default file listing command for fzf | `~/.config/zsh/dev.zsh` |
| `FZF_CTRL_T_COMMAND` | No | File listing command used by fzf `Ctrl-T` | `~/.config/zsh/dev.zsh` |
| `HOMEBREW_NO_ENV_HINTS` | No | Disables Homebrew environment hints | `~/.config/zsh/dev.zsh` |
| `OPENAI_API_BASE` | No | API endpoint used by company-specific shell helpers | `~/.config/zsh/company.zsh` |
| `OPENAI_API_KEY` | Only for API helpers | API credential for integrations that require it | Local secret manager, never Git |

`GIT_DIR`, `GIT_WORK_TREE`, `NVIM_CWD_FILE` and `LAZYGIT_NEW_DIR_FILE` are short-lived internal variables used by `cfgvim` and the Neovim/LazyGit integration. They do not need to be configured manually.

`SSH_AUTH_SOCK` must point to a running, unlocked Bitwarden SSH agent before using SSH remotes. `~/.ssh/config` sets the same socket through `IdentityAgent`, so GUI and daemon processes that inherit launchd's empty `SSH_AUTH_SOCK` still authenticate. The socket carries the key material; never replace it with a private key in this repository.

`OPENAI_API_KEY` is intentionally not stored in the repository. Set it only in the local shell, a password manager integration or another machine-local secret mechanism when a helper actually needs it.

Verify the effective configuration without printing token values:

```bash
direnv status
printf '%s\n' "$WORKSTATION_PROFILE"
gh api user --jq .login
git config --show-origin --get user.email
git config --show-origin --get core.sshCommand
git config --show-origin --get commit.gpgsign
printf '%s\n' "${CLAUDE_CONFIG_DIR-unset}" "$CURSOR_CONFIG_DIR"
cfg config --get user.name
cfg config --get user.email
cfg config --get core.sshCommand
```

`doctor.sh` checks the same ground automatically, including the resolved identity and a verified commit signature in each profile:

```bash
sh "$HOME/.config/workstation/doctor.sh"
```

## Security

Never commit:

- SSH private keys
- API keys, access tokens or passwords
- `.env` files
- Bitwarden or other credential databases
- Local permission overrides

Before the first push, review:

```bash
cfg diff --cached
cfg ls-files
```

The remote is configured as `git@github.com:MatejBransky/.dotfiles.git`. The old pre-migration `main` is preserved as `backup/pre-bare-repo-2026-08-07`.
