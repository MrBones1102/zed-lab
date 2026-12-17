# Zed, lab build

Our lab's build of the [Zed](https://zed.dev) editor: each upstream stable release, plus a
few features and fixes of our own.

## Download

Get the latest version from the
[Releases page](https://github.com/MrBones1102/zed-lab/releases/latest). Each release has a
Windows zip, a macOS DMG when a lab member has built one, and install steps.

The lab build runs alongside official Zed and uses the same settings, but it never updates
itself. Check the Releases page for new versions.

## What's different from official Zed

- **Python f-strings:** `!r`, `=`, format specs and `{{ }}` get their own colors.
- **SVG preview:** Ctrl+wheel or the zoom bar to zoom, drag or scroll to pan, and it stays
  sharp when zoomed in.
- **Windows terminal:** ships its own ConPTY, so mouse scrolling and selection work in
  terminal programs such as Claude Code and htop on Windows 10.

## Found a bug or have an idea?

[Open an issue](https://github.com/MrBones1102/zed-lab/issues/new/choose). If you'd like to
build it yourself, see [CONTRIBUTING.md](CONTRIBUTING.md).

## How this repo relates to Zed

This repo is separate from [zed-industries/zed](https://github.com/zed-industries/zed): issues
and pull requests here stay here. Its default branch, `lab/main`, is upstream's code plus the
lab's changes, and it's brought up to each new upstream stable release with
[`script/lab-sync.sh`](../script/lab-sync.sh) (see [SYNC.md](../SYNC.md)). Upstream's own
README is at [README.md](../README.md).
