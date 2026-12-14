<div align="center">

<img src="assets/icon.png" width="128" alt="">

# Yabai by Staticpast

**A tiling window manager for macOS 27.**<br>
It arranges your windows, so you do not have to.

[Install](#install) · [Features](#features) · [Configure](#configure) · [Commands](doc/yabai.asciidoc) · [Releases](https://github.com/Staticpast/yabai/releases)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/settings-dark.png">
  <img src="assets/readme/settings-light.png" width="540" alt="The settings window, with pictures of the tiled, stacked and floating layouts, and sliders for the spacing and the centered layout">
</picture>

</div>

## Install

You need macOS 27 on Apple Silicon. You do not need to turn off System Integrity Protection.

```bash
brew install --cask staticpast/tap/yabai
yabai --start-service
```

1. Allow **Yabai by Staticpast** in System Settings > Privacy & Security > Accessibility. Yabai starts when it has the permission.
2. Choose **Tiled** in the settings window. It opens at the first start if you have no settings file and no config file.

<details>
<summary>Install without Homebrew</summary>

1. Download `yabai-staticpast.zip` from the [latest release](https://github.com/Staticpast/yabai/releases/latest).
2. Move `yabai.app` to the Applications folder and open it.
3. To use the `yabai` command, link it:

   ```bash
   ln -sf /Applications/yabai.app/Contents/MacOS/yabai /opt/homebrew/bin/yabai
   ```

</details>

<details>
<summary>Move from the original yabai, or from a version before 8.2.0</summary>

Remove the old version first. Your config file stays. Without the first two commands, the old service can start too.

```bash
yabai --stop-service
yabai --uninstall-service
brew uninstall yabai          # if you installed it with Homebrew
rm -f /opt/homebrew/bin/yabai # if you did not
```

Yabai does not have the commands that need System Integrity Protection to be off: window opacity, shadows, animations, sticky windows, picture-in-picture, scratchpads, window layers, and creating, moving or removing spaces. If your config file has them, they give an error message and the other lines still work.

If you used the scripting addition, run `sudo yabai --uninstall-sa` before the commands above. Then turn System Integrity Protection on again, and remove `yabai --load-sa` from your config file.

</details>

**Upgrade:** run `brew upgrade --cask staticpast/tap/yabai`, then `yabai --restart-service`. macOS keeps the permission.

## Features

### Layouts

- **Tiled** puts your windows side by side.
- **Stacked** puts them on top of each other.
- **Floating** does not move them.

Each space can have its own layout and spacing.

### Centered windows for large displays

One column width is correct for all your displays. A laptop uses its full width. A large display keeps the windows in the middle until they fill it.

<p align="center"><img src="assets/readme/centered.svg" width="640" alt="A laptop display is full. A large display and an ultrawide display have windows with the same column width in the center."></p>

### Rules for apps

Open an app on the same space each time, or keep it out of the layout.

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/apps-dark.png">
  <img src="assets/readme/apps-light.png" width="540" alt="The Apps tab of the settings window, with a space and a tiling choice for Calculator, Calendar and Music">
</picture>
</p>

### Menu bar

The icon shows the layout of the space. The menu changes the layout, centers or balances the windows, and floats the window that you use. It also tells you when there is a new version.

### Space overview

Hold a key, for example `⌃⌥`, to see the spaces of all displays in a grid with their windows. Use the arrow keys, press the number of a space or click a space to go to it. Drag a window to another space to move it, also to another display. Choose the key in **Settings > Advanced**. It is off until you choose one, and it does not need the Screen Recording permission.

### Shortcuts

The settings window has shortcuts for the most common commands. There are none until you choose them. If you use [skhd](https://github.com/asmvik/skhd), Yabai leaves the shortcuts to it.

## Configure

Use the settings window, the settings file, or both. The settings file is `~/.config/yabai/config.toml`:

```toml
layout = "bsp"
window_gap = 10
centered_layout = true

[space.2]
layout = "float"

[[app]]
name = "Calculator"
tile = false
space = 2

[[rule]]
app = "^(Bitwarden|NordVPN)$"
manage = false

[shortcuts]
focus_left = "ctrl-alt-left"
```

- A key before the first table is the name of a [config command](doc/yabai.asciidoc#config). It is a setting for all spaces.
- A value is text in quotes or a number. Use `true` and `false` for `on` and `off`.
- `[space.2]` has the settings of one space. The number is the place of the space in Mission Control.
- `[[app]]` is an app of the Apps tab. `name` is the full name of the app. `tile = false` keeps the app out of the layout. `space` is the space for its new windows.
- `[[rule]]` is a [rule](doc/yabai.asciidoc#rule). Each key is a key of the rule command. For `app!=`, write the key in quotes: `"app!" = "^Finder$"`.
- `[shortcuts]` has the keyboard shortcuts. A key is the name of a command, for example `focus_left`, `swap_right`, `space_next`, `toggle_float` or `wider`. A value has the modifiers `ctrl`, `alt`, `shift` and `cmd`, and then the key.
- The settings window and the menu write their changes to the file. They keep your comments and the order of the keys.
- Yabai applies a change to the file at once. If you remove a setting for all spaces, the setting keeps its value until the next start.
- Yabai reads only this part of TOML. For other syntax, for example an array, it shows the line of the error and applies nothing from the file.

For signals, conditions and other commands, add a config file. It is a shell script at `~/.config/yabai/yabairc`. It runs at the start, after Yabai applies the settings file:

```bash
yabai -m signal --add event=display_added action="yabai -m space --balance"
```

The config file wins over the settings file. A rule of the config file wins over a rule of the settings file.

The settings file can have the plain `yabai -m config` and `yabai -m rule --add` lines of the config file. Yabai moves these lines in two ways:

- When you change a setting in the window, Yabai moves the plain line for that setting to the settings file. The value then stays after the next start.
- **Move…** in the menu bar menu and in the General tab moves all plain lines at once. A notification tells you one time that the config file has such lines.

Yabai changes the config file only for a move, and keeps a copy of the old config file as `yabairc.bak`. In the window, a lock shows a setting that the config file sets with a line that is not plain. To change that setting, edit the config file and start Yabai again.

- A line is plain if it starts at the first column and has no variables, commands or conditions. A line in a block or a function, for example between `if` and `fi`, is not plain.
- A line for one space, for example `yabai -m config --space 2 layout float`, moves to the table of that space.
- A rule moves only if it is before the first rule line that is not plain. This keeps the order of the rules. A rule stays if a later rule has the same label.

Most actions are also commands, so you can use them in a script or a shortcut:

| Command | Action |
| --- | --- |
| `yabai -m window --focus east` | Focus the window on the right |
| `yabai -m window --swap west` | Swap with the window on the left |
| `yabai -m window --toggle float` | Float or tile the window |
| `yabai -m window --space next` | Send the window to the next space |
| `yabai -m space --focus south` | Go to the space below in the grid |
| `yabai -m space --balance` | Make the windows the same size |
| `yabai -m space --toggle centered` | Center the windows of this space |

See [all commands](doc/yabai.asciidoc). With the Homebrew version, you can also run `man yabai`. The [examples](examples) have a full `config.toml`, `yabairc` and `skhdrc`.

## Help

Choose **Help > Report a Problem** in the menu, or open an [issue](https://github.com/Staticpast/yabai/issues). Do not report a problem with this build to the original project.

## About this build

This is an unofficial build of [yabai](https://github.com/asmvik/yabai) by Åsmund Vikane and the yabai contributors. They do not make or support it. To support the original project, see [asmvik on GitHub Sponsors](https://github.com/sponsors/asmvik).

- [How this build differs](doc/differences.md)
- [Build, release and follow upstream](doc/development.md)

Some stability fixes come from [Christian-SC26/yabai](https://github.com/Christian-SC26/yabai).

## License

[MIT](LICENSE.txt). Copyright © 2019 Åsmund Vikane. Changes by Staticpast are copyright © 2026 Staticpast LTD.
