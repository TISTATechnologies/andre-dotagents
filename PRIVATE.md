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
- `private-skills/tista-brand-voice/` holds the TISTA brand voice skill.

## First Pushes

The sync needs both branches to exist on `tista`, so push them once by hand:

1. Run `git fetch origin`.
2. Run `git push tista refs/remotes/origin/main:refs/heads/main`.
3. Commit on `tista-main` and run `git push tista tista-main`.

## Sync

The local runner syncs this fork daily at 07:30 from this machine, with your own git credentials, so no CI token is needed.
`just private-fork-sync install` set it up; `just private-fork-sync status` shows the schedule and the last log lines, and `just private-fork-sync run` syncs once.
It works in its own clone under `~/.cache/dotagents/private-fork-sync/`, never in this one.
It moves `main` to public `main`, by fast-forward or by a leased reset when public `main` was rewritten, then fast-forwards or merges `main` into `tista-main` and pushes it with a plain push.
That push starts the `CI` workflow, so a synced commit is checked after it lands.
When the merge conflicts, `tista-main` is left unchanged: the public commit goes to an `upstream-sync/<date>-<sha>` branch, `gh` opens a pull request into `tista-main`, and the run fails with a desktop alert.
Pushing `main` needs a user the `main blocked` ruleset lets update it.
The parent's `Sync fork` workflow stays disabled on this fork.

## When the Sync Fails

1. Run `git fetch tista` and `git switch tista-main`.
2. Run `git merge tista/main`.
3. Move any private edit of a shared file to a private-only path.
4. Run `just ci`, then `git push`.
5. Close the pull request the sync opened without merging it.

## Push Guards

- The pre-push hook allows every push to the push URL of `tista` that setup recorded, and refuses private commits anywhere else.
  Rerun `just private-fork-setup` after the hook, the private URL, or the public URL changes.
- The hook compares commits, not contents: private content that you cherry-pick, rebase, or copy into a new commit passes, so review what you push.
- In a shallow clone the hook refuses every push except to the private URL; run `git fetch --unshallow tista` first.
- Push a feature branch to the public repository before merging it into `tista-main`.
  Once merged there, its commits count as private until public `main` has them, so its first public push is refused.
- `origin` keeps its push URL, because public work is pushed there from a branch of `origin/main`; the hook is the guard.
