# Private Fork

## Overview

This branch, `tista-main`, is the TISTA copy of the public `dotagents` repository at `https://github.com/cypher0n3/dotagents.git`, kept in the GitHub fork `TISTATechnologies/andre-dotagents`.
It follows public `main` and adds TISTA content that is never sent back to the public repository.
The fork itself is visible on GitHub, so nothing secret belongs here.
The design is specified in `docs/draft_specs/private-forks.md`.

## Branches

- `main` on `tista` is an exact copy of public `main`; nobody commits to it.
- `tista-main` is the mirror plus the private commits; machines install from it.
- Update a clone with `git pull --ff-only` on `tista-main`.
- Public work happens on a branch from `origin/main` and never on `tista-main`.

## Private Content

Private commits only add files under private-only paths and never edit a file that public `main` contains, so a merge from upstream cannot conflict.

- Private skills go in `private-skills/<name>/`; create one with `just private-skill-new <name>`.
- Private Python roots go in `.ci_scripts/extra_python_roots`.
- The sync is the GitHub workflow `.github/workflows/sync-tista-main.yml` and the local script `.private-fork/sync-local.sh`, paths public `main` never contains.
- `private-skills/tista-brand-voice/` holds the TISTA brand voice skill.

## First Pushes

The sync needs both branches to exist on `tista`, so push them once by hand:

1. Run `git fetch origin`.
2. Run `git push tista refs/remotes/origin/main:refs/heads/main`.
3. Commit on `tista-main` and run `git push tista tista-main`.

## Sync

The scheduled workflow `Sync tista-main` runs daily and on demand.
It moves `main` to public `main`, by fast-forward or by a leased reset when public `main` was rewritten, then fast-forwards or merges `main` into `tista-main` and pushes it with a plain push.
That push starts the `CI` workflow, so a synced commit is checked after it lands.
When the merge conflicts, `tista-main` is left unchanged: the public commit goes to an `upstream-sync/<date>-<sha>` branch, a pull request into `tista-main` is opened, and the run fails.
The workflow pushes with the `SYNC_TOKEN` secret, a token of a user the `main blocked` ruleset lets update `main`, with contents, pull requests and workflows write on this repository.
The parent's `Sync fork` workflow stays disabled on this fork.

### Local Sync

Until `SYNC_TOKEN` is set, the workflow skips with a notice, and `.private-fork/sync-local.sh` runs the same steps on the owner's machine with the owner's git credentials.
It works in its own clone under `~/.cache/dotagents-private-fork-sync`, reads the remotes from the `dotagents.privateFork.*` git config, and opens a conflict pull request with `gh`.

- Run `.private-fork/sync-local.sh` to sync once.
- Run `.private-fork/sync-local.sh install` to run it daily through a macOS launchd agent, and `.private-fork/sync-local.sh uninstall` to remove it.
- The log is `~/Library/Logs/dotagents-private-fork-sync.log`, and a failure posts a desktop notification.

Once `SYNC_TOKEN` is set, the workflow syncs again and the local run finds nothing to do; uninstall the agent then.

## When the Sync Fails

1. Run `git fetch tista` and `git switch tista-main`.
2. Run `git merge tista/main`.
3. Move any private edit of a shared file to a private-only path.
4. Run `just ci`, then `git push`.
5. Close the pull request the workflow opened without merging it.

## Push Guards

- The pre-push hook allows every push to the push URL of `tista` that setup recorded, and refuses private commits anywhere else.
  Rerun `just private-fork-setup` after the hook, the private URL, or the public URL changes.
- The hook compares commits, not contents: private content that you cherry-pick, rebase, or copy into a new commit passes, so review what you push.
- In a shallow clone the hook refuses every push except to the private URL; run `git fetch --unshallow tista` first.
- Push a feature branch to the public repository before merging it into `tista-main`.
  Once merged there, its commits count as private until public `main` has them, so its first public push is refused.
- `origin` keeps its push URL, because public work is pushed there from a branch of `origin/main`; the hook is the guard.
