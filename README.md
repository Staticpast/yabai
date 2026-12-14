[![](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE.txt)

# yabai (Staticpast build)

A build of yabai that closes the layout gaps that hidden windows leave on macOS 27, with a script to build, sign and install it.

<img align="right" width="40%" src="assets/screenshot.png" alt="Upstream screenshot: two editor windows tiled side by side, with a floating terminal window on top">

yabai is a tiling window manager for macOS. It arranges windows with binary space partitioning, and it controls windows, spaces and displays from the command line.

This is the Staticpast build of [yabai](https://github.com/asmvik/yabai). Staticpast maintains it for its own Macs. It is an unofficial build. The yabai developers do not make or support it.

**Status:** based on upstream `b96339d` (3 December 2026). Tested on macOS 27.2.1, Apple Silicon, with System Integrity Protection enabled.

## How this build differs from upstream

The `staticpast` branch is the upstream `master` branch with a small set of patches:

- It has the macOS 27 fixes that are on upstream `master` but not in the upstream release v7.1.25.
- A window that an app hides does not leave a gap in the layout on macOS 27. A window that the app shows again goes back into the layout. This is not tested on a second display. The patch goes away when upstream has a fix.
- A busy app does not hold or drop mouse clicks. The mouse event tap runs on its own thread (upstream issue 2829).
- A window that an app restores on an inactive space at launch is tiled when you open that space (upstream issue 2833).
- It has stability fixes from [Christian-SC26/yabai](https://github.com/Christian-SC26/yabai), for example for an application that is busy when yabai starts.
- `yabai -m config window_native_tabs on` keeps the native macOS tabs of a window in one tile. It is off by default.
- `scripts/install-local.sh` builds, signs and installs yabai from a checkout.
- `mise.toml` has tasks to build, test, install and release yabai. Only a release needs mise. Run `mise tasks` to list them.
- `yabai --version` stays the upstream release number.

Each [release](https://github.com/Staticpast/yabai/releases) has a signed binary.

## Requirements

- macOS 27 on Apple Silicon. This build is tested only on macOS 27.2.1 with System Integrity Protection enabled. For another macOS version, use the upstream release.
- To build from source: the Xcode Command Line Tools, and a code signing certificate in the keychain. With a stable certificate, macOS keeps the Accessibility permission between builds.

The scripting addition is not tested with this build.

## Install

1. Remove the Homebrew version, if it is installed: `brew uninstall yabai`.
2. Download the [latest release](https://github.com/Staticpast/yabai/releases/latest) and install it:

   ```bash
   curl -fL https://github.com/Staticpast/yabai/releases/latest/download/yabai-staticpast.tar.gz | tar -xz yabai
   install -m 755 yabai /opt/homebrew/bin/yabai
   yabai --start-service
   ```

3. Allow yabai in System Settings > Privacy & Security > Accessibility.
4. Start the service again: `yabai --restart-service`.

Use `curl`, not a browser. The binary is signed but not notarized, and macOS blocks it when a browser downloads it.

## Build from source

```bash
git clone https://github.com/Staticpast/yabai.git
cd yabai
./scripts/install-local.sh
```

The script signs with the Developer ID Application certificate in the keychain and installs to `/opt/homebrew/bin/yabai`. Set `YABAI_SIGN_IDENTITY` to use another certificate, and `YABAI_INSTALL_PATH` to use another path.

## Release

```bash
mise run ship
```

It pulls `staticpast`, runs the tests, publishes a signed release and installs that binary on this Mac. `mise run release` publishes without the pull and the install.

A release needs [mise](https://mise.jdx.dev), the [GitHub CLI](https://cli.github.com) with a login that can write to this repository, and the Developer ID Application certificate in the keychain.

A commit gets one release. The tag is the upstream version and a build number, for example `v7.1.25-staticpast.1`.

## Follow upstream

```bash
git remote add upstream https://github.com/asmvik/yabai.git # first time only
git switch staticpast
git fetch upstream
git rebase upstream/master
./scripts/install-local.sh
git push --force-with-lease
```

Keep one commit per patch, and drop a patch when upstream has the fix. After a rebase, update the status line at the top of this file.

## Documentation

The upstream documentation applies to this build:

- [Commands and configuration](https://github.com/asmvik/yabai/blob/master/doc/yabai.asciidoc)
- [Wiki](https://github.com/asmvik/yabai/wiki)
- [Example configuration](examples)

Use [skhd](https://github.com/asmvik/skhd) or a similar tool for keyboard shortcuts.

## Bug reports

Report a problem with this build in the [issues of this repository](https://github.com/Staticpast/yabai/issues). Do not report it to upstream. If the problem is also in the upstream version, report it to [asmvik/yabai](https://github.com/asmvik/yabai/issues).

## Credits and licence

yabai is by Åsmund Vikane and the yabai contributors. To support the original project, see [asmvik on GitHub Sponsors](https://github.com/sponsors/asmvik).

yabai is under the [MIT License](LICENSE.txt). This build is a modified version. The commit history documents the changes.
