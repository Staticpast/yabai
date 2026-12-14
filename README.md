[![](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE.txt)

# Yabai by Staticpast

A build of yabai that closes the layout gaps that hidden windows leave on macOS 27, with a script to build, sign and install it.

<img align="right" width="40%" src="assets/screenshot.png" alt="Upstream screenshot: two editor windows tiled side by side, with a floating terminal window on top">

yabai is a tiling window manager for macOS. It arranges windows with binary space partitioning, and it controls windows, spaces and displays from the command line.

This is the Staticpast build of [yabai](https://github.com/asmvik/yabai). Staticpast maintains it for its own Macs. It is an unofficial build. The yabai developers do not make or support it.

**Status:** based on upstream `b96339d` (3 December 2026). Tested on macOS 27.2.1, Apple Silicon, with System Integrity Protection enabled.

## How this build differs from upstream

The `staticpast` branch starts from the upstream `master` branch and adds its own changes:

- It has the macOS 27 fixes that are on upstream `master` but not in the upstream release v7.1.25.
- A window that an app hides does not leave a gap in the layout on macOS 27. A window that the app shows again goes back into the layout. This is not tested on a second display. The patch goes away when upstream has a fix.
- A busy app does not hold or drop mouse clicks. The mouse event tap runs on its own thread (upstream issue 2829).
- A window that an app restores on an inactive space at launch is tiled when you open that space (upstream issue 2833).
- Three fixes for dragged windows: windows do not overlap after a drop on another display, the drop preview does not stay on the screen, and a window keeps its tile until the drop (upstream issues 2817, 2754 and 2843). The fixes for a second display are not tested with real displays.
- A window that you create with a drag, for example from a Chrome tab, is tiled when you release the mouse button (upstream issues 2599 and 2717).
- A window with a fullscreen zoom keeps its size when a third window opens (upstream issue 2572).
- A window that leaves native fullscreen goes back to its place in the layout (upstream issue 2716). yabai tiles it when macOS shows it, not during the animation (upstream issue 2477).
- yabai detects Mission Control and App Expose on macOS 27.2.1 (upstream issue 2851). It does not detect Show Desktop.
- yabai does not start when another instance is running, also after macOS deletes the lock file in `/tmp` (upstream issue 2808).
- It has stability fixes from [Christian-SC26/yabai](https://github.com/Christian-SC26/yabai), for example for an application that is busy when yabai starts.
- `yabai -m config window_native_tabs on` keeps the native macOS tabs of a window in one tile. It is off by default.
- It is an app, `yabai.app`. macOS keeps the Accessibility permission when you upgrade it. yabai waits for the permission at the first start.
- It has a menu bar item. The item shows the layout of the space, and has a menu to change the layout, float a window, keep an app out of the layout, and report a problem. To hide it, run `yabai -m config menu_bar_icon off`. The settings window can also show yabai in the Dock.
- `yabai -m config centered_layout on` keeps windows in the center of a large display. `centered_column_width` sets the width of one column, and the same value is correct for all displays. It has no effect on a display that is not much wider than one column, for example a laptop. To change one space, for example with a shortcut, run `yabai -m space --toggle centered`. To change the width, run `yabai -m config centered_column_width +100`. `centered_height 0.85` sets the height as a part of the display.
- It has a settings window for the `config` options that work on macOS 27, so yabai can tile windows without a config file. yabai applies the settings before the config file runs, and the config file wins. If the config file sets an option with a plain `yabai -m config` command, the window changes the value in the file. If the file uses a variable, a condition or the same option two times, the window shows a lock.
- The settings window can also open an app on a space, keep an app out of the layout, and give one space its own layout and spacing. These are in the preferences of yabai, and a command in the config file for the same space wins.
- It has keyboard shortcuts for the most common commands. There are none until you select them in the settings window. If skhd runs, the window shows its file and not the shortcuts of yabai.
- It asks GitHub for the latest release one time each day, and the menu shows a new version. It does not install the version. To turn this off, use the settings window.
- `scripts/install-local.sh` builds, signs and installs yabai from a checkout.
- `mise.toml` has tasks to build, test, install and release yabai. Only a release needs mise. Run `mise tasks` to list them.
- It has its own identifier, `com.staticpast.yabai`, for the binary and the launchd service.
- It has its own version numbers, from v8.0.0. `yabai --version` prints `yabai-v8.0.0 (staticpast)`.

Each [release](https://github.com/Staticpast/yabai/releases) has a signed and notarized app.

## Requirements

- macOS 27 on Apple Silicon. This build is tested only on macOS 27.2.1 with System Integrity Protection enabled. For another macOS version, use the upstream release.
- To build from source: the Xcode Command Line Tools, and a code signing certificate in the keychain. With a stable certificate, macOS keeps the Accessibility permission between builds.

The scripting addition has no support for macOS 27. Its space functions do not work, and `yabai --load-sa` reports that the payload does not support this macOS version. Its window functions are not tested.

## Install

1. Remove the upstream version, if it is installed: run `yabai --stop-service`, `yabai --uninstall-service` and `brew uninstall yabai`, in that order. Without the first two commands, the upstream service can start this build too.
2. Remove an older version of this build, if it is installed. Versions before 8.2.0 are a plain binary, not an app:

   ```bash
   yabai --stop-service
   yabai --uninstall-service
   brew uninstall yabai # if you installed it with Homebrew
   rm -f /opt/homebrew/bin/yabai # if you did not
   ```

3. Install the latest release with [Homebrew](https://brew.sh) and start it:

   ```bash
   brew install --cask staticpast/tap/yabai
   yabai --start-service
   ```

4. Allow Yabai by Staticpast in System Settings > Privacy & Security > Accessibility. yabai starts when it has the permission.

To upgrade, run `brew upgrade --cask staticpast/tap/yabai` and `yabai --restart-service`. macOS keeps the permission.

To install without Homebrew, download `yabai-staticpast.zip` from the [latest release](https://github.com/Staticpast/yabai/releases/latest) and move `yabai.app` to the Applications folder. Link the command, then start the service:

```bash
ln -sf /Applications/yabai.app/Contents/MacOS/yabai /opt/homebrew/bin/yabai
yabai --start-service
```

If you open `yabai.app`, it starts the service. If the service runs, it shows the settings window.

## Build from source

```bash
git clone https://github.com/Staticpast/yabai.git
cd yabai
./scripts/install-local.sh
```

The script signs with the Developer ID Application certificate in the keychain and installs `/Applications/yabai.app`, with a link at `/opt/homebrew/bin/yabai`. Set `YABAI_SIGN_IDENTITY` to use another certificate.

`./scripts/build-app.sh` builds and signs `bin/yabai.app`. `./scripts/notarize-app.sh` sends the app to Apple for notarization and writes `bin/yabai-staticpast.zip`. These scripts do not install the app.

## Release

```bash
mise run ship
```

It pulls `staticpast`, runs the tests, publishes a notarized app, updates the cask in [Staticpast/homebrew-tap](https://github.com/Staticpast/homebrew-tap) and installs that app on this Mac. `mise run release` does this without the pull and the install.

`mise run ship` does not install with Homebrew. The install step stops if the Homebrew version is installed.

A release needs [mise](https://mise.jdx.dev), the [GitHub CLI](https://cli.github.com) with a login that can write to this repository, an SSH key that can push to the tap, the Developer ID Application certificate in the keychain, and a notarization profile with the name `yabai`. To make the profile, run `xcrun notarytool store-credentials yabai --team-id <team ID>` one time. It asks for an Apple ID and an app-specific password.

A commit gets one release. The tag is the version in `src/yabai.c`. Raise the version in the pull request, before the release:

- Patch, for example 8.0.1: fixes only.
- Minor, for example 8.1.0: new features.
- Major, for example 9.0.0: a change that breaks an existing `yabairc` or command.

The version does not follow the upstream version.

## Follow upstream

```bash
git remote add --no-tags upstream https://github.com/asmvik/yabai.git # first time only
git switch -c merge/upstream staticpast
git fetch upstream
git merge upstream/master
./scripts/install-local.sh
```

Open a pull request and merge it with a merge commit. Do not squash it, or the next merge has the same conflicts again. To take one fix only, use `git cherry-pick -x`.

Each upstream release changes `scripts/install.sh`, which this build does not have. If the merge has a conflict in that file, run `git rm scripts/install.sh`.

`--no-tags` keeps the upstream release tags out of this repository. After a merge, update the status line at the top of this file. Drop a change of this build when upstream has the same fix.

## Documentation

- [Commands and configuration](doc/yabai.asciidoc)
- [Upstream wiki](https://github.com/asmvik/yabai/wiki)
- [Example configuration](examples)

For more keyboard shortcuts than the settings window has, use [skhd](https://github.com/asmvik/skhd) or a similar tool.

## Bug reports

Report a problem with this build in the [issues of this repository](https://github.com/Staticpast/yabai/issues). Do not report it to upstream. If the problem is also in the upstream version, report it to [asmvik/yabai](https://github.com/asmvik/yabai/issues).

## Credits and licence

yabai is by Åsmund Vikane and the yabai contributors. To support the original project, see [asmvik on GitHub Sponsors](https://github.com/sponsors/asmvik).

yabai is under the [MIT License](LICENSE.txt). This build is a modified version. Staticpast LTD has the copyright of its changes. The commit history documents the changes.
