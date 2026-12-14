#!/usr/bin/env bash
# Sync this fork from public main on this machine, with the user's own git
# credentials; see PRIVATE.md. It runs the same steps as the Sync tista-main
# workflow, which skips itself until the SYNC_TOKEN secret exists, because no
# token built into GitHub Actions may push an upstream workflow change.
#
# Usage:
#   sync-local.sh            sync once
#   sync-local.sh install    run it daily through a launchd agent (macOS)
#   sync-local.sh uninstall  remove that agent
#
# The sync works in its own clone under ${XDG_CACHE_HOME:-~/.cache}, so it
# never touches the checkout it is run from. The remotes and the private
# branch come from the dotagents.privateFork.* git config that
# `just private-fork-setup` records in that checkout.
#
# - main on the private remote mirrors public main: fast-forward, or a leased
#   reset when public main was rewritten.
# - The private branch takes main by fast-forward or merge, never by rebase,
#   and is pushed plainly, so Git refuses the push if it moved during the run.
# - A merge conflict leaves the private branch alone: public main goes to an
#   upstream-sync/<date>-<sha> branch with a pull request into the private
#   branch, and the script fails.

set -euo pipefail

label=com.dotagents.private-fork-sync
script=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")
checkout=$(git -C "$(dirname "$script")" rev-parse --show-toplevel)
plist="$HOME/Library/LaunchAgents/${label}.plist"
log="$HOME/Library/Logs/dotagents-private-fork-sync.log"

config() {
  git -C "$checkout" config --get "dotagents.privateFork.$1" ||
    { echo "Missing dotagents.privateFork.$1; run just private-fork-setup." >&2; exit 1; }
}

notify() {
  if command -v osascript >/dev/null; then
    osascript -e "display notification \"$1\" with title \"dotagents sync\"" || true
  fi
}

install_agent() {
  mkdir -p "$(dirname "$plist")" "$(dirname "$log")"
  cat >"$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${label}</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>${script}</string></array>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin</string></dict>
  <key>StartCalendarInterval</key>
  <dict><key>Hour</key><integer>8</integer><key>Minute</key><integer>15</integer></dict>
  <key>StandardOutPath</key><string>${log}</string>
  <key>StandardErrorPath</key><string>${log}</string>
</dict>
</plist>
PLIST
  launchctl bootout "gui/$(id -u)/${label}" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$plist"
  echo "Installed ${label}: daily at 08:15, or on wake if that time was missed. Log: ${log}"
}

uninstall_agent() {
  launchctl bootout "gui/$(id -u)/${label}" 2>/dev/null || true
  rm -f "$plist"
  echo "Removed ${label}."
}

sync() {
  local remote_name branch private_url public_url work upstream short
  local mirror_before private_before sync_branch repo
  remote_name=$(config remote)
  branch=$(config branch)
  private_url=$(config privateurl)
  public_url=$(config publicurl)
  work="${XDG_CACHE_HOME:-$HOME/.cache}/dotagents-private-fork-sync"

  echo "== $(date '+%Y-%m-%d %H:%M:%S') sync ${branch} on ${remote_name}"
  if [ ! -d "$work/.git" ]; then
    git clone --quiet --no-checkout "$private_url" "$work"
  fi
  cd "$work"
  git remote set-url origin "$private_url"

  git fetch --quiet --no-tags "$public_url" main
  upstream=$(git rev-parse FETCH_HEAD)
  short=${upstream:0:7}
  mirror_before=$(git ls-remote origin refs/heads/main | cut -f1)
  private_before=$(git ls-remote origin "refs/heads/${branch}" | cut -f1)
  if [ -z "$mirror_before" ] || [ -z "$private_before" ]; then
    echo "main and ${branch} must exist on ${private_url}; see First Pushes in PRIVATE.md." >&2
    exit 1
  fi
  git fetch --quiet --no-tags origin main "$branch"
  git checkout --quiet --force -B "$branch" "$private_before"

  # 1. The mirror follows public main exactly.
  if [ "$mirror_before" = "$upstream" ]; then
    echo "main is already at ${short}."
  elif git merge-base --is-ancestor "$mirror_before" "$upstream"; then
    git push --quiet origin "${upstream}:refs/heads/main"
    echo "Fast-forwarded main to ${short}."
  else
    git push --quiet --force-with-lease="refs/heads/main:${mirror_before}" origin "${upstream}:refs/heads/main"
    echo "Public main was rewritten; reset the mirror to ${short} with a lease."
  fi

  # 2. The private branch takes the mirror by fast-forward or merge.
  if git merge-base --is-ancestor "$upstream" HEAD; then
    echo "${branch} already contains ${short}; nothing to push."
    return 0
  fi
  if ! git merge --quiet --no-edit -m "Merge public main ${short} into ${branch}" "$upstream"; then
    git merge --abort
    sync_branch="upstream-sync/$(date -u +%Y-%m-%d)-${short}"
    if git ls-remote --exit-code origin "refs/heads/${sync_branch}" >/dev/null; then
      echo "${sync_branch} already exists from an earlier run; no second pull request."
    else
      git push --quiet origin "${upstream}:refs/heads/${sync_branch}"
      repo=${private_url#*github.com[:/]}
      repo=${repo%.git}
      gh pr create --repo "$repo" --base "$branch" --head "$sync_branch" \
        --title "Merge public main ${short} into ${branch}" \
        --body "The local merge of public main ${short} into ${branch} conflicts, so ${branch} was not changed. A private commit edits a shared file. Follow When the Sync Fails in PRIVATE.md, then close this pull request."
    fi
    failure="Merging public main ${short} into ${branch} conflicts; a pull request is open."
    echo "$failure" >&2
    exit 1
  fi

  # 3. A plain push: Git refuses it if the private branch moved during the run.
  git push --quiet origin "HEAD:refs/heads/${branch}"
  echo "Merged main ${short} into ${branch}."
}

failure="The sync failed; see ${log}."
on_exit() {
  local status=$?
  if [ "$status" -ne 0 ]; then
    notify "$failure"
  fi
}

case "${1:-sync}" in
  sync)
    trap on_exit EXIT
    sync
    ;;
  install) install_agent ;;
  uninstall) uninstall_agent ;;
  *) echo "Usage: $(basename "$0") [sync|install|uninstall]" >&2; exit 2 ;;
esac
