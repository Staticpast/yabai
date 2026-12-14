[![](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE.txt)

# Yabai by Staticpast

A tiling window manager for macOS 27, with a menu bar item and a settings window. It is an unofficial build of [yabai](https://github.com/asmvik/yabai) with fixes for macOS 27.

<img align="right" width="40%" src="assets/screenshot.png" alt="Upstream screenshot: two editor windows tiled side by side, with a floating terminal window on top">

yabai arranges windows with binary space partitioning, and it controls windows, spaces and displays from the command line. Staticpast maintains this build for its own Macs. The yabai developers do not make or support it.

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
- It has a [menu bar item](#menu-bar), a [settings window](#settings) and a [centered layout](#centered-layout) for large displays.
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

## Menu bar

The icon shows the layout of the active space. The menu can:

- Change the layout, center the windows and balance their sizes.
- Float the focused window, or keep its app out of the layout.
- Open the settings, check for updates and report a problem.

A warning icon shows that yabai needs the Accessibility permission, or that "Displays have separate Spaces" is off.

To hide the icon, run `yabai -m config menu_bar_icon off`. The settings window can also show yabai in the Dock.

yabai asks GitHub for the latest release one time each day. It tells you about a new version, but does not install it. The settings window can turn this off.

## Settings

The settings window has the `config` options that work on macOS 27. You do not need a config file to tile windows.

- yabai applies the settings before the config file runs. The config file wins.
- If the config file sets an option with a plain `yabai -m config` command, the window changes the value in the file.
- If the file uses a variable, a condition or the same option two times, the window shows a lock.
- `Apps` opens the new windows of an app on a space, or keeps the app out of the layout.
- `Layout` can give one space its own layout and spacing.
- `Shortcuts` has no shortcuts until you select them. If skhd runs, the window shows the skhd file.

Rules for window titles and signals are only in the config file.

## Centered layout

A centered layout keeps windows in the middle of a large display. One column width is correct for all displays.

```bash
yabai -m config centered_layout on
yabai -m config centered_column_width 1400 # or a change: +100, -100
yabai -m config centered_height 0.85       # a part of the display height
yabai -m space --toggle centered           # only this space
```

- The layout is as wide as its columns, up to the width of the display.
- The columns get the same width when a window opens or closes.
- The setting has no effect on a display that is less than 1.4 times as wide as one column, for example a laptop. The command for one space always has an effect.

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
