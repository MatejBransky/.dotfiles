#!/bin/sh
set -eu

BREWFILE="$HOME/.config/workstation/Brewfile"
failed=0

check_command() {
  if command -v "$1" >/dev/null 2>&1; then
    printf 'ok   %-18s %s\n' "$1" "$(command -v "$1")"
  else
    printf 'miss %-18s\n' "$1"
    failed=1
  fi
}

check_path() {
  if [ -e "$2" ]; then
    printf 'ok   %-18s %s\n' "$1" "$2"
  else
    printf 'miss %-18s %s\n' "$1" "$2"
    failed=1
  fi
}

if command -v brew >/dev/null 2>&1; then
  brew bundle check --file="$BREWFILE" --no-upgrade >/dev/null 2>&1 \
    && printf '%s\n' 'ok   Brewfile dependencies' \
    || { printf '%s\n' 'miss Brewfile dependencies'; failed=1; }
else
  printf '%s\n' 'miss Homebrew'
  failed=1
fi

for command_name in zsh nvim lazygit yazi rg fd fzf jq zoxide opencode node pnpm python3 gh direnv; do
  check_command "$command_name"
done

# OpenCode 2 replaced the storage schema: the session table is `session_v2` now,
# and the old v1 CLI cannot read it — `opencode run` stops with
# "Database is not empty and has no session table". `~/.zshenv` does not set
# PATH, so ~/.opencode/bin comes from ~/.zshrc only; when that directory is
# missing, PATH falls through to whatever other `opencode` exists, which here was
# a pnpm-global v1.
check_opencode() {
  if ! command -v opencode >/dev/null 2>&1; then
    return 0
  fi

  version="$(opencode --version 2>/dev/null || true)"
  case "$version" in
    *[Vv]2.* | 2.*)
      printf 'ok   %-18s %s\n' 'opencode version' "$version"
      ;;
    *)
      printf 'miss %-18s got %s, want OpenCode 2\n' \
        'opencode version' "${version:-<none>}"
      failed=1
      ;;
  esac

  # A v1 `opencode-ai` is not used today, but it is what PATH falls back to the
  # moment ~/.opencode/bin is missing — and it cannot open the v2 database.
  if [ -d "$HOME/Library/pnpm/global" ]; then
    v1="$(find "$HOME/Library/pnpm/global" -maxdepth 4 -type d -name opencode-ai 2>/dev/null | head -n 1)"
    if [ -n "$v1" ]; then
      printf 'miss %-18s v1 package present: %s\n' 'opencode v1' "$v1"
      failed=1
    else
      printf 'ok   %-18s no v1 package installed\n' 'opencode v1'
    fi
  fi
}

check_opencode

# Git identity routing and SSH key material.
check_path 'ssh config' "$HOME/.ssh/config"
check_path 'allowed signers' "$HOME/.ssh/allowed_signers"
check_path 'work public key' "$HOME/.ssh/id_pub_work"
check_path 'personal public key' "$HOME/.ssh/id_pub_personal"
check_path 'work gitconfig' "$HOME/Developer/work/.gitconfig"
check_path 'personal gitconfig' "$HOME/Developer/personal/.gitconfig"
check_path 'gh hosts.yml' "$HOME/.config/gh/hosts.yml"
check_path 'work .envrc' "$HOME/.envrc"
check_path 'personal .envrc' "$HOME/Developer/personal/.envrc"

# gh must see the keyring accounts, which it only does when hosts.yml exists.
if command -v gh >/dev/null 2>&1; then
  accounts="$(env -u GH_TOKEN -u GITHUB_TOKEN gh auth status 2>&1 || true)"
  case "$accounts" in
    *MatejBransky-Momence*) printf '%s\n' 'ok   gh keyring work account' ;;
    *) printf '%s\n' 'miss gh keyring work account'; failed=1 ;;
  esac
  case "$accounts" in
    *MatejBransky\ \(keyring\)*|*"account MatejBransky "*) printf '%s\n' 'ok   gh keyring personal account' ;;
    *) printf '%s\n' 'miss gh keyring personal account'; failed=1 ;;
  esac
fi

# The agent must hold both keys; the public-key files alone cannot sign.
if command -v ssh-add >/dev/null 2>&1; then
  agent_keys="$(ssh-add -l 2>&1 || true)"
  case "$agent_keys" in
    *personal*) printf '%s\n' 'ok   agent personal key' ;;
    *) printf '%s\n' 'miss agent personal key'; failed=1 ;;
  esac
  case "$agent_keys" in
    *Momence*) printf '%s\n' 'ok   agent work key' ;;
    *) printf '%s\n' 'miss agent work key'; failed=1 ;;
  esac
fi

# Resolve the identity the way a real repository would.
check_git_identity() {
  label=$1
  directory=$2
  wanted=$3
  scratch="$(mktemp -d "$directory/.doctor.XXXXXX")"
  git -C "$scratch" init -q .
  actual="$(git -C "$scratch" config --get user.email || true)"
  rm -rf "$scratch"
  if [ "$actual" = "$wanted" ]; then
    printf 'ok   %-18s %s\n' "$label" "$actual"
  else
    printf 'miss %-18s got %s, want %s\n' "$label" "${actual:-<none>}" "$wanted"
    failed=1
  fi
}

check_git_identity 'git work' "$HOME/Developer/work" 'matej.bransky@momence.com'
check_git_identity 'git personal' "$HOME/Developer/personal" 'matej.bransky@gmail.com'
check_git_identity 'git fallback' "${TMPDIR:-/tmp}" 'matej.bransky@momence.com'

# A commit signature must verify against allowed_signers.
check_signing() {
  label=$1
  directory=$2
  scratch="$(mktemp -d "$directory/.doctor.XXXXXX")"
  git -C "$scratch" init -q .
  printf 'x\n' >"$scratch/file"
  git -C "$scratch" add file
  if git -C "$scratch" commit -q -m doctor 2>/dev/null; then
    output="$(git -C "$scratch" log --show-signature -1 2>&1)"
    case "$output" in
      *'Good "git" signature'*) printf 'ok   %-18s verified\n' "$label" ;;
      *) printf 'miss %-18s signature did not verify\n' "$label"; failed=1 ;;
    esac
  else
    printf 'miss %-18s commit failed\n' "$label"
    failed=1
  fi
  rm -rf "$scratch"
}

check_signing 'signing work' "$HOME/Developer/work"
check_signing 'signing personal' "$HOME/Developer/personal"

# Credentials must never live in a remote URL: the URL ends up in .git/config,
# in reflogs, in error output, and in anything that copies the repository.
check_no_url_credentials() {
  bad=0
  for repo in "$HOME/.cfg" "$HOME/Developer"/*/*; do
    [ -d "$repo" ] || continue
    if [ -d "$repo/.git" ]; then
      urls="$(git -C "$repo" config --get-regexp '^remote\..*\.url$' 2>/dev/null || true)"
    elif [ -f "$repo/HEAD" ]; then
      urls="$(git --git-dir="$repo" config --get-regexp '^remote\..*\.url$' 2>/dev/null || true)"
    else
      continue
    fi
    case "$urls" in
      *https://*@*|*http://*@*)
        printf 'miss %-18s credentials embedded in a remote URL\n' 'remote urls'
        failed=1
        bad=1
        ;;
    esac
    # A token pasted into a URL also lands in the userinfo part.
    case "$urls" in
      *ghp_*|*gho_*|*ghu_*|*ghs_*|*github_pat_*)
        printf 'miss %-18s GitHub token embedded in a remote URL\n' 'remote urls'
        failed=1
        bad=1
        ;;
    esac
  done
  if [ "$bad" -eq 0 ]; then
    printf 'ok   %-18s no embedded credentials\n' 'remote urls'
  fi
}

# Machine-local secrets belong in the ignored ~/.zshenv.local, never in a
# tracked file. Catch it at commit time before it reaches a public remote.
check_secrets_untracked() {
  secrets="$HOME/.zshenv.local"
  if [ ! -f "$secrets" ]; then
    printf 'ok   %-18s no .zshenv.local\n' 'local secrets'
    return 0
  fi

  committed="$(git --git-dir="$HOME/.cfg" --work-tree="$HOME" log --all --oneline -- ".zshenv.local" 2>/dev/null || true)"
  if [ -n "$committed" ]; then
    printf 'miss %-18s .zshenv.local is tracked in git history\n' 'local secrets'
    failed=1
  else
    printf 'ok   %-18s .zshenv.local untracked\n' 'local secrets'
  fi

  if [ "$(stat -f '%A' "$secrets" 2>/dev/null || echo 000)" != '600' ]; then
    printf 'miss %-18s .zshenv.local should be mode 600\n' 'local secrets'
    failed=1
  else
    printf 'ok   %-18s .zshenv.local mode 600\n' 'local secrets'
  fi
}

check_no_url_credentials
check_secrets_untracked

if [ -d "$HOME/.cfg" ]; then
  git --git-dir="$HOME/.cfg" --work-tree="$HOME" status --short
else
  printf '%s\n' 'miss ~/.cfg bare repository'
  failed=1
fi

exit "$failed"
