# dwm for Crystal

A tiling window manager for X11 with tags, tiled and floating layouts, monocle mode, and multi-monitor support. The WM and its configuration live in [src/dwm.cr](src/dwm.cr). The native bindings live in [src/x11.cr](src/x11.cr).

## 1. Install and build

You need Crystal, a C toolchain for linking, and the X11, Xrandr, and Xinerama libraries. On Ubuntu or Linux Mint, this also installs Xephyr for a nested session, dmenu for the launcher, and xterm for a terminal:

```sh
sudo apt install crystal build-essential libx11-6 libxrandr2 libxinerama1 xfonts-base \
  xinit xauth xserver-xephyr suckless-tools xterm
```

From the project directory:

```sh
mkdir -p bin
crystal build --release src/dwm.cr -o bin/dwm-crystal
```

## 2. Try it in a window

From a terminal in your graphical session, start a nested X server. Choose an unused display number if `:1` is taken.

```sh
startx "$PWD/bin/dwm-crystal" -- /usr/bin/Xephyr :1 -screen 1024x768 -nolisten tcp
```

- Click inside Xephyr. If your desktop intercepts shortcuts, press **Ctrl+Shift** to grab the keyboard and mouse. Press it again to release them.
- Press **Super+Shift+Enter** twice to open two terminals and see them tile.
- Press **Super+Shift+q** to end the nested session.

## 3. Use it as your X11 session

With Xorg installed, log in on a text console, change to the project directory, and run:

```sh
startx "$PWD/bin/dwm-crystal"
```

## Everyday shortcuts

| Shortcut | Action |
|---|---|
| Super+Shift+Enter / Super+p | Open a terminal / launch a program with dmenu |
| Super+j / Super+k | Focus the next / previous window |
| Super+1–9 / Super+Shift+1–9 | View a tag / send the selected window to it |
| Super+t / Super+f / Super+m | Select tiled / floating / monocle layout |
| Super+h / Super+l | Shrink / grow the master column |
| Super+left drag / Super+right drag | Move / resize a window |
| Super+Shift+c / Super+Shift+q | Close the selected application window / quit the WM |

## Configure

- Edit `DWM::Config` at the top of [src/dwm.cr](src/dwm.cr) for shortcuts, rules, borders, and bar settings. Rebuild and restart the WM after editing.
- The terminal defaults to `x-terminal-emulator`. To choose another, run `export DWM_TERMINAL=xterm` before starting the WM.
- For a monitor-specific rule, get the monitor name with `xrandr --listmonitors` and use it in `RULES`, for example `Rule.new(app_class: /^Firefox$/i, monitor: "DP-1")`.

## Run the checks

The integration suite starts its own Xephyr display and needs a running graphical session. On Ubuntu or Mint, install the additional test tools with `sudo apt install python3-xlib x11-xserver-utils`.

```sh
crystal tool format --check src examples
/usr/bin/python3 tests/tags_x11.py
```
