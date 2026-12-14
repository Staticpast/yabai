# Staticpast build of yabai

This fork builds yabai for the Staticpast Macs. The `staticpast` branch is upstream `master` at `b96339d` plus the patches below.

The base is `master` and not a release tag, because the upstream release v7.1.25 does not have the macOS 27 fixes. Move to a release tag when upstream makes a release that has them.

## Patches on top of upstream

- Hidden windows on macOS 27, by Daniel Walker (`81b46ef` in bottlebrushes/yabai, upstream issue 2857). An app can hide a window and not destroy it. Upstream then keeps the tile of that window until the next space change. This patch listens for the window server notifications 815 (window shown) and 816 (window hidden or closed), and validates the active space. It does not validate the visible space of a second display. Drop it when upstream has a fix.
- `scripts/install-local.sh` builds, signs and installs yabai, and restarts the service.
- `README.md` describes this build: an unofficial build, how it differs from upstream, how to install it and where to report bugs. It keeps the credits and the licence notice of upstream.
- No `.github/FUNDING.yml`. It is for the upstream project. The README links to the upstream sponsor page.

Keep one commit per patch. Then a rebase drops a patch that upstream already has, or you drop its commit.

## Follow upstream

```bash
git switch staticpast
git fetch upstream
git rebase upstream/master
# Re-check each patch: drop it when upstream already has the fix.
./scripts/install-local.sh
git push --force-with-lease
```

After each rebase, update the base commit in this file. Update the base commit and the tested macOS version in the status line of `README.md`.

## Signing

The script signs with the Developer ID Application certificate of Staticpast. The certificate expires on 13 January 2028. macOS ties the Accessibility permission to the team and the bundle identifier, so a renewed certificate of the same team keeps the permission.
