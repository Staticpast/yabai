# Development

## Build from source

You need the Xcode Command Line Tools and a code signing certificate in the keychain. With a stable certificate, macOS keeps the Accessibility permission between builds.

```bash
git clone https://github.com/Staticpast/yabai.git
cd yabai
./scripts/install-local.sh
```

The script signs with the Developer ID Application certificate in the keychain and installs `/Applications/yabai.app`, with a link at `/opt/homebrew/bin/yabai`. Set `YABAI_SIGN_IDENTITY` to use another certificate.

`./scripts/build-app.sh` builds and signs `bin/yabai.app`. `./scripts/notarize-app.sh` sends the app to Apple for notarization and writes `bin/yabai-staticpast.zip`. These scripts do not install the app.

`mise.toml` has tasks to build, test, install and release. Only a release needs mise. Run `mise tasks` to list them. To run the tests, use `mise run test` or `make -C tests`.

## Source files of this build

The other files in `src` come from upstream. Keep the changes to them small, so that a merge stays easy.

| File | Content |
| --- | --- |
| `menu_bar.m` | The menu bar item, its menu and the warning icon |
| `settings_window.m` | The settings window. It shows values and sends changes |
| `settings.m` | The options of the window, and who controls each one |
| `space_settings.m` | The settings of one space from the settings file |
| `app_rules.m` | The rules for apps from the window, the menu and the settings file |
| `file_rules.m` | The rules of the settings file |
| `space_list.m` | The spaces, their numbers and their stable identifiers |
| `config_file.m` | Finds and changes an option in the config file, and finds the settings and the rules that move to the settings file |
| `shell.h` | Reads the lines of a shell script and finds the plain commands |
| `user_file.h` | Finds and writes the files in `~/.config/yabai` |
| `settings_document.m` | Reads the text of the settings file and changes it. It does not use a file |
| `settings_file.m` | Reads, writes and watches the settings file `config.toml`, and moves lines from the config file to it |
| `toml.h` | Reads a part of TOML and changes a value or a table in the text |
| `command.c` | Runs a `yabai -m` command from inside yabai |
| `saved.m` | The preferences of older versions, which the settings file takes |
| `shortcuts.m`, `shortcut_button.m` | The keyboard shortcuts |
| `overview.m` | The space overview, and its keys and drags |
| `space_gesture.c` | The swipes that switch to another space |
| `updates.m`, `about.m`, `layout_tile.m`, `app_info.h` | Updates, the About window, the layout pictures, the name and version |

Windows, spaces and views belong to the event loop thread. The menu and the windows of the app are on the main thread. Each side sends copies or events to the other side.

## Screenshots

`mise run screenshots` makes the pictures of the settings window in `assets/readme`. It shows the window for a moment behind the other windows. Run it after a change to the window.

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

This build does not have the scripting addition (`src/sa.m`, `src/sa.h` and `src/osax`). If the merge has a conflict in one of these files, run `git rm` on it. Do not take new code that needs System Integrity Protection to be off.

`--no-tags` keeps the upstream release tags out of this repository. After a merge, update the status line in [differences.md](differences.md). Drop a change of this build when upstream has the same fix.
