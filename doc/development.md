# Development

## Build from source

```bash
git clone https://github.com/Staticpast/yabai.git
cd yabai
./scripts/install-local.sh
```

The script signs with the Developer ID Application certificate in the keychain and installs `/Applications/yabai.app`, with a link at `/opt/homebrew/bin/yabai`. Set `YABAI_SIGN_IDENTITY` to use another certificate.

`./scripts/build-app.sh` builds and signs `bin/yabai.app`. `./scripts/notarize-app.sh` sends the app to Apple for notarization and writes `bin/yabai-staticpast.zip`. These scripts do not install the app.

To build, you need the Xcode Command Line Tools and a code signing certificate in the keychain. With a stable certificate, macOS keeps the Accessibility permission between builds.

`mise.toml` has tasks to build, test, install and release. Only a release needs mise. Run `mise tasks` to list them. To run the tests, use `mise run test` or `make -C tests`.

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

`--no-tags` keeps the upstream release tags out of this repository. After a merge, update the status line in [differences.md](differences.md). Drop a change of this build when upstream has the same fix.
