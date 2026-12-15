[ -f "$HOME/.vite-plus/env" ] && . "$HOME/.vite-plus/env"

export SSH_AUTH_SOCK="$HOME/.bitwarden-ssh-agent.sock"

# Machine-local secrets live outside version control.
[ -f "$HOME/.zshenv.local" ] && . "$HOME/.zshenv.local"

# Work is the default GitHub identity for processes that never reach an
# interactive shell (GUI apps, agent daemons, t3 worktree provisioning).
# Interactive shells get the per-directory profile from ~/.envrc or
# ~/Developer/personal/.envrc through direnv, which overrides this.
# The token is read from the gh keyring, not stored here, so it cannot go stale.
if [ -z "${GH_TOKEN:-}" ] && [ -z "${GITHUB_TOKEN:-}" ] && command -v gh >/dev/null 2>&1; then
  _workstation_token="$(gh auth token --user MatejBransky-Momence 2>/dev/null)" || _workstation_token=
  if [ -n "$_workstation_token" ]; then
    export GH_TOKEN="$_workstation_token"
    export GITHUB_TOKEN="$_workstation_token"
  fi
  unset _workstation_token
fi

[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
