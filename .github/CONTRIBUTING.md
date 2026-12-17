# Contributing to the lab build

Bug reports, ideas and code are all welcome. This guide covers how changes get into the lab
build. For how to work on Zed's code itself, upstream's
[development docs](../docs/src/development.md) apply unchanged.

## Reporting bugs and suggesting features

[Open an issue](https://github.com/MrBones1102/zed-lab/issues/new/choose) using the bug or
feature form. For a bug, please check whether it also happens in official Zed from
[zed.dev](https://zed.dev/download):

- **Only in the lab build:** it's ours to fix.
- **Also in official Zed:** it's an upstream bug. It's usually best reported to
  [zed-industries/zed](https://github.com/zed-industries/zed/issues) so it's fixed for good.
  Open an issue here too if it's getting in the lab's way, and we can carry a fix until
  upstream ships one.

## Branches

| Branch | What it is |
| --- | --- |
| `lab/main` | What the lab builds and ships. Protected: changes arrive only through pull requests. |
| `feat/<name>` | A new feature. |
| `fix/<name>` | A bug fix. |
| `sync/vX.Y.Z` | A sync to an upstream release, created by `script/lab-sync.sh`. |

## Making a change

1. Get the code. `--filter=blob:none` skips old file versions, which keeps the download to
   a few GB:

   ```bash
   git clone --filter=blob:none https://github.com/MrBones1102/zed-lab.git
   cd zed-lab
   git switch -c feat/<name>
   ```

   To push branches here you need write access: ask the maintainer to add you.
2. Build and run it by following upstream's guide for your platform:
   [Windows](../docs/src/development/windows.md),
   [macOS](../docs/src/development/macos.md),
   [Linux](../docs/src/development/linux.md).
3. Make your change. **Touch as little of upstream's code as you can.** Every line the lab
   changes in an upstream file can conflict when upstream changes the same place, and those
   conflicts are fixed by hand at every sync. New files, new crates and small, contained
   edits are much cheaper to carry than changes spread across many files.
4. If you changed any file that comes from upstream, add a row for it to the conflict table
   in [SYNC.md](../SYNC.md) (step 2) saying what the lab changed and what to keep.
5. Push your branch and open a pull request into `lab/main`. The template asks what you
   changed and how you tested it.
6. One approving review is needed to merge. The branch is deleted after merging.

If `lab/main` moves on while your pull request is open, bring your branch up to date with
`git pull origin lab/main` (a merge, not a rebase, so reviewers' comments stay attached).

## Fixing a bug that's also in upstream Zed

If you can, also send the fix upstream as a pull request to
[zed-industries/zed](https://github.com/zed-industries/zed). Once a release with the upstream
fix is synced, the lab's copy can be removed and there's one less change to carry.

## Syncs and releases

The maintainer brings `lab/main` up to new upstream releases and makes the Windows release
(see [SYNC.md](../SYNC.md)). Lab members with a Mac build the macOS download for each release
(see [MAC_BUILD.md](../MAC_BUILD.md)).

## AI coding agents

The repo's `AGENTS.md` comes from upstream Zed. Its coding guidelines apply here too, but
its pull request rules (title format, the `Release Notes:` section) are for pull requests to
upstream and aren't needed here.
