# dwm for Crystal

A tiling window manager for X11 with tags, tiled and floating layouts, monocle mode, and multi-monitor support. The WM and its configuration live in [src/dwm.cr](src/dwm.cr). The native bindings live in [src/x11.cr](src/x11.cr).

## 1. Install and build

On Ubuntu or Linux Mint, install the build tools, X11 libraries, dmenu launcher, Alacritty terminal, and utilities for the audio keys and logout prompt.

```sh
sudo apt install crystal build-essential libx11-6 libxrandr2 libxinerama1 xfonts-base \
  suckless-tools alacritty pulseaudio-utils x11-utils
```

From the project directory:

```sh
mkdir -p bin
crystal build --release src/dwm.cr -o bin/dwm-crystal
```

## 2. Add DWM to the LightDM login screen

From the project directory, install the binary and create the X11 session entry.

```sh
sudo install -Dm755 bin/dwm-crystal /usr/local/bin/dwm-crystal
sudo tee /usr/share/xsessions/dwm-crystal.desktop >/dev/null <<'EOF'
[Desktop Entry]
Name=DWM (Crystal)
Exec=/usr/local/bin/dwm-crystal
TryExec=/usr/local/bin/dwm-crystal
Type=Application
EOF
```

Log out, choose **DWM (Crystal)** in the login screen’s session menu, and sign in. Press **Super+Enter** to open Alacritty. To return to i3, press **Super+Shift+e**, confirm logout, and select **i3** at login.

## Start from a text console (optional)

With Xorg and `xinit` installed, log in on a text console and run this from the project directory.

```sh
startx "$PWD/bin/dwm-crystal"
```

## Everyday shortcuts

| Shortcut | Action |
|---|---|
| Super+Enter / Super+d | Open Alacritty / launch a program with dmenu |
| Super+h/j/k/l or Super+Arrow | Focus the tile to the left, below, above, or right |
| Add Shift to a directional shortcut | Swap the focused tile with its neighbor in that direction |
| Super+Ctrl+j/k / Super+Ctrl+Shift+j/k | Cycle focus / swap tiles in list order, wrapping at the ends |
| Super+1–9 or Super+0 | View tag 1–9 or 10. Add Shift to send the selected window there |
| Super+minus / Super+Shift+minus | View all tags / put the selected window on all tags |
| Super+Tab / Super+Shift+Tab | Switch to the previous tag view / send the selected window there |
| Super+f / Super+Shift+Space | Toggle fullscreen / toggle floating for the selected window |
| Super+Space | Switch focus between floating and tiled windows |
| Super+t / Super+Ctrl+f / Super+m | Select tiled / floating / monocle layout |
| Super+Shift+Enter | Promote a tile to the master area |
| Super+i / Super+Ctrl+d | Increase / decrease the number of master tiles |
| Super+Ctrl+h/l | Shrink / grow the master column by 10 percentage points |
| Super+left drag / Super+right drag | Move / resize a window |
| Volume up/down, speaker mute, mic mute | Adjust volume by 10% or toggle the default output/input mute |
| Super+Shift+q / Super+Shift+e | Close the focused window / open the logout confirmation |

## Configure

- Edit `DWM::Config` at the top of [src/dwm.cr](src/dwm.cr) for shortcuts, rules, borders, and bar settings. After rebuilding, LightDM users should repeat the `sudo install` command above and log back in.
- The terminal defaults to Alacritty. To use another installed terminal, set `DWM_TERMINAL` before starting the WM (for example, `export DWM_TERMINAL=xterm`).
- For a monitor-specific rule, get the monitor name with `xrandr --listmonitors` and use it in `RULES`, for example `Rule.new(app_class: /^Firefox$/i, monitor: "DP-1")`.

## Check formatting

```sh
crystal tool format --check src
```
