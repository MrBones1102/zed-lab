# Keeping the lab build up to date

Run this when Zed publishes a new stable release (roughly weekly), or before cutting a
lab release. Allow an afternoon. If a sync takes longer than that, the lab patches have
drifted too far: stop and make them smaller before continuing.

All commands run in Git Bash from the repo root (`E:\GitHub\zed`).
Build commands run in PowerShell (see step 4).

## Branches

| Branch | What it is | Rule |
| --- | --- | --- |
| `lab/main` | What the lab builds and ships | Protected: changes arrive only through pull requests, merged with a merge commit. |
| `feat/<name>`, `fix/<name>` | A feature or fix in progress | Branched from `lab/main`, merged back by pull request. |
| `sync/vX.Y.Z` | One upstream sync | Created by `script/lab-sync.sh`, merged back by pull request. |

The `upstream` remote points at `zed-industries/zed`; the script adds it if it's missing.
With that remote present, the GitHub CLI defaults to upstream Zed, so run
`gh repo set-default MrBones1102/zed-lab` once per clone before using `gh pr` or `gh issue`
by hand. The lab scripts always name the repo themselves.
We follow upstream's **stable tags** (for example `v1.32.0`), not upstream `main`. Stable
tags live on upstream's release branches, not on `main`, so merging `main` would pull in
unreleased code.

Pull requests into `lab/main` can only be merged with **Create a merge commit**. Squashing a
sync would throw away its link to upstream's history, and the next sync would conflict on
everything upstream changed since.

## Files the lab owns

The lab replaces or deletes a few upstream files outright: the issue and pull request
templates, the discussion template and `.github/FUNDING.yml`. `script/lab-sync.sh` keeps the
lab's version of these whenever upstream changes them, so they never cause conflicts. They
are listed in `lab_owned` at the top of the script.

The lab's own landing page and contributing guide are new files, `.github/README.md` and
`.github/CONTRIBUTING.md`. GitHub shows them in place of upstream's root `README.md` and
`CONTRIBUTING.md`, which stay untouched.

GitHub Actions is turned off for the repo (Settings > Actions), so none of upstream's
workflows in `.github/workflows` ever run. If the lab adds a workflow of its own, turn Actions
back on and disable each upstream workflow on the Actions tab first.

## Steps

### 1. Start the sync

```bash
git switch lab/main
script/lab-sync.sh            # or: script/lab-sync.sh vX.Y.Z for a particular release
```

The script:

- pulls `lab/main` and fetches upstream's tags;
- picks the newest stable tag, and stops if `LAB_BASE.md` already names it;
- creates `sync/vX.Y.Z` and merges the tag into it;
- keeps the lab's version of the files the lab owns, and takes upstream's `Cargo.lock`;
- deletes `target\debug\incremental` (see step 4).

If nothing else conflicts, it commits the merge and says so: go to step 3.

### 2. Fix conflicts

If the script lists conflicted files, fix each one. Files the lab changes, and what to keep:

| File | Lab change | Resolve by |
| --- | --- | --- |
| `crates/grammars/src/python/highlights.scm` | f-string captures after the `(interpolation ...)` block | Take upstream's version, then re-add the lab block |
| `crates/gpui/src/svg_renderer.rs` | `ParsedSvg::size`, `render_parsed_region` | Take upstream's version, then re-add the two functions |
| `crates/svg_preview/src/svg_preview_view.rs`, `crates/svg_preview/Cargo.toml` | Zoom and pan | Keep the lab version, then apply upstream's change on top |
| `Cargo.toml` | Two `tiny-skia` lines in `[profile.dev.package]` | Take upstream's version, then re-add the two lines |

After fixing each file: `git add <file>`. When none are left: `git commit --no-edit`.

To give up and start over:

```bash
git merge --abort
git switch lab/main
git branch -D sync/vX.Y.Z
```

When a pull request adds a lab change to another upstream file, it should add a row here.

### 3. Bring unfinished branches up to date

Merged work is already part of the sync branch, so this only applies to your own
`feat/*` and `fix/*` branches that haven't been merged yet. Do it after the sync's pull
request is merged (step 6), one branch at a time, building after each:

```bash
git switch feat/<name>
git pull origin lab/main      # fix conflicts the same way as step 2, then: git commit --no-edit
git push
```

Lab members update their own open pull requests the same way.

### 4. Build

In PowerShell:

```powershell
$vs="C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools"
Import-Module "$vs\Common7\Tools\Microsoft.VisualStudio.DevShell.dll"
Enter-VsDevShell -VsInstallPath $vs -Arch amd64 -HostArch amd64 -SkipAutomaticLocation
cd E:\GitHub\zed
cargo build
```

Close any running test build first, or the build fails with "Access is denied" on `zed.exe`.

The script has already deleted Rust's incremental-compile cache, `target\debug\incremental`.
It only speeds up rebuilds, but it keeps stale entries from every version you've built, and
after a few syncs it can grow past 50 GB. The build after deleting it takes about as long
as a first build.

If the build fails on something unrelated to the lab changes, check
`docs/src/development/windows.md`: upstream sometimes raises the required Visual Studio or
Windows SDK version (see `RECON.md` for the last two times).

### 5. Run the acceptance checks

```
target\debug\zed.exe --user-data-dir C:\Users\James\zed-lab-data fixtures
```

Go through every table in `CHECKS.md` and add a row per check with today's date and the new
tag. Things to look at:

- `fixtures/fstrings.py`: `!r`, format specs and `{{ }}` keep their own colors.
- `fixtures/svg/`: zoom, pan, fit-to-view, sharp at high zoom.
- A PNG or JPEG still opens normally.
- In the terminal, the mouse wheel scrolls inside `htop` or a Claude Code session.

If a feature broke, fix it on the sync branch (or on a `fix/<name>` branch afterwards)
before releasing.

### 6. Finish and merge

```bash
script/lab-sync.sh --finish
```

This updates `LAB_BASE.md` with the new tag, commits it with your `CHECKS.md` rows, pushes the
sync branch and opens its pull request. It refuses to run if `CHECKS.md` has no new rows.

The pull request's diff contains everything upstream changed, so there's no need to read all
of it. Once it's merged (as the admin you can merge without waiting for an approval):

```bash
git switch lab/main
git pull
```

### 7. Release (optional)

If the checks pass and the lab should get this version, follow "Making a lab release"
below.

## Making a lab release

Lab releases are built from `lab/main` after a sync whose checks passed. They're tagged
`lab-v<upstream version>-<n>`, where `<n>` starts at 1 and goes up if the lab releases
again on the same upstream version (for example `lab-v1.32.0-1`, then `lab-v1.32.0-2`).

The build is a **preview-channel** build with **auto-update turned off**:

- It runs side by side with official Zed and keeps its own recent-projects history, but
  shares settings, keybindings, themes and extensions with it.
- It never updates itself. Without this, it would eventually install official Zed over
  itself and lose the lab features. Lab members get new versions from the repo's Releases
  page instead.

### 1. Build and package

In a normal PowerShell window, from the repo root (close any running Zed build first):

```powershell
.\script\lab-release.ps1 -Tag lab-vX.Y.Z-1
```

This takes 30 minutes or more. It produces
`target\lab-release\zed-lab-vX.Y.Z-1-windows-x64.zip`.

### 2. Smoke-test the zip

Unzip it somewhere outside the repo and run `Zed.exe`. Check:

- Zed menu > About Zed says "Zed Preview" and the expected version.
- Zed menu > Check for Updates does nothing. It should show a "lab build" message, but on
  Windows upstream closes that dialog immediately (see `CHECKS.md`). It must not update.
- An f-string in a Python file and an SVG preview look right.
- In the terminal, the mouse wheel scrolls inside `htop` or a Claude Code session. If it
  doesn't, `conpty.dll` is missing from the zip.
- If you use SSH remoting: connect to one server (the first connection downloads Zed's
  matching server program onto it).

### 3. Write the release notes

Create `target\lab-release\notes-lab-vX.Y.Z-1.md`. A template:

```markdown
Lab build of Zed, based on upstream vX.Y.Z.

## Lab features
- Python f-strings: `!r`, `=`, format specs and `{{ }}` get their own colors.
- SVG preview: Ctrl+wheel or the zoom bar to zoom, drag or scroll to pan, stays sharp when zoomed in.

## Install
1. Download `zed-lab-vX.Y.Z-1-windows-x64.zip` below and unzip it anywhere you like
   (for example `%LOCALAPPDATA%\Programs\Zed Lab`).
2. Run `Zed.exe`. Windows may warn that the app is unrecognized because it isn't signed:
   choose "More info" > "Run anyway".
3. Optional: add the `bin` folder to your PATH to open files with `zed` from a terminal.

It runs alongside official Zed and uses the same settings. It does not update itself:
check this page for new versions.
```

### 4. Publish

```powershell
.\script\lab-release.ps1 -Tag lab-vX.Y.Z-1 -SkipBuild -Publish
```

This tags the current `lab/main` commit and creates the release on GitHub with the zip
attached. The repo is public, so anyone can see and download the release.

### 5. macOS build

After publishing, open an issue asking a lab member with a Mac to follow `MAC_BUILD.md` for
the new tag. They build from `lab/main` (the script checks the code matches the tag) and
either upload the DMG themselves with `--upload`, or send it to you to attach:

```powershell
& "C:\Program Files\GitHub CLI\gh.exe" release upload lab-vX.Y.Z-1 <path to the .dmg> --repo MrBones1102/zed-lab
```

Then edit the release notes on GitHub to add the Mac install steps (from `MAC_BUILD.md`,
section 4: drag to Applications, then "Open Anyway").
