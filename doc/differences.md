# How this build differs from yabai

**Status:** based on upstream `b96339d` (3 December 2026). Tested on macOS 27.2.1, Apple Silicon, with System Integrity Protection enabled.

The `staticpast` branch starts from the `master` branch of [asmvik/yabai](https://github.com/asmvik/yabai) ("upstream"). The [README](../README.md) describes the app, the menu bar item, the settings window and the centered layout. This page lists the other changes.

- It does not have the scripting addition, or the commands that need System Integrity Protection to be off. These commands give an error message, and the query output does not have `scratchpad`:
  - Options: `window_opacity`, `window_opacity_duration`, `active_window_opacity`, `normal_window_opacity`, `window_animation_duration`, `window_animation_easing` and `window_shadow`.
  - Windows: `--opacity`, `--sub-layer`, `--raise`, `--lower`, `--scratchpad`, and `--toggle` with `sticky`, `shadow`, `pip` or a scratchpad label.
  - Spaces: `--create`, `--destroy`, `--move`, `--display`, and `--swap` on one display. Also `display --space`.
  - Rules: `opacity`, `sticky`, `sub-layer` and `scratchpad`. The other parts of the rule still apply.
- It has the macOS 27 fixes that are on upstream `master` but not in the upstream release v7.1.25.
- A window that an app hides does not leave a gap in the layout on macOS 27. A window that the app shows again goes back into the layout. This is not tested on a second display. The patch goes away when upstream has a fix.
- A busy app does not hold or drop mouse clicks. The mouse event tap runs on its own thread (upstream issue 2829).
- A window that an app restores on an inactive space at launch is tiled when you open that space (upstream issue 2833).
- Three fixes for dragged windows: windows do not overlap after a drop on another display, the drop preview does not stay on the screen, and a window keeps its tile until the drop (upstream issues 2817, 2754 and 2843). The fixes for a second display are not tested with real displays.
- A window that you create with a drag, for example from a Chrome tab, is tiled when you release the mouse button (upstream issues 2599 and 2717).
- A stack can have more than 32 windows (upstream issue 2761).
- `--toggle native-fullscreen` gives an error after 3 seconds if the space of the window does not become active. It does not block yabai (upstream issue 2865).
- A window that opens while its app is busy is tracked when the app answers again (upstream issue 2860).
- `focus_follows_mouse` stays on when an app quits with an open menu (upstream issue 2834).
- The queries give the correct frame for a window that moved while its app was hidden, and the correct `is-visible` for a window with `has-ax-reference: false` (upstream issues 2862 and 2863).
- The drop preview shows a stack on a space with the stack layout (upstream issue 2840).
- A window with a fullscreen zoom keeps its size when a third window opens (upstream issue 2572).
- A window that leaves native fullscreen goes back to its place in the layout (upstream issue 2716). yabai tiles it when macOS shows it, not during the animation (upstream issue 2477).
- `yabai -m space --focus` works on macOS 27 with System Integrity Protection enabled. The fix comes from [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher).
- The spaces of a display are in a grid, so a `SPACE_SEL` can be `north`, `east`, `south` or `west`. `space_grid_columns` sets the number of spaces in one row.
- yabai detects Mission Control and App Expose on macOS 27.2.1 (upstream issue 2851). It does not detect Show Desktop.
- yabai does not start when another instance is running, also after macOS deletes the lock file in `/tmp` (upstream issue 2808).
- The other rules keep their order when a rule is removed. The last rule that matches a window wins, so the order is important.
- It has stability fixes from [Christian-SC26/yabai](https://github.com/Christian-SC26/yabai), for example for an application that is busy when yabai starts.
- `yabai -m config window_native_tabs on` keeps the native macOS tabs of a window in one tile. It is off by default.
- It has its own identifier, `com.staticpast.yabai`, for the binary and the launchd service.
- It has its own version numbers, from v8.0.0. `yabai --version` prints `yabai-v8.0.0 (staticpast)`.
