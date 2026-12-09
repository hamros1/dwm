"""Run with /usr/bin/python3 tests/tags_x11.py (Xephyr, xauth, xrandr, xsetroot, python3-xlib)."""

import argparse
import os
import secrets
import subprocess
import tempfile
import time
from contextlib import ExitStack, closing, contextmanager, suppress
from pathlib import Path

from Xlib import X, XK, Xatom, Xutil, display, error
from Xlib.ext import xinput, xtest
from Xlib.protocol import event


@contextmanager
def running(args, **options):
    with subprocess.Popen(args, **options) as process:
        try:
            yield process
        finally:
            process.terminate()
            process.wait(timeout=5)


def wait_for(description, check, *, snapshot=None):
    deadline = time.monotonic() + 5
    while not (result := check()):
        if time.monotonic() >= deadline:
            details = f"\n{snapshot()}" if snapshot else ""
            raise AssertionError(description + details)
        time.sleep(0.01)
    return result


def protocol_messages(conn, protocol):
    wm_protocols = conn.intern_atom("WM_PROTOCOLS")
    events = (conn.next_event() for _ in range(conn.pending_events()))
    return [e for e in events if e.type == X.ClientMessage and e.client_type == wm_protocols and
            e.data[0] == 32 and e.data[1][0] == protocol]


def check_click_focus(conn, first, shortcut):
    root = conn.screen().root
    second = mapped_window(conn)
    field = second.create_window(5, 5, 50, 40, 0, X.CopyFromParent,
                                 event_mask=X.ButtonPressMask | X.ButtonReleaseMask)
    field.map()
    x, y, _, _ = rect(second)
    xtest.fake_input(conn, X.MotionNotify, root=root, x=x + 15, y=y + 15)
    shortcut("j")
    wait_for("keyboard focus leaves the pointer behind", lambda: conn.get_input_focus().focus == first)
    for kind in (X.ButtonPress, X.ButtonRelease):
        xtest.fake_input(conn, kind, 1)
    conn.sync()
    wait_for("ordinary click focuses the window under the stationary pointer",
             lambda: conn.get_input_focus().focus == second)
    clicks = []

    def released():
        for _ in range(conn.pending_events()):
            e = conn.next_event()
            if e.type in (X.ButtonPress, X.ButtonRelease) and e.window == field:
                clicks.append((e.type, e.detail))
        return (X.ButtonRelease, 1) in clicks

    wait_for("application child receives the replayed click", released)
    assert clicks == [(X.ButtonPress, 1), (X.ButtonRelease, 1)]
    colors = conn.screen().default_colormap
    assert border_pixel(conn, second) == colors.alloc_named_color("#005577").pixel
    assert border_pixel(conn, first) == colors.alloc_named_color("#444444").pixel
    second.destroy()
    wait_for("survivor regains focus", lambda: conn.get_input_focus().focus == first)


def check_focus_models(conn, passive, shortcut):
    root = conn.screen().root
    take_focus = conn.intern_atom("WM_TAKE_FOCUS")
    xtest.fake_input(conn, X.MotionNotify, root=root, x=2, y=2)
    window = root.create_window(20, 50, 180, 90, 0, X.CopyFromParent,
                                event_mask=X.KeyPressMask)
    field = window.create_window(4, 4, 30, 20, 0, X.CopyFromParent,
                                 event_mask=X.KeyPressMask)
    field.map()

    def focused():
        return conn.get_input_focus().focus

    def offer():
        messages = wait_for("timestamped WM_TAKE_FOCUS", lambda: protocol_messages(conn, take_focus))
        assert len(messages) == 1 and messages[0].window == window
        stamp = messages[0].data[1][1]
        assert stamp != X.CurrentTime
        return stamp

    # Passive: direct focus only. A map request has no timestamp of its own.
    window.set_wm_hints(flags=Xutil.InputHint, input=1)
    window.map()
    wait_for("passive window gets direct focus", lambda: focused() == window)
    assert not protocol_messages(conn, take_focus)
    other_field = passive.create_window(1, 1, 10, 10, 0, X.CopyFromParent)
    other_field.map()
    other_field.set_input_focus(X.RevertToParent, X.CurrentTime)
    conn.sync()
    wait_for("passive client regains focus from a different application's child", lambda: focused() == window)
    other_field.destroy()

    # Locally active: direct focus plus an offer. The child accepts actual keystrokes.
    window.set_wm_protocols([take_focus])
    stamp = offer()
    assert focused() == window
    field.set_input_focus(X.RevertToParent, stamp)
    wait_for("locally active child gets focus", lambda: focused() == field)
    key = conn.keysym_to_keycode(XK.string_to_keysym("a"))
    xtest.fake_input(conn, X.KeyPress, key)
    xtest.fake_input(conn, X.KeyRelease, key)
    conn.sync()
    assert any(e.type == X.KeyPress and e.window == field and e.detail == key
               for e in [conn.next_event() for _ in range(conn.pending_events())])

    # Globally active: an offer alone lets the application choose a field.
    window.set_wm_hints(flags=Xutil.InputHint, input=0)
    stamp = offer()
    neutral = focused()
    assert neutral not in (root, window, field, passive)
    field.set_input_focus(X.RevertToParent, stamp)
    wait_for("globally active child accepts focus", lambda: focused() == field)
    passive.set_input_focus(X.RevertToParent, X.CurrentTime)
    conn.sync()
    stamp = offer()
    assert focused() == neutral
    field.set_input_focus(X.RevertToParent, stamp)
    wait_for("globally active client can accept the recovery offer", lambda: focused() == field)
    shortcut("j")
    wait_for("switch back to passive client", lambda: focused() == passive)
    shortcut("k")
    offer()
    assert focused() == neutral  # The client may decline this offer.

    # No input: still selected for WM commands, even with the pointer inside it.
    window.delete_property(conn.intern_atom("WM_PROTOCOLS"))
    shortcut("j")
    wait_for("focus cycle away from output-only client", lambda: focused() == passive)
    shortcut("k")
    wait_for("output-only window skips direct focus", lambda: focused() == neutral)
    g = window.get_geometry()
    xtest.fake_input(conn, X.MotionNotify, root=root, x=g.x + 10, y=g.y + 10)
    xtest.fake_input(conn, X.KeyPress, key)
    xtest.fake_input(conn, X.KeyRelease, key)
    conn.sync()
    events = [conn.next_event() for _ in range(conn.pending_events())]
    assert not any(e.type == X.KeyPress or e.type == X.ClientMessage for e in events)
    shortcut("Shift_L", "2")
    wait_for("output-only selection can be retagged", lambda:
             window.get_attributes().map_state == X.IsUnmapped and focused() == passive)
    # Missing input hint defaults to passive, including changes made on a hidden tag.
    window.delete_property(Xatom.WM_HINTS)
    shortcut("2")
    wait_for("removed input hint restores direct focus", lambda: focused() == window)
    window.destroy()
    shortcut("1")
    wait_for("original passive client restored", lambda: focused() == passive)


def check_close(conn, first, second, shortcut):
    root = conn.screen().root
    protocols = conn.intern_atom("WM_PROTOCOLS")
    delete = conn.intern_atom("WM_DELETE_WINDOW")

    def messages():
        return protocol_messages(conn, delete)

    second.set_wm_protocols([delete])
    original_tiles = rect(first), rect(second)
    for _ in range(2):
        shortcut("Shift_L", "c")
        received = wait_for("client close request", messages)
        assert len(received) == 1
        request = received[0]
        assert request.window == second and request.client_type == protocols
        bits, data = request.data
        assert bits == 32 and data[0] == delete and data[1] != X.CurrentTime
        assert conn.get_input_focus().focus == second
        assert (rect(first), rect(second)) == original_tiles
        assert all(w.get_attributes().map_state == X.IsViewable for w in (first, second))
        # Ignoring the first message simulates cancelling the close dialog.

    second.destroy()
    conn.sync()
    screen = root.get_geometry()
    top = original_tiles[0][1]
    def survivor_refocused():
        return conn.get_input_focus().focus == first and rect(first, outer=True) == (0, top, screen.width, screen.height - top)

    wait_for("accepted close to retile and focus the survivor", survivor_refocused)
    assert not messages()

    # Only the disposable connection should lose its windows.
    app = display.Display(conn.get_display_name())
    try:
        sibling = mapped_window(app)
        target = mapped_window(app)
        target.set_wm_protocols([conn.intern_atom("WM_TAKE_FOCUS")])
        app.sync()
        shortcut("Shift_L", "c")
        wait_for("force close removes both application windows", lambda:
                 {sibling.id, target.id}.isdisjoint(w.id for w in root.query_tree().children))
        wait_for("force close to retile and focus the survivor", survivor_refocused)
    finally:
        with suppress(error.ConnectionClosedError):
            app.close()


def check_dialogs(conn, owner, sibling, shortcut):
    root = conn.screen().root

    def open_dialog(parent):
        win = root.create_window(0, 0, 180, 90, 2, X.CopyFromParent)
        win.set_wm_transient_for(parent)
        win.map()
        conn.sync()
        return win

    def centered(win, parent, width, height):
        x, y, w, h = rect(parent, outer=True)
        _, _, dw, dh = rect(win, outer=True)
        return rect(win) == (x + (w - dw) // 2, y + (h - dh) // 2, width, height)

    def focused():
        return conn.get_input_focus().focus

    def visible(win):
        return win.get_attributes().map_state == X.IsViewable

    tiles = rect(owner), rect(sibling)
    dialog = open_dialog(owner)
    wait_for("dialog centered above its owner", lambda: focused() == dialog and centered(dialog, owner, 180, 90))
    stacking = root.query_tree().children
    assert stacking.index(dialog) > stacking.index(owner)
    assert (rect(owner), rect(sibling)) == tiles
    shortcut("Control_L", "Shift_L", "5")
    shortcut("5")
    wait_for("dialog and owner to share the added tag", lambda:
             focused() == dialog and visible(owner) and visible(dialog) and not visible(sibling))
    shortcut("Tab")
    wait_for("dialog family to return to the original view", lambda: visible(sibling) and focused() == dialog)
    dialog.configure(width=204)
    wait_for("requested width with retained height", lambda: centered(dialog, owner, 204, 90))
    dialog.configure(width=2000, height=2000)
    top = tiles[0][1]
    wait_for("oversized dialog to fit below bar", lambda: rect(dialog, outer=True) ==
             (0, top, root.get_geometry().width, root.get_geometry().height - top))
    dialog.destroy()
    conn.sync()
    wait_for("dismissal to focus owner instead of master", lambda: focused() == owner)
    assert (rect(owner), rect(sibling)) == tiles

    # A dialog opened for a hidden owner stays with its owner on that tag.
    shortcut("Shift_L", "2")
    wait_for("owner to move away", lambda: not visible(owner) and focused() == sibling)
    dialog = open_dialog(owner)
    shortcut("2")
    wait_for("hidden dialog to follow owner", lambda: visible(dialog) and centered(dialog, owner, 180, 90))
    assert focused() == dialog and not visible(sibling)
    # A mapped client can acquire an owner after it has already opened its own dialog.
    shortcut("1")
    late = mapped_window(conn)
    nested = open_dialog(late)
    wait_for("nested dialog selected", lambda: focused() == nested)
    late.set_wm_transient_for(owner)
    wait_for("late owner's hidden tag applies to the whole branch", lambda:
             not visible(late) and not visible(nested) and focused() == sibling)
    shortcut("2")
    wait_for("late dialog centered with nested dialog above it", lambda:
             centered(late, owner, 30, 30) and centered(nested, late, 180, 90)
             and root.query_tree().children.index(nested) > root.query_tree().children.index(late))
    late.set_wm_transient_for(nested)  # Reject a cycle inside an already nested family.
    late.configure(width=60)
    wait_for("cycle leaves previous owner intact", lambda: centered(late, owner, 60, 30))
    late.set_wm_transient_for(sibling)
    wait_for("replacement owner moves the branch to tag one", lambda: not visible(late) and not visible(nested))
    shortcut("1")
    wait_for("replacement owner centers the dialog", lambda: visible(late) and centered(late, sibling, 60, 30))
    late.delete_property(Xatom.WM_TRANSIENT_FOR)
    wait_for("removing the hint returns the client to tiling", lambda: rect(late)[2] > 60 and visible(nested))
    nested.destroy()
    late.destroy()
    shortcut("2")
    wait_for("original dialog selected again", lambda: focused() == dialog)
    shortcut("Shift_L", "1")
    wait_for("retagging the dialog to move its family", lambda: not visible(dialog) and not visible(owner))
    shortcut("1")
    wait_for("retagged dialog to return above owner", lambda: visible(owner) and centered(dialog, owner, 180, 90))
    dialog.unmap()
    conn.sync()
    wait_for("withdrawing dialog to restore owner focus", lambda: focused() == owner)
    dialog.destroy()
    sibling.destroy()
    conn.sync()
    wait_for("owner to fill work area", lambda: rect(owner, outer=True)[2] == root.get_geometry().width)


def size_hints(win, minimum, maximum):
    win.set_wm_normal_hints(flags=Xutil.PMinSize | Xutil.PMaxSize,
                            min_width=minimum[0], min_height=minimum[1],
                            max_width=maximum[0], max_height=maximum[1])


def hinted_windows(conn):
    root = conn.screen().root
    fixed = root.create_window(50, 70, 40, 35, 2, X.CopyFromParent)
    size_hints(fixed, (140, 80), (140, 80))
    dialog = root.create_window(90, 110, 125, 65, 1, X.CopyFromParent)
    window_type = conn.intern_atom("_NET_WM_WINDOW_TYPE")
    dialog_type = conn.intern_atom("_NET_WM_WINDOW_TYPE_DIALOG")
    # Unknown types may precede the dialog fallback.
    dialog.change_property(window_type, Xatom.ATOM, 32, [conn.intern_atom("_TEST_WINDOW_TYPE"), dialog_type])
    fixed.map()
    dialog.map()
    conn.sync()
    return fixed, dialog


def rect(win, *, outer=False):
    g = win.get_geometry()
    edges = 2 * g.border_width if outer else 0
    return g.x, g.y, g.width + edges, g.height + edges


def border_pixel(conn, win):
    x, y, _, _ = rect(win)
    sample = conn.screen().root.get_image(x, y, 1, 1, X.ZPixmap, 0xffffffff)
    order = "little" if conn.display.info.image_byte_order == X.LSBFirst else "big"
    return int.from_bytes(sample.data, order)


def focus_snapshot(conn, **windows):
    root = conn.screen().root
    pointer = root.query_pointer()
    lines = [f"focus={conn.get_input_focus().focus} pointer=({pointer.root_x}, {pointer.root_y}) "
             f"modifiers={pointer.mask:#x}"]
    for label, win in windows.items():
        lines.append(f"{label}={win} geometry={rect(win)} map_state={win.get_attributes().map_state}")
    for bar in root.query_tree().children:
        if bar.get_wm_name() == "dwm tag bar" and bar.get_attributes().map_state == X.IsViewable:
            background = bar.get_image(rect(bar)[2] - 1, 1, 1, 1, X.ZPixmap, 0xffffffff).data
            # The stock configuration has nine 28-pixel tag cells on these test monitors.
            tags = [i + 1 for i in range(9)
                    if bar.get_image(28 * i + 1, 1, 1, 1, X.ZPixmap, 0xffffffff).data != background]
            lines.append(f"bar={rect(bar)} selected_tags={tags}")
    return "\n".join(lines)


def isolate_xephyr_input(conn):
    # Keep host pointer movement and keystrokes out of this nested test server.
    # XTEST has its own devices and continues to exercise normal X11 event delivery.
    conn.xinput_query_version()
    enabled = conn.intern_atom("Device Enabled")
    for device in conn.xinput_query_device(xinput.AllDevices).devices:
        if device.name in ("Xephyr virtual mouse", "Xephyr virtual keyboard"):
            conn.xinput_change_device_property(device.deviceid, enabled, Xatom.INTEGER, X.PropModeReplace, (8, [0]))
    conn.sync()


def check_hints(conn, tile, shortcut):
    full = rect(tile)
    fixed, dialog = hinted_windows(conn)
    window_type = conn.intern_atom("_NET_WM_WINDOW_TYPE")
    dialog_type = conn.intern_atom("_NET_WM_WINDOW_TYPE_DIALOG")
    wait_for("new fixed-size client and parentless dialog to float", lambda:
             rect(fixed) == (50, 70, 140, 80) and rect(dialog) == (90, 110, 125, 65) and rect(tile) == full)
    fixed.configure(x=75, width=190, height=45)
    wait_for("floating move to honor fixed dimensions", lambda: rect(fixed) == (75, 70, 140, 80))
    size_hints(fixed, (165, 90), (165, 90))
    wait_for("new fixed dimensions", lambda: rect(fixed) == (75, 70, 165, 90))
    size_hints(fixed, (165, 50), (165, 90))
    wait_for("a client resizable on one axis to tile again", lambda: rect(tile)[2] < full[2])
    dialog.delete_property(window_type)
    wait_for("former dialog to take master tile", lambda: rect(dialog)[0] == 0 and rect(fixed)[0] > 0)
    size_hints(dialog, (110, 60), (110, 60))
    wait_for("size hints added after mapping", lambda: rect(dialog) == (90, 110, 110, 60))
    dialog.change_property(window_type, Xatom.ATOM, 32, [dialog_type])
    dialog.delete_property(Xatom.WM_NORMAL_HINTS)
    wait_for("remaining dialog hint to preserve floating", lambda: rect(dialog) == (90, 110, 125, 65))
    dialog.change_property(window_type, Xatom.CARDINAL, 32, [dialog_type])
    wait_for("wrong property type to be ignored", lambda: rect(dialog)[0] == 0 and rect(fixed)[0] > 0)

    shortcut("Shift_L", "space")
    wait_for("manual floating", lambda: rect(dialog) == (90, 110, 125, 65),
             snapshot=lambda: focus_snapshot(conn, dialog=dialog, fixed=fixed, tile=tile))
    size_hints(dialog, (120, 45), (120, 45))
    wait_for("fixed hint on manually floated window", lambda: rect(dialog)[2:] == (120, 45))
    dialog.delete_property(Xatom.WM_NORMAL_HINTS)
    wait_for("manual floating to survive hint deletion", lambda: rect(dialog) == (90, 110, 125, 65))
    fixed.destroy()
    dialog.destroy()
    conn.sync()
    wait_for("only original tile remains", lambda: rect(tile) == full and conn.get_input_focus().focus == tile)

    # A terminal with base padding and a character grid gets whole rows and columns.
    grid = conn.screen().root.create_window(80, 95, 173, 101, 2, X.CopyFromParent)
    grid.set_wm_normal_hints(flags=Xutil.PBaseSize | Xutil.PResizeInc, base_width=4, base_height=6,
                             width_inc=8, height_inc=16)
    grid.map()
    wait_for("tile obeys character grid", lambda: conn.get_input_focus().focus == grid
             and (rect(grid)[2] - 4) % 8 == 0 and (rect(grid)[3] - 6) % 16 == 0)
    shortcut("Shift_L", "space")
    wait_for("floating window uses saved request and excludes borders from grid",
             lambda: rect(grid) == (80, 95, 172, 86))
    grid.configure(width=217, height=119)
    wait_for("floating ConfigureRequest uses character grid", lambda: rect(grid)[2:] == (212, 118))
    grid.set_wm_normal_hints(flags=Xutil.PAspect | Xutil.PBaseSize, min_aspect=(2, 1), max_aspect=(2, 1),
                             base_width=17, base_height=19)
    wait_for("aspect excludes explicit base padding", lambda: rect(grid)[2:] == (217, 119))
    grid.configure(width=117, height=119)
    wait_for("narrow window honors minimum aspect", lambda: rect(grid)[2:] == (117, 69))
    grid.configure(width=317, height=119)
    wait_for("wide window honors maximum aspect", lambda: rect(grid)[2:] == (217, 119))
    grid.set_wm_normal_hints(flags=Xutil.PAspect | Xutil.PResizeInc, min_aspect=(1, 1), max_aspect=(1, 1),
                             width_inc=7, height_inc=11)
    grid.configure(width=100, height=103)
    wait_for("aspect and both increments agree", lambda: rect(grid)[2:] == (77, 77))
    grid.set_wm_normal_hints(flags=Xutil.PAspect | Xutil.PMinSize, min_aspect=(1, 1), max_aspect=(1, 1),
                             min_width=160, min_height=50)
    wait_for("minimum width and aspect grow the requested height", lambda: rect(grid)[2:] == (160, 160))
    grid.configure(width=317, height=119)
    size_hints(grid, (90, 60), (140, 80))
    wait_for("maximum size", lambda: rect(grid)[2:] == (140, 80))
    grid.configure(width=20, height=30)
    wait_for("minimum size", lambda: rect(grid)[2:] == (90, 60))
    request_fullscreen(conn, grid, 1)
    wait_for("fullscreen bypasses size hints", lambda: rect(grid) == rect(conn.screen().root))
    request_fullscreen(conn, grid, 0)
    wait_for("leaving fullscreen reapplies size hints", lambda: rect(grid)[2:] == (90, 60))
    grid.delete_property(Xatom.WM_NORMAL_HINTS)
    wait_for("removing hints restores requested size", lambda: rect(grid)[2:] == (20, 30))
    grid.destroy()
    wait_for("focus after grid client closes", lambda: conn.get_input_focus().focus == tile)


def request_fullscreen(conn, win, action, atoms=None):
    state = conn.intern_atom("_NET_WM_STATE")
    if atoms is None:
        atoms = (conn.intern_atom("_NET_WM_STATE_FULLSCREEN"), 0)
    message = event.ClientMessage(window=win, client_type=state, data=(32, [action, *atoms, 1, 0]))
    conn.screen().root.send_event(message, event_mask=X.SubstructureRedirectMask | X.SubstructureNotifyMask)
    conn.sync()


def check_fullscreen(conn, tile, bar, shortcut, *, lock_focus=True):
    root = conn.screen().root
    state = conn.intern_atom("_NET_WM_STATE")
    full = conn.intern_atom("_NET_WM_STATE_FULLSCREEN")
    extra = conn.intern_atom("_TEST_OTHER_STATE")
    supported = conn.intern_atom("_NET_SUPPORTED")
    wm_check = conn.intern_atom("_NET_SUPPORTING_WM_CHECK")
    assert {state, full, wm_check} <= set(root.get_full_property(supported, Xatom.ATOM).value)
    wm_id, = root.get_full_property(wm_check, Xatom.WINDOW).value
    wm = conn.create_resource_object("window", wm_id)
    assert wm.get_full_property(wm_check, Xatom.WINDOW).value[0] == wm_id
    assert wm.get_full_property(conn.intern_atom("_NET_WM_NAME"), conn.intern_atom("UTF8_STRING")).value == b"dwm"

    def above(upper, lower):
        windows = root.query_tree().children
        return windows.index(upper) > windows.index(lower)

    def fills_screen(win):
        return rect(win) == rect(root) and win.get_geometry().border_width == 0

    win = root.create_window(50, 80, 120, 75, 3, X.CopyFromParent)
    win.change_property(state, Xatom.ATOM, 32, [extra])
    win.map()
    wait_for("second tile", lambda: conn.get_input_focus().focus == win)
    tiles = rect(win), rect(tile)
    request_fullscreen(conn, win, 1, (extra, full))
    wait_for("tiled window fullscreen above bar", lambda: fills_screen(win) and above(win, bar))
    assert list(win.get_full_property(state, Xatom.ATOM).value) == [extra, full]
    request_fullscreen(conn, win, 1)
    request_fullscreen(conn, win, 99)
    root.set_wm_name("Playing")
    win.set_wm_name("Fullscreen player")
    win.change_attributes(event_mask=X.StructureNotifyMask)
    win.configure(x=190, width=77, border_width=9)
    wait_for("configure reply after bar updates", lambda: any(
        e.type == X.ConfigureNotify and e.window == win and e.send_event
        for e in [conn.next_event() for _ in range(conn.pending_events())]))
    assert above(win, bar)
    root.delete_property(Xatom.WM_NAME)
    shortcut("Shift_L", "space")
    if lock_focus:
        for key, bar_state in (("j", X.IsUnmapped), ("k", X.IsViewable)):
            shortcut(key)
            shortcut("b")
            # The later bar toggle confirms the WM processed this key before we check focus.
            wait_for("bar toggle after focus shortcut", lambda: bar.get_attributes().map_state == bar_state)
            assert conn.get_input_focus().focus == win and above(win, bar)
    else:
        for key in ("j", "k"):
            shortcut(key)
            wait_for("other tile stacks above unfocused fullscreen", lambda:
                     conn.get_input_focus().focus == tile and above(tile, win))
            assert fills_screen(win) and above(bar, win)
            shortcut(key)
            wait_for("focused fullscreen rises again", lambda: conn.get_input_focus().focus == win and above(win, bar))
    dialog = root.create_window(0, 0, 90, 50, 1, X.CopyFromParent)
    dialog.set_wm_transient_for(win)
    dialog.map()
    wait_for("fullscreen owner's dialog remains accessible", lambda:
             conn.get_input_focus().focus == dialog and above(dialog, win) and above(win, bar))
    dialog.destroy()
    request_fullscreen(conn, win, 2, (full, full))
    wait_for("toggle once restores original tiles and border", lambda:
             (rect(win), rect(tile)) == tiles and win.get_geometry().border_width == 1 and above(bar, win))
    assert list(win.get_full_property(state, Xatom.ATOM).value) == [extra]
    shortcut("j")
    wait_for("focus cycles after leaving fullscreen", lambda: conn.get_input_focus().focus == tile)
    shortcut("k")
    wait_for("reverse cycling after leaving fullscreen", lambda: conn.get_input_focus().focus == win)
    shortcut("Shift_L", "space")
    win.configure(x=83, y=121, width=163, height=97)
    original = (83, 121, 163, 97)
    wait_for("floating rectangle set", lambda: rect(win) == original)
    request_fullscreen(conn, win, 2)
    wait_for("floating window goes fullscreen", lambda: fills_screen(win))
    shortcut("2")
    wait_for("fullscreen respects hidden tags", lambda: win.get_attributes().map_state == X.IsUnmapped)
    shortcut("1")
    wait_for("fullscreen restored with tag", lambda:
             win.get_attributes().map_state == X.IsViewable and fills_screen(win) and above(win, bar))
    for mode in ("640x480", "800x600"):
        subprocess.run(["xrandr", "-display", conn.get_display_name(), "-s", mode], check=True)
        wait_for("fullscreen follows screen resize", lambda: fills_screen(win))
    win.configure(x=10, y=40, width=300)
    request_fullscreen(conn, win, 0)
    wait_for("floating rectangle restored", lambda: rect(win) == original and win.get_geometry().border_width == 1)
    request_fullscreen(conn, win, 1)
    wait_for("fullscreen before withdrawal", lambda: fills_screen(win))
    win.unmap()
    wait_for("withdrawal clears state and restores geometry", lambda:
             win.get_full_property(state, Xatom.ATOM) is None and rect(win) == original and win.get_geometry().border_width == 3)
    win.destroy()
    wait_for("tile retains focus", lambda: conn.get_input_focus().focus == tile)

    initial = root.create_window(60, 90, 100, 65, 2, X.CopyFromParent)
    size_hints(initial, (100, 65), (100, 65))
    initial.change_property(state, Xatom.ATOM, 32, [full])
    initial.map()
    wait_for("pre-map fullscreen overrides fixed size", lambda: fills_screen(initial) and above(initial, bar))
    request_fullscreen(conn, initial, 0)
    wait_for("fixed geometry restored", lambda: rect(initial) == (60, 90, 100, 65)
             and initial.get_geometry().border_width == 1)
    initial.destroy()
    wait_for("surviving tile refocused", lambda: conn.get_input_focus().focus == tile)


def check_drag(conn, first, window, shortcut):
    root = conn.screen().root
    _, top, screen_width, work_height = rect(first, outer=True)
    bottom = top + work_height
    mod = conn.keysym_to_keycode(XK.string_to_keysym("Super_L"))

    def motion(x, y):
        xtest.fake_input(conn, X.MotionNotify, root=root, x=x, y=y)
        conn.sync()

    @contextmanager
    def drag(button, x, y):
        motion(x, y)
        xtest.fake_input(conn, X.KeyPress, mod)
        xtest.fake_input(conn, X.ButtonPress, button)
        try:
            yield
        finally:
            xtest.fake_input(conn, X.ButtonRelease, button)
            xtest.fake_input(conn, X.KeyRelease, mod)
            conn.sync()

    target = window()
    initial = rect(target)
    target.change_attributes(event_mask=X.ButtonPressMask | X.ButtonReleaseMask)
    motion(100, 100)
    for button in (1, 2):
        xtest.fake_input(conn, X.ButtonPress, button)
        xtest.fake_input(conn, X.ButtonRelease, button)
        conn.sync()
        events = [conn.next_event() for _ in range(conn.pending_events())]
        assert [(e.type, e.detail) for e in events if e.type in (X.ButtonPress, X.ButtonRelease)
                and e.window == target] == [(X.ButtonPress, button), (X.ButtonRelease, button)]

    motion(12, top + 7)  # Inside both the tile and its requested floating rectangle.
    shortcut("j")
    wait_for("keyboard focuses the other tile", lambda: conn.get_input_focus().focus == first)
    caps = conn.keysym_to_keycode(XK.string_to_keysym("Caps_Lock"))
    xtest.fake_input(conn, X.KeyPress, caps)
    xtest.fake_input(conn, X.KeyRelease, caps)
    assert root.query_pointer().mask & X.LockMask
    with drag(2, 12, top + 7):
        pass
    wait_for("Mod+middle floats the clicked client with Caps Lock", lambda:
             conn.get_input_focus().focus == target and rect(target) == (5, top, 30, 30)
             and rect(first, outer=True)[2] == screen_width)
    xtest.fake_input(conn, X.KeyPress, caps)
    xtest.fake_input(conn, X.KeyRelease, caps)
    with drag(2, 12, top + 7):
        pass
    wait_for("Mod+middle returns the client to its tile", lambda: rect(target) == initial)
    with drag(1, 100, 100):
        motion(132, 100)
    # A subsequent keyboard action is a barrier for the below-threshold gesture.
    shortcut("j")
    wait_for("focus after short drag", lambda: conn.get_input_focus().focus == first)
    assert rect(target) == initial and rect(first)[0] > 0
    with drag(1, 100, 100):
        motion(133, 100)
        wait_for("33 pixels to detach and move the tile", lambda:
                 rect(target) == (33, top, *initial[2:]) and rect(first, outer=True)[2] == screen_width)
    with drag(3, 90, 200):
        motion(50, 95)
        wait_for("resize from a fixed top-left corner", lambda:
                 rect(target) == (33, top, initial[2] - 40, initial[3] - 105))
    # Keep the pointer near the upper-left corner while moving across the screen.
    x, y, w, h = rect(target, outer=True)
    with drag(1, x + 5, y + 5):
        motion(screen_width - w - 12 + 5, bottom - h - 15 + 5)
        wait_for("snap to right and bottom edges", lambda: rect(target)[:2] == (screen_width - w, bottom - h))
    x, y, _, _ = rect(target)
    with drag(1, x + 5, y + 5):
        motion(17 + 5, top + 18 + 5)
        wait_for("snap to left edge and bar", lambda: rect(target)[:2] == (0, top))

    dialog = root.create_window(0, 0, 80, 40, 1, X.CopyFromParent)
    dialog.set_wm_transient_for(target)
    dialog.map()
    conn.sync()
    wait_for("transient ready for dragging", lambda: conn.get_input_focus().focus == dialog)
    x, y, _, _ = rect(dialog)
    with drag(1, x + 8, y + 8):
        motion(x + 78, y + 58)
        wait_for("dialog moves away from center", lambda: rect(dialog)[:2] == (x + 70, y + 50))
    with drag(1, 10, top + 10):
        motion(75, top + 10)
        wait_for("dialog follows its moved owner", lambda: rect(dialog)[:2] == (x + 135, y + 50))
    dialog.destroy()
    conn.sync()

    fixed = root.create_window(240, 150, 100, 50, 2, X.CopyFromParent)
    size_hints(fixed, (100, 50), (100, 50))
    fixed.map()
    conn.sync()
    wait_for("fixed window to take focus", lambda: conn.get_input_focus().focus == fixed)
    with drag(3, 250, 160):
        motion(350, 240)
    with drag(1, 250, 160):
        motion(300, 225)
        wait_for("fixed size survives resize and move", lambda: rect(fixed) == (290, 215, 100, 50))
        new_tile = window()
        motion(380, 240)
        wait_for("drag still targets original after another window maps", lambda: rect(fixed)[:2] == (370, 230))
        fixed.destroy()
        conn.sync()
        motion(400, 280)
    target.destroy()
    conn.sync()
    wait_for("remaining tiles after mid-drag destruction", lambda:
             rect(new_tile) == initial and rect(first)[0] > 0)
    with drag(3, 150, 180):
        motion(100, 120)
        wait_for("next tiled resize after cancelled drag", lambda:
                 rect(new_tile) == (0, top, initial[2] - 50, initial[3] - 60) and rect(first, outer=True)[2] == screen_width)
    motion(4, 4)
    new_tile.destroy()
    conn.sync()
    wait_for("original tile regains focus", lambda: conn.get_input_focus().focus == first)


def check_layouts(conn, first, window, shortcut):
    root = conn.screen().root
    screen = root.get_geometry()
    top = first.get_geometry().y
    height = screen.height - top
    full = (0, top, screen.width, height)
    initial = (5, top, 30, 30)
    second, third, fourth = window(), window(), window()
    clients = [fourth, third, second, first]

    def above(upper, lower):
        order = root.query_tree().children
        return order.index(upper) > order.index(lower)

    def column(wins, x, width):
        row, extra = divmod(height, len(wins))
        return all(rect(win, outer=True) == (x, top + i * row + min(i, extra), width, row + (i < extra))
                   for i, win in enumerate(wins))

    def split(count, percent):
        width = screen.width * percent // 100
        return column(clients[:count], 0, width) and column(clients[count:], width, screen.width - width)

    wait_for("one master at 55 percent", lambda: split(1, 55))
    shortcut("i")
    wait_for("two master rows and two stack rows", lambda: split(2, 55))
    shortcut("h")
    wait_for("master width reduced by five points", lambda: split(2, 50))
    shortcut("l")
    shortcut("i")
    shortcut("i")
    wait_for("four masters in a full-width column", lambda: column(clients, 0, screen.width))
    for _ in range(5):
        shortcut("d")
    wait_for("zero masters in a full-width stack", lambda: column(clients, 0, screen.width))
    shortcut("i")
    wait_for("one increment from zero restores the split", lambda: split(1, 55))

    shortcut("space")
    wait_for("initial alternate layout floats every window", lambda: all(rect(w) == initial for w in clients))
    shortcut("space")
    wait_for("previous layout restores tiles", lambda: split(1, 55))
    shortcut("m")
    wait_for("monocle fills the work area", lambda: all(rect(w, outer=True) == full for w in clients))
    shortcut("j")
    wait_for("monocle raises the newly focused window", lambda:
             conn.get_input_focus().focus == third and all(above(third, w) for w in (first, second, fourth)))
    shortcut("m")  # Reselecting the current layout preserves the alternate.
    shortcut("space")
    wait_for("monocle remembers tile", lambda: split(1, 55))

    shortcut("Shift_L", "space")
    wait_for("individual floating client leaves the columns", lambda:
             rect(third) == initial and column([second, first], rect(fourth, outer=True)[2], screen.width - rect(fourth, outer=True)[2]))
    third.configure(x=80, y=100, width=170)
    moved = (80, 100, 170, 30)
    wait_for("partial ConfigureRequest keeps the floating height", lambda: rect(third) == moved)
    shortcut("Return")
    shortcut("j")
    wait_for("floating window stays above a focused tile", lambda:
             conn.get_input_focus().focus == second and above(third, second))
    shortcut("f")
    wait_for("global floating restores individual rectangles", lambda:
             rect(third) == moved and all(rect(w) == initial for w in (first, second, fourth)))
    fourth.configure(x=35, height=50)
    wait_for("global floating accepts geometry requests", lambda: rect(fourth) == (35, top, 30, 50))
    shortcut("t")
    wait_for("tile restores individual float membership", lambda:
             rect(third) == moved and rect(fourth)[0] == 0 and rect(second)[0] > 0)
    shortcut("k")
    wait_for("focus returns to the floating client", lambda: conn.get_input_focus().focus == third)
    shortcut("Shift_L", "space")
    wait_for("client rejoins its original tile position", lambda: split(1, 55))
    shortcut("Shift_L", "space")
    wait_for("refloating restores the saved rectangle", lambda: rect(third) == moved)
    for win in (second, third, fourth):
        win.destroy()
    conn.sync()
    wait_for("survivor to regain focus and fill the tile", lambda:
             conn.get_input_focus().focus == first and rect(first, outer=True) == full)


def check_focus_history(conn, first, window, shortcut):
    root = conn.screen().root
    stack, master = window(), window()

    def tiles():
        bounds = [w.get_geometry() for w in (master, stack, first)]
        return [(g.x, g.y, g.width, g.height) for g in bounds]

    original = tiles()
    assert original[0][0] == 0 and original[1][0] > 0
    shortcut("j")
    wait_for("stack client to receive focus", lambda: conn.get_input_focus().focus == stack)
    shortcut("3")
    wait_for("empty tag to focus the root", lambda: conn.get_input_focus().focus == root)
    other = window()
    shortcut("1")
    wait_for("returning tag to restore its last focus", lambda: conn.get_input_focus().focus == stack)
    assert tiles() == original

    stack.destroy()
    conn.sync()
    wait_for("previously focused survivor", lambda: conn.get_input_focus().focus == master)
    shortcut("3")
    wait_for("other tag to retain its focus", lambda: conn.get_input_focus().focus == other)
    master.destroy()  # Remove a hidden focus-history entry.
    other.destroy()
    conn.sync()
    wait_for("last visible client to leave", lambda: conn.get_input_focus().focus == root)
    shortcut("1")
    wait_for("surviving client on original tag", lambda: conn.get_input_focus().focus == first)


def check_multi_tags(conn, first, window, shortcut, click, marks):
    root = conn.screen().root
    first.change_attributes(event_mask=X.StructureNotifyMask)
    conn.sync()
    shortcut("Control_L", "Shift_L", "3")
    wait_for("window to occupy tags 1 and 3", lambda: marks(1) == (True, True) and marks(3) == (False, True))
    shortcut("3")
    wait_for("shared client on tag 3", lambda: marks(3) == (True, True))
    second = window()
    shortcut("j")
    wait_for("shared stack client to take focus", lambda: conn.get_input_focus().focus == first)

    shortcut("Control_L", "1")
    wait_for("combined view", lambda: marks(1) == marks(3) == (True, True))
    for win in (first, second):
        assert rect(win, outer=True)[3] + win.get_geometry().y == root.get_geometry().height
    assert first.get_geometry().x > 0 and second.get_geometry().x == 0
    click(1, button=3)
    wait_for("right-click to remove tag 1 from view", lambda: marks(1) == (False, True))
    assert conn.get_input_focus().focus == first
    conn.sync()
    assert all(conn.next_event().type != X.UnmapNotify for _ in range(conn.pending_events()))

    click(1, button=3)
    shortcut("Tab")
    wait_for("previous view preserved through toggles", lambda:
             marks(1) == (True, True) and marks(3) == (False, True) and second.get_attributes().map_state == X.IsUnmapped)
    shortcut("Tab")
    wait_for("Tab to restore the complete combination", lambda: marks(1) == marks(3) == (True, True))
    inherited = window()
    shortcut("1")
    wait_for("new client to inherit tag 1", lambda: marks(3) == (False, True) and conn.get_input_focus().focus == inherited)
    shortcut("3")
    wait_for("new client to inherit tag 3", lambda: marks(3) == (True, True) and conn.get_input_focus().focus == inherited)
    inherited.destroy()
    second.destroy()
    conn.sync()
    wait_for("shared client to regain focus", lambda: conn.get_input_focus().focus == first)

    click(1, button=3, modifier="Super_L")
    wait_for("bar to remove tag membership", lambda: marks(1) == (False, False))
    shortcut("Control_L", "Shift_L", "3")  # Keep the last membership.
    shortcut("Control_L", "3")             # Keep the last visible tag.
    shortcut("Tab")
    wait_for("previous tag to be empty", lambda: marks(1) == (True, False) and first.get_attributes().map_state == X.IsUnmapped)
    shortcut("Tab")
    wait_for("last view and membership to survive", lambda: marks(3) == (True, True) and conn.get_input_focus().focus == first)
    shortcut("Shift_L", "0")
    wait_for("all-tag assignment on tag 3", lambda:
             all(marks(n) == (n == 3, True) for n in range(1, 10)))
    shortcut("0")
    wait_for("view all nine tags", lambda: all(marks(n) == (True, True) for n in range(1, 10)))
    assert conn.get_input_focus().focus == first and rect(first, outer=True)[2] == root.get_geometry().width
    click(1, modifier="Super_L")
    wait_for("bar to replace membership within all-tag view", lambda: marks(1) == (True, True) and marks(3) == (True, False))
    shortcut("1")
    wait_for("single view after all tags", lambda: marks(9) == (False, False))


def press_shortcut(conn, *keys):
    codes = [conn.keysym_to_keycode(XK.string_to_keysym(k)) for k in ("Super_L", *keys)]
    assert all(codes)
    for code in codes:
        xtest.fake_input(conn, X.KeyPress, code)
    for code in reversed(codes):
        xtest.fake_input(conn, X.KeyRelease, code)
    conn.sync()


def check_rules(conn, first, shortcut, marks):
    root = conn.screen().root
    requested = (80, 90, 160, 70)
    window_name = conn.intern_atom("_NET_WM_NAME")
    utf8 = conn.intern_atom("UTF8_STRING")

    def create(instance, app_class, *, modern=None, legacy=None, parent=None):
        win = root.create_window(*requested, 0, X.CopyFromParent)
        win.set_wm_class(instance, app_class)
        if modern is not None:
            win.change_property(window_name, utf8, 8, modern.encode())
        if legacy is not None:
            win.set_wm_name(legacy)
        if parent:
            win.set_wm_transient_for(parent)
        win.map()
        conn.sync()
        return win

    def focused():
        return conn.get_input_focus().focus

    browser = create("scratchpad", "Firefox")
    wait_for("off-view rule marks tag 2", lambda: marks(2) == (False, True))
    assert focused() == first and browser.get_attributes().map_state == X.IsUnmapped
    shortcut("2")
    wait_for("class and instance rules combine", lambda: focused() == browser and rect(browser) == requested)
    shortcut("Shift_L", "3")
    wait_for("manual retag clears tag 2", lambda: marks(2) == (True, False))
    browser.set_wm_name("Picture-in-Picture")
    shortcut("3")
    wait_for("manual tag survives rename and view change", lambda: focused() == browser and marks(2) == (False, False))
    browser.destroy()
    shortcut("1")
    wait_for("original tag restored", lambda: focused() == first)

    dialog = create("normal", "Firefox", parent=first)
    wait_for("dialog inherits its owner's tag despite its own class", lambda: focused() == dialog)
    assert marks(2) == (False, False)
    dialog.destroy()
    for modern, legacy, floats in (("Picture-in-Picture", "Video", True),
                                   (None, "Picture-in-Picture", True),
                                   ("Vidéo", "Picture-in-Picture", False)):
        win = create("player", "Media", modern=modern, legacy=legacy)
        wait_for("title rule applied at map", lambda: focused() == win)
        assert (rect(win) == requested) == floats
        win.destroy()
        wait_for("tile restored after title test", lambda: focused() == first)


def check_bar_content(conn, first, bar, cell, window, shortcut, terminal_marker):
    root = conn.screen().root
    width, height = bar.get_geometry().width, bar.get_geometry().height
    layout_x = 9 * cell

    def pixels(left, right):
        return bar.get_image(left, 0, right - left, height, X.ZPixmap, 0xffffffff).data

    # Compare glyphs drawn by the selected X server font, without assuming its metrics.
    blank = pixels(width - 1, width)

    def glyphs(left, right):
        columns = [pixels(x, x + 1) for x in range(left, right)]
        ink = [i for i, column in enumerate(columns) if column != blank]
        return columns[ink[0]:ink[-1] + 1] if ink else []

    symbol_end = max(x for x in range(layout_x, layout_x + 60) if pixels(x, x + 1) != blank) + 4

    def check_symbol(label):
        wait_for("reference window focused", lambda: conn.get_input_focus().focus == first)
        first.delete_property(Xatom.WM_NAME)
        conn.flush()
        wait_for("reference title cleared", lambda: not glyphs(symbol_end, layout_x + 90))
        first.set_wm_name(label)
        conn.flush()
        wait_for(f"layout indicator reads {label}", lambda:
                 glyphs(layout_x, symbol_end) == glyphs(symbol_end, layout_x + 90) != [])

    check_symbol("[]=")
    startup_status = pixels(width - 80, width)
    assert glyphs(width - 80, width)
    left = next(x for x in range(width - 80, width) if pixels(x, x + 1) != blank)
    status_span = width - left + 2
    status_pixels = pixels(width - status_span, width)
    root.delete_property(Xatom.WM_NAME)
    conn.flush()
    wait_for("root status clears on deletion", lambda: pixels(width - 80, width) != startup_status)
    assert not glyphs(width - 80, width)
    subprocess.run(["xsetroot", "-display", conn.get_display_name(), "-name", "Ready"], check=True)
    wait_for("xsetroot updates status", lambda: pixels(width - 80, width) == startup_status)

    def bar_click(x, button):
        xtest.fake_input(conn, X.MotionNotify, root=root, x=x, y=height // 2)
        xtest.fake_input(conn, X.ButtonPress, button)
        xtest.fake_input(conn, X.ButtonRelease, button)
        conn.sync()

    bar_click(layout_x + 2, 1)
    check_symbol("><>")
    bar_click(layout_x + 2, 1)
    check_symbol("[]=")
    terminal_marker.unlink()
    bar_click(width - 1, 2)
    wait_for("middle-click status launches terminal", terminal_marker.exists)
    stack = window()
    shortcut("j")
    wait_for("stack client selected before title click", lambda: conn.get_input_focus().focus == first and rect(first)[0] > 0)
    bar_click(width // 2, 2)
    wait_for("middle-click title promotes client", lambda: rect(first)[0] == 0 and rect(stack)[0] > 0)
    stack.destroy()
    wait_for("survivor fills work area", lambda: rect(first, outer=True)[2] == width)
    bar_click(layout_x + 2, 3)
    check_symbol("[1]")
    first.set_wm_name("[2]")
    second = window()
    shortcut("j")
    wait_for("two monocle tiles", lambda: conn.get_input_focus().focus == first and
             glyphs(layout_x, symbol_end) == glyphs(symbol_end, layout_x + 90) != [])
    shortcut("k")
    shortcut("Shift_L", "space")
    shortcut("j")
    check_symbol("[1]")
    tile_title = glyphs(symbol_end, layout_x + 100)
    second.set_wm_name("Other window")
    shortcut("k")
    wait_for("focused title changes", lambda: glyphs(symbol_end, layout_x + 100) not in (tile_title, []))
    shortcut("j")
    wait_for("previous title restored", lambda: glyphs(symbol_end, layout_x + 100) == tile_title)
    second.destroy()
    conn.sync()
    shortcut("t")

    modern = conn.intern_atom("_NET_WM_NAME")
    first.change_property(modern, conn.intern_atom("UTF8_STRING"), 8, ("Résumé " * 250).encode())
    conn.flush()
    wait_for("long UTF-8 title fills free space", lambda: bool(glyphs(width - 100, width - 80)))
    # The title may occupy part of the last 80 pixels, but the status area must match exactly.
    assert pixels(width - status_span, width) == status_pixels
    subprocess.run(["xrandr", "-display", conn.get_display_name(), "-s", "640x480"], check=True)
    wait_for("right-aligned status after resize", lambda: bar.get_geometry().width == 640 and
             pixels(640 - status_span, 640) == status_pixels)
    assert glyphs(540, 560)
    first.delete_property(modern)
    conn.flush()
    wait_for("short legacy title replaces clipped title", lambda: not glyphs(540, 560))
    assert pixels(640 - status_span, 640) == status_pixels
    assert glyphs(symbol_end, layout_x + 100) == tile_title
    tag_and_layout = pixels(0, symbol_end)
    root.set_wm_name("W" * 800)
    conn.flush()
    wait_for("oversized status fits beside the layout", lambda:
             pixels(640 - status_span, 640) != status_pixels and bool(glyphs(310, 340)))
    assert pixels(0, symbol_end) == tag_and_layout
    first.delete_property(Xatom.WM_NAME)
    root.delete_property(Xatom.WM_NAME)
    conn.flush()
    wait_for("missing title and status clear both fields", lambda:
             not glyphs(symbol_end, layout_x + 90) and not glyphs(600, 640))
    subprocess.run(["xrandr", "-display", conn.get_display_name(), "-s", "800x600"], check=True)
    wait_for("bar width restored", lambda: bar.get_geometry().width == width)
    shortcut("f")
    shortcut("t")


def mapped_window(conn):
    win = conn.screen().root.create_window(5, 5, 30, 30, 0, X.CopyFromParent)
    win.map()
    wait_for("new window to receive focus", lambda: conn.get_input_focus().focus == win,
             snapshot=lambda: focus_snapshot(conn, new_window=win))
    return win


def check_tags(conn, terminal_marker):
    root = conn.screen().root

    def window():
        return mapped_window(conn)

    def focused():
        return conn.get_input_focus().focus

    def shortcut(*keys):
        press_shortcut(conn, *keys)

    def hidden(win):
        return win.get_attributes().map_state == X.IsUnmapped

    def find_bar():
        return next((w for w in root.query_tree().children if w.get_wm_name() == "dwm tag bar"), None)

    wait_for("mapped tag bar", lambda: (bar := find_bar()) and not hidden(bar))
    bar = find_bar()
    row = bar.get_geometry()
    assert row.x == row.y == 0 and row.width == root.get_geometry().width
    assert bar.get_attributes().override_redirect

    def pixel(x, y):
        return bar.get_image(x, y, 1, 1, X.ZPixmap, 0xffffffff).data

    background = pixel(row.width - 1, 1)
    wait_for("initial selection", lambda: pixel(1, 1) != background)
    cell = next(x for x in range(1, row.width) if pixel(x, 1) == background)

    def marks(tag):
        x = (tag - 1) * cell + cell // 2
        fill = pixel(x, 1)
        return fill != background, pixel(x, row.height - 2) != fill

    def click(tag, button=1, modifier=None):
        xtest.fake_input(conn, X.MotionNotify, root=root, x=(tag - 1) * cell + cell // 2, y=row.height // 2)
        if modifier:
            code = conn.keysym_to_keycode(XK.string_to_keysym(modifier))
            xtest.fake_input(conn, X.KeyPress, code)
        xtest.fake_input(conn, X.ButtonPress, button)
        xtest.fake_input(conn, X.ButtonRelease, button)
        if modifier:
            xtest.fake_input(conn, X.KeyRelease, code)
        conn.sync()

    assert marks(1) == (True, False) and marks(9) == (False, False)
    first = window()
    active = conn.intern_atom("_NET_ACTIVE_WINDOW")
    listing = conn.intern_atom("_NET_CLIENT_LIST")
    icccm = conn.intern_atom("WM_STATE")
    def values(win, prop, kind):
        data = win.get_full_property(prop, kind)
        return list(data.value) if data else None

    assert {active, listing} <= set(values(root, conn.intern_atom("_NET_SUPPORTED"), Xatom.ATOM))
    assert values(first, icccm, icccm) == [Xutil.NormalState, X.NONE]
    assert values(root, active, Xatom.WINDOW) == values(root, listing, Xatom.WINDOW) == [first.id]
    newcomer = window()
    assert values(root, listing, Xatom.WINDOW) == [first.id, newcomer.id]
    newcomer.unmap()
    wait_for("withdrawal removes client and WM_STATE", lambda: values(newcomer, icccm, icccm) is None
             and values(root, listing, Xatom.WINDOW) == [first.id] and focused() == first)
    newcomer.map()
    wait_for("remap restores client in mapping order", lambda: focused() == newcomer and
             values(root, listing, Xatom.WINDOW) == [first.id, newcomer.id])
    newcomer.destroy()
    wait_for("destruction republishes list and focus", lambda: values(root, listing, Xatom.WINDOW) == [first.id]
             and values(root, active, Xatom.WINDOW) == [first.id])
    wait_for("selected and occupied tag 1", lambda: marks(1) == (True, True))
    geometry = first.get_geometry()
    assert geometry.y == row.height and geometry.height + 2 * geometry.border_width + geometry.y == root.get_geometry().height
    shortcut("Shift_L", "2")
    wait_for("occupancy to move while selection stays", lambda:
             marks(1) == (True, False) and marks(2) == (False, True) and focused() == root)
    assert values(root, active, Xatom.WINDOW) == [X.NONE]
    assert values(root, listing, Xatom.WINDOW) == [first.id] and values(first, icccm, icccm)[0] == Xutil.NormalState
    first.set_wm_hints(flags=Xutil.InputHint | Xutil.UrgencyHint, input=1)
    wait_for("hidden client's urgent tag marker", lambda: pixel(cell + cell // 2, 3) != background)
    first.set_wm_hints(flags=Xutil.InputHint, input=1)
    wait_for("client can clear urgency", lambda: pixel(cell + cell // 2, 3) == background)
    root.send_event(event.ClientMessage(window=first, client_type=active, data=(32, [1, 0, 0, 0, 0])),
                    event_mask=X.SubstructureRedirectMask | X.SubstructureNotifyMask)
    wait_for("activation requests attention on hidden tag", lambda: pixel(cell + cell // 2, 3) != background)
    assert hidden(first) and focused() == root
    click(2)
    wait_for("bar click to select tag 2", lambda: focused() == first and marks(2) == (True, True))

    wait_for("focus clears only urgency", lambda: first.get_wm_hints().flags == Xutil.InputHint
             and values(root, active, Xatom.WINDOW) == [first.id])

    def image():
        return bar.get_image(0, 0, row.width, row.height, X.ZPixmap, 0xffffffff).data

    painted = image()
    bar.clear_area(exposures=False)
    conn.sync()
    assert image() != painted
    bar.clear_area(exposures=True)
    conn.sync()
    wait_for("Expose to restore the complete row", lambda: image() == painted)

    click(1, modifier="Shift_L")
    wait_for("shift-click to send the client to tag 1", lambda:
             hidden(first) and marks(1) == (False, True) and marks(2) == (True, False))
    shortcut("1")
    wait_for("client to return to tag 1", lambda: focused() == first)
    check_bar_content(conn, first, bar, cell, window, shortcut, terminal_marker)
    check_multi_tags(conn, first, window, shortcut, click, marks)
    check_rules(conn, first, shortcut, marks)
    check_focus_history(conn, first, window, shortcut)
    check_layouts(conn, first, window, shortcut)
    check_hints(conn, first, shortcut)
    check_drag(conn, first, window, shortcut)
    check_fullscreen(conn, first, bar, shortcut)
    check_dialogs(conn, first, window(), shortcut)
    check_close(conn, first, window(), shortcut)
    check_click_focus(conn, first, shortcut)
    check_focus_models(conn, first, shortcut)
    second = window()
    shortcut("Shift_L", "2")
    wait_for("tag 1 to retile", lambda: hidden(second) and focused() == first
             and rect(first, outer=True)[2] == root.get_geometry().width)
    shortcut("2")
    wait_for("same window to regain focus on tag 2", lambda: hidden(first) and focused() == second)
    third = window()
    shortcut("j")
    wait_for("focus cycle within tag 2", lambda: focused() == second)
    shortcut("Return")
    wait_for("tag 2 promotion", lambda: second.get_geometry().x == 0 and third.get_geometry().x > 0)

    for _ in range(12):
        shortcut("1")
        shortcut("2")
    wait_for("windows to survive queued unmaps", lambda: focused() == second and hidden(first))
    shortcut("1")
    wait_for("tag 1 to return", lambda: focused() == first and hidden(second) and hidden(third))

    # ICCCM withdrawal sends a synthetic UnmapNotify even when already unmapped.
    root.send_event(event.UnmapNotify(event=root, window=second, from_configure=False),
                    event_mask=X.SubstructureNotifyMask | X.SubstructureRedirectMask)
    third.destroy()
    conn.sync()
    wait_for("hidden tag to lose its last occupancy mark", lambda: marks(2) == (False, False))
    shortcut("2")
    wait_for("empty tag after hidden withdrawal and destruction",
             lambda: hidden(first) and hidden(second) and focused() == root)
    subprocess.run(["xrandr", "-display", conn.get_display_name(), "-s", "640x480"], check=True)
    wait_for("bar to fit resized root", lambda: bar.get_geometry().width == 640)
    shortcut("1")
    wait_for("tile to fit work area after resize", lambda: focused() == first and
             first.get_geometry().y == row.height and rect(first, outer=True)[3] == 480 - row.height)
    shortcut("2")
    wait_for("tag 1 client to be hidden before exit", lambda: hidden(first))
    return first, second


def check_monitors(conn, binary, env):
    root = conn.screen().root
    def randr(*args):
        subprocess.run(["xrandr", "-display", conn.get_display_name(), *args], check=True,
                       stdout=subprocess.DEVNULL)

    def bars():
        found = []
        for w in root.query_tree().children:
            try:
                if w.get_wm_name() == "dwm tag bar":
                    found.append((rect(w)[0], w))
            except error.BadWindow:
                continue  # RandR removal can destroy a bar after QueryTree.
        return [w for _, w in sorted(found, key=lambda item: item[0])]

    # The second monitor has a vertical offset and a different height.
    randr("--setmonitor", "Left", "400/100x600/150+0+0", "default")
    randr("--setmonitor", "Right", "400/100x500/125+400+100", "none")
    left = root.create_window(20, 70, 60, 40, 0, X.CopyFromParent)
    right = root.create_window(450, 160, 80, 60, 2, X.CopyFromParent)
    left.map()
    right.map()
    conn.sync()
    with running([binary], env=env):
        wait_for("two monitor bars", lambda: len(bars()) == 2)
        left_bar, right_bar = bars()
        h = rect(left_bar)[3]
        assert rect(left_bar) == (0, 0, 400, h) and rect(right_bar) == (400, 100, 400, h)
        wait_for("startup clients tiled on their own display", lambda:
                 rect(left, outer=True) == (0, h, 400, 600 - h) and rect(right, outer=True) == (400, 100 + h, 400, 500 - h))
        xtest.fake_input(conn, X.MotionNotify, root=root, x=120, y=150)
        xtest.fake_input(conn, X.MotionNotify, root=root, x=500, y=250)
        conn.sync()
        wait_for("pointer selects right monitor", lambda: conn.get_input_focus().focus == right)
        cmap = conn.screen().default_colormap
        normal = cmap.alloc_named_color("#444444").pixel
        selected = cmap.alloc_named_color("#005577").pixel
        assert (border_pixel(conn, left), border_pixel(conn, right)) == (normal, selected)
        for layout in ("tile", "monocle"):
            if layout == "monocle":
                press_shortcut(conn, "m")
            press_shortcut(conn, "b")
            wait_for(f"{layout} uses the right bar's space", lambda:
                     right_bar.get_attributes().map_state == X.IsUnmapped and rect(right, outer=True) == (400, 100, 400, 500))
            assert left_bar.get_attributes().map_state == X.IsViewable and rect(left, outer=True) == (0, h, 400, 600 - h)
            press_shortcut(conn, "b")
            wait_for(f"{layout} restores the right bar's space", lambda:
                     right_bar.get_attributes().map_state == X.IsViewable and rect(right, outer=True) == (400, 100 + h, 400, 500 - h))
        press_shortcut(conn, "t")
        request_fullscreen(conn, right, 1)
        wait_for("right-only fullscreen", lambda: rect(right) == (400, 100, 400, 500))
        for state in (X.IsUnmapped, X.IsViewable):
            press_shortcut(conn, "b")
            wait_for("bar toggles underneath fullscreen window", lambda: right_bar.get_attributes().map_state == state
                     and rect(right) == (400, 100, 400, 500) and root.translate_coords(root, 405, 105).child == right)
        assert rect(left, outer=True) == (0, h, 400, 600 - h)
        assert left_bar.translate_coords(root, 5, 5).child == X.NONE
        assert root.translate_coords(root, 5, 5).child == left_bar
        request_fullscreen(conn, right, 0)
        wait_for("restored right tile", lambda: rect(right, outer=True) == (400, 100 + h, 400, 500 - h))
        press_shortcut(conn, "comma")
        wait_for("keyboard switches left", lambda: conn.get_input_focus().focus == left)
        assert (border_pixel(conn, left), border_pixel(conn, right)) == (selected, normal)
        active = conn.intern_atom("_NET_ACTIVE_WINDOW")
        wait_for("active window follows monitor selection", lambda:
                 list(root.get_full_property(active, Xatom.WINDOW).value) == [left.id])
        for kind in (X.ButtonPress, X.ButtonRelease):
            xtest.fake_input(conn, kind, 1)  # The pointer is still on the right.
        conn.sync()
        wait_for("first click reactivates the monitor under the pointer", lambda: conn.get_input_focus().focus == right)
        press_shortcut(conn, "comma")
        wait_for("keyboard returns to left monitor", lambda: conn.get_input_focus().focus == left)
        press_shortcut(conn, "f")
        wait_for("layout changes only on the left", lambda: rect(left) == (20, 70, 60, 40))
        assert rect(right, outer=True) == (400, 100 + h, 400, 500 - h)
        press_shortcut(conn, "4")
        wait_for("left has an independent view", lambda: left.get_attributes().map_state == X.IsUnmapped,
                 snapshot=lambda: focus_snapshot(conn, left=left, right=right))
        assert right.get_attributes().map_state == X.IsViewable
        press_shortcut(conn, "period")
        wait_for("keyboard restores right focus", lambda: conn.get_input_focus().focus == right)
        dialog = root.create_window(10, 30, 30, 20, 0, X.CopyFromParent)
        dialog.set_wm_transient_for(right)
        dialog.map()
        conn.sync()
        wait_for("right dialog selected", lambda: conn.get_input_focus().focus == dialog)
        press_shortcut(conn, "Shift_L", "comma")
        wait_for("send moves family to left monitor's current tag", lambda:
                 rect(right) == (50, 60, 80, 60) and rect(dialog) == (75, 80, 30, 20))
        press_shortcut(conn, "comma")
        wait_for("transferred dialog selected on left", lambda: conn.get_input_focus().focus == dialog)
        dialog.destroy()
        conn.sync()
        wait_for("owner regains focus", lambda: conn.get_input_focus().focus == right)
        press_shortcut(conn, "Shift_L", "period")
        wait_for("send owner back to tiled right monitor", lambda: rect(right, outer=True) == (400, 100 + h, 400, 500 - h))
        press_shortcut(conn, "period")
        floater = root.create_window(480, 180, 90, 55, 0, X.CopyFromParent)
        floater.set_wm_class("scratchpad", "XTerm")
        floater.map()
        conn.sync()
        wait_for("right floating client selected", lambda: conn.get_input_focus().focus == floater)
        assert rect(floater) == (480, 180, 90, 55)

        def move_window(start, end):
            mod = conn.keysym_to_keycode(XK.string_to_keysym("Super_L"))
            xtest.fake_input(conn, X.MotionNotify, root=root, x=start[0], y=start[1])
            xtest.fake_input(conn, X.KeyPress, mod)
            xtest.fake_input(conn, X.ButtonPress, 1)
            xtest.fake_input(conn, X.MotionNotify, root=root, x=end[0], y=end[1])
            xtest.fake_input(conn, X.ButtonRelease, 1)
            xtest.fake_input(conn, X.KeyRelease, mod)
            conn.sync()

        move_window((490, 190), (416, 100 + h + 15))
        wait_for("snap to right monitor's origin and bar", lambda: rect(floater) == (400, 100 + h, 90, 55))
        move_window((410, 100 + h + 10), (115, 140))
        wait_for("cross-monitor drag keeps its release position", lambda: rect(floater) == (105, 130, 90, 55))
        press_shortcut(conn, "Shift_L", "period")
        wait_for("dragged client belongs to left monitor", lambda: rect(floater) == (505, 230, 90, 55))
        press_shortcut(conn, "period")
        floater.configure(x=480, y=180)
        wait_for("application positions on right monitor in root coordinates", lambda: rect(floater) == (480, 180, 90, 55))

        randr("--delmonitor", "Right")
        wait_for("hot removal without root resize", lambda: len(bars()) == 1)
        assert bars()[0] == left_bar
        wait_for("migrated tag 1 clients hidden on surviving tag 4", lambda:
                 all(w.get_attributes().map_state == X.IsUnmapped for w in (right, floater)))
        press_shortcut(conn, "1")
        wait_for("migrated floating geometry reachable and surviving layout preserved", lambda:
                 all(w.get_attributes().map_state == X.IsViewable for w in (left, right, floater)) and
                 rect(floater) == (80, 80, 90, 55) and rect(left) == (20, 70, 60, 40))
        randr("--setmonitor", "Right", "400/100x500/125+400+100", "none")
        wait_for("new bar after reconnection", lambda: len(bars()) == 2)
        assert bars()[0] == left_bar and rect(floater) == (80, 80, 90, 55)
        for w in (left, right, floater):
            w.destroy()
        conn.sync()
    randr("--delmonitor", "Right")
    randr("--delmonitor", "Left")


def configured_wm(repo, tmp, replacements):
    tmp = Path(tmp)
    (tmp / "x11.cr").write_bytes((repo / "src/x11.cr").read_bytes())
    source = (repo / "src/dwm.cr").read_text()
    for setting, replacement in replacements.items():
        assert source.count(setting) == 1
        source = source.replace(setting, replacement)
    (tmp / "configured.cr").write_text(source)
    binary = tmp / "configured"
    subprocess.run(["crystal", "build", tmp / "configured.cr", "-o", binary], check=True)
    return binary


def check_monitor_rules(conn, repo, tmp, env):
    tmp = Path(tmp)
    rules = "    RULES = ["
    binary = configured_wm(repo, tmp, {rules: rules + """
      Rule.new(app_class: /^Pinned$/, monitor: "Right"),
      Rule.new(app_class: /^LeftOnly$/, monitor: "Left"),
      Rule.new(instance: /^tagged$/, tags: [2]),"""})

    launcher = tmp / "dmenu_run"
    launcher.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$0.args"\n')
    launcher.chmod(0o700)
    args = launcher.with_suffix(".args")
    root = conn.screen().root

    def randr(*options):
        subprocess.run(["xrandr", "-display", conn.get_display_name(), *options], check=True,
                       stdout=subprocess.DEVNULL)

    def launch_on(x):
        args.unlink(missing_ok=True)
        screens = conn.xinerama_query_screens().screens if conn.has_extension("XINERAMA") else []
        index = next((i for i, screen in enumerate(screens) if screen.x == x), 0)
        press_shortcut(conn, "p")
        wait_for("launcher uses active Xinerama index", lambda: args.exists() and
                 args.read_text().splitlines() == ["-m", str(index)])

    def window(app_class, instance="app", owner=None):
        win = root.create_window(15, 55, 80, 60, 0, X.CopyFromParent)
        win.set_wm_class(instance, app_class)
        if owner:
            win.set_wm_transient_for(owner)
        win.map()
        conn.sync()
        return win

    # Create the right screen first, so position alone cannot identify its menu index.
    randr("--setmonitor", "Right", "400/100x600/150+400+0", "none")
    randr("--setmonitor", "Left", "400/100x600/150+0+0", "default")
    left = window("LeftOnly")
    owner = window("Pinned")
    dialog = window("LeftOnly", owner=owner)
    with running([binary], env={**env, "PATH": str(tmp) + os.pathsep + env["PATH"]}):
        wait_for("startup rule places owner on right", lambda: rect(owner)[0] == 400)
        wait_for("adopted dialog follows owner despite conflicting rule", lambda: rect(dialog)[0] > 400)
        xtest.fake_input(conn, X.MotionNotify, root=root, x=100, y=100)
        xtest.fake_input(conn, X.MotionNotify, root=root, x=500, y=100)
        wait_for("right monitor focused", lambda: conn.get_input_focus().focus == owner)
        launch_on(400)
        press_shortcut(conn, "3")
        wait_for("right selected tag 3", lambda: owner.get_attributes().map_state == X.IsUnmapped)
        press_shortcut(conn, "comma")
        wait_for("keyboard selects left monitor", lambda: conn.get_input_focus().focus == left)
        launch_on(0)  # The pointer is still on the right.
        pinned = window("Pinned")
        wait_for("new client inherits right monitor's visible tag", lambda:
                 rect(pinned)[0] == 400 and pinned.get_attributes().map_state == X.IsViewable)
        assert conn.get_input_focus().focus == left
        child = window("LeftOnly", owner=pinned)
        wait_for("new dialog stays with its owner", lambda: rect(child)[0] > 400)
        late = window("LeftOnly")
        wait_for("future dialog starts on the left monitor", lambda: conn.get_input_focus().focus == late)
        late.set_wm_transient_for(pinned)
        wait_for("late dialog joins owner on the right without stealing focus", lambda:
                 rect(late)[0] > 400 and conn.get_input_focus().focus == left)
        late.destroy()
        conn.sync()
        tagged = window("Pinned", "tagged")
        press_shortcut(conn, "period")
        wait_for("right monitor restores its dialog", lambda: conn.get_input_focus().focus == child)
        press_shortcut(conn, "2")
        wait_for("explicit tag overrides destination view", lambda: rect(tagged)[0] == 400 and
                 conn.get_input_focus().focus == tagged and pinned.get_attributes().map_state == X.IsUnmapped)
        randr("--delmonitor", "Right")
        wait_for("clients migrate to left monitor's selected tag", lambda:
                 rect(owner)[0] < 400 and tagged.get_attributes().map_state == X.IsUnmapped)
        fallback = window("Pinned")
        wait_for("disconnected rule falls back to active monitor", lambda:
                 conn.get_input_focus().focus == fallback and rect(fallback)[0] == 0)
        for win in (child, dialog, pinned, owner, tagged, left, fallback):
            win.destroy()
        conn.sync()
    randr("--delmonitor", "Left")


def check_borders(conn, binary, env):
    root = conn.screen().root
    cmap = conn.screen().default_colormap
    normal, selected = (cmap.alloc_named_color(name).pixel for name in ("red", "blue"))
    first = root.create_window(10, 70, 60, 40, 2, X.CopyFromParent)
    second = root.create_window(100, 70, 60, 40, 7, X.CopyFromParent)
    first.map()
    conn.sync()
    with running([binary], env=env) as wm:
        wait_for("adopted window gets configured border", lambda: first.get_geometry().border_width == 4)
        second.map()
        wait_for("new window selected", lambda: conn.get_input_focus().focus == second)
        assert second.get_geometry().border_width == 4
        assert (border_pixel(conn, first), border_pixel(conn, second)) == (normal, selected)
        press_shortcut(conn, "j")
        wait_for("border follows selection", lambda:
                 (border_pixel(conn, first), border_pixel(conn, second)) == (selected, normal))
        request_fullscreen(conn, first, 1)
        wait_for("fullscreen has no border", lambda: first.get_geometry().border_width == 0)
        request_fullscreen(conn, first, 0)
        wait_for("fullscreen exit restores selected border", lambda:
                 first.get_geometry().border_width == 4 and border_pixel(conn, first) == selected)
        second.unmap()
        wait_for("withdrawal restores requested width", lambda: second.get_geometry().border_width == 7)
        second.map()
        wait_for("remap reinstates configured width", lambda: second.get_geometry().border_width == 4)
        press_shortcut(conn, "Shift_L", "q")
        assert wm.wait(timeout=5) == 0
    assert (first.get_geometry().border_width, second.get_geometry().border_width) == (2, 7)
    first.destroy()
    second.destroy()
    conn.sync()


def main(case):
    repo = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory() as tmp, ExitStack() as stack:
        binary = Path(tmp) / "dwm"
        subprocess.run(["crystal", "build", "src/dwm.cr", "-o", binary], cwd=repo, check=True)
        auth = Path(tmp) / "authority"
        auth.touch(mode=0o600)
        cookie = secrets.token_hex(16)

        def authorize(name):
            subprocess.run(["xauth", "-f", auth, "add", name, ".", cookie], check=True)

        # Xephyr reads the server cookie at startup and chooses an unused display.
        authorize(":0")
        server = stack.enter_context(running(
            ["Xephyr", "-displayfd", "1", "-auth", auth, "-screen", "800x600", "-nolisten", "tcp", "-noreset"],
            stdout=subprocess.PIPE, text=True))
        number = int(server.stdout.readline())
        name = f":{number}"
        authorize(name)
        host_env = os.environ.copy()
        os.environ["XAUTHORITY"] = str(auth)
        conn = stack.enter_context(closing(display.Display(name)))
        isolate_xephyr_input(conn)
        root = conn.screen().root
        wm_env = {**os.environ, "DISPLAY": name}
        if case in ("all", "monitors"):
            check_monitors(conn, binary, wm_env)
            check_monitor_rules(conn, repo, tmp, wm_env)
        if case == "monitors":
            return
        if case in ("all", "borders"):
            custom = configured_wm(repo, tmp, {"BORDER_WIDTH    = 1": "BORDER_WIDTH    = 4",
                                               'BORDER_NORMAL   = "#444444"': 'BORDER_NORMAL   = "red"',
                                               'BORDER_SELECTED = "#005577"': 'BORDER_SELECTED = "blue"'})
            check_borders(conn, custom, wm_env)
            if case == "borders":
                return
        if case in ("all", "fullscreen"):
            setting = "LOCK_FULLSCREEN  = true"
            unlocked = configured_wm(repo, tmp, {setting: setting.replace("true", "false")})
            configurations = [(unlocked, False)]
            if case == "fullscreen":  # The full suite exercises the default in check_tags.
                configurations.append((binary, True))
            for executable, lock_focus in configurations:
                with closing(display.Display(name)) as client, running([executable], env=wm_env):
                    screen = client.screen().root
                    bar = wait_for("WM bar", lambda: next((w for w in screen.query_tree().children
                                   if w.get_wm_name() == "dwm tag bar"), None))
                    check_fullscreen(client, mapped_window(client), bar, lambda *keys: press_shortcut(client, *keys),
                                     lock_focus=lock_focus)
            if case == "fullscreen":
                return
        if case in ("focus", "hints"):
            with running([binary], env=wm_env):
                wait_for("WM ready", lambda: any(w.get_wm_name() == "dwm tag bar" for w in root.query_tree().children))
                first = mapped_window(conn)
                def shortcut(*keys):
                    press_shortcut(conn, *keys)
                if case == "focus":
                    check_focus_history(conn, first, lambda: mapped_window(conn), shortcut)
                    check_click_focus(conn, first, shortcut)
                    check_focus_models(conn, first, shortcut)
                else:
                    check_hints(conn, first, shortcut)
            return
        root.set_wm_name("Ready")
        conn.sync()
        launcher = Path(tmp) / "dmenu_run"
        terminal = Path(tmp) / "test terminal"
        for program in (launcher, terminal):
            program.write_text('#!/bin/sh\n/usr/bin/touch "$0.started"\n')
            program.chmod(0o700)
        env = {**os.environ, "DISPLAY": name, "PATH": tmp + os.pathsep + os.environ["PATH"],
               "DWM_TERMINAL": str(terminal)}
        with running([binary], env=env) as wm:
            wait_for("manager to claim nested display", lambda:
                     root.get_attributes().all_event_masks & X.SubstructureRedirectMask)
            press_shortcut(conn, "p")
            wait_for("Mod+p launches dmenu_run", launcher.with_suffix(".started").exists)
            press_shortcut(conn, "Shift_L", "Return")
            wait_for("terminal shortcut honors DWM_TERMINAL", terminal.with_suffix(".started").exists)
            hidden_client, withdrawn_client = check_tags(conn, terminal.with_suffix(".started"))
            session = root.create_window(56, 89, 140, 70, 2, X.CopyFromParent)
            size_hints(session, (140, 70), (140, 70))
            session.map()
            wait_for("session client mapped", lambda: conn.get_input_focus().focus == session)
            request_fullscreen(conn, session, 1)
            wait_for("fullscreen at shutdown", lambda: rect(session) == rect(root))
            press_shortcut(conn, "Shift_L", "q")
            assert wm.wait(timeout=5) == 0
        wait_for("hidden client to reappear on exit",
                 lambda: hidden_client.get_attributes().map_state == X.IsViewable)
        assert withdrawn_client.get_attributes().map_state == X.IsUnmapped
        state = conn.intern_atom("_NET_WM_STATE")
        full = conn.intern_atom("_NET_WM_STATE_FULLSCREEN")
        for property_name in ("_NET_ACTIVE_WINDOW", "_NET_CLIENT_LIST"):
            assert root.get_full_property(conn.intern_atom(property_name), Xatom.WINDOW) is None
        icccm = conn.intern_atom("WM_STATE")
        assert session.get_full_property(icccm, icccm) is None
        assert rect(session) == (56, 89, 140, 70) and session.get_geometry().border_width == 2
        assert full in session.get_full_property(state, Xatom.ATOM).value
        assert root.get_full_property(conn.intern_atom("_NET_SUPPORTING_WM_CHECK"), Xatom.WINDOW) is None

        # Arrange the stacking order so the restart scan finds the dialog first.
        fixed, typed_dialog = hinted_windows(conn)
        browser = root.create_window(80, 90, 160, 70, 0, X.CopyFromParent)
        browser.set_wm_class("scratchpad", "firefox")
        child = root.create_window(0, 0, 60, 40, 0, X.CopyFromParent)
        child.set_wm_transient_for(browser)
        child.map()
        browser.map()
        dialog = root.create_window(0, 0, 120, 60, 0, X.CopyFromParent)
        dialog.set_wm_transient_for(hidden_client)
        dialog.map()
        take_focus = conn.intern_atom("WM_TAKE_FOCUS")
        hidden_client.set_wm_protocols([take_focus])
        hidden_client.configure(stack_mode=X.Above)
        conn.sync()
        with running([binary], env={**os.environ, "DISPLAY": name}):
            def adopted_dialog():
                owner = hidden_client.get_geometry()
                actual = dialog.get_geometry()
                stacking = root.query_tree().children
                return (actual.x == owner.x + (owner.width - 120) // 2 and
                        actual.y == owner.y + (owner.height - 60) // 2 and
                        (actual.width, actual.height) == (120, 60) and
                        stacking.index(dialog) > stacking.index(hidden_client))

            wait_for("restart to resolve the existing dialog's owner", adopted_dialog)
            wait_for("startup rules hide browser and inherited dialog", lambda:
                     all(w.get_attributes().map_state == X.IsUnmapped for w in (browser, child)))
            wait_for("restart adopts existing fullscreen state", lambda:
                     rect(session) == rect(root) and session.get_geometry().border_width == 0)
            request_fullscreen(conn, session, 0)
            wait_for("startup fullscreen restores original fixed window", lambda:
                     rect(session) == (56, 89, 140, 70) and session.get_geometry().border_width == 1)
            session.destroy()
            offers = wait_for("startup focus offer", lambda: protocol_messages(conn, take_focus))
            assert len(offers) == 1 and offers[0].window == hidden_client
            assert offers[0].data[1][1] != X.CurrentTime and conn.get_input_focus().focus == hidden_client
            assert rect(fixed) == (50, 70, 140, 80) and rect(typed_dialog) == (90, 110, 125, 65)
            assert rect(hidden_client, outer=True)[2] == root.get_geometry().width
            fixed.destroy()
            typed_dialog.destroy()
            hidden_client.destroy()
            conn.sync()
            wait_for("orphaned dialog to become a tile", lambda:
                     rect(dialog, outer=True)[2] == root.get_geometry().width and
                     conn.get_input_focus().focus == dialog)
            press_shortcut(conn, "2")
            wait_for("adopted browser and dialog appear together on tag 2", lambda:
                     all(w.get_attributes().map_state == X.IsViewable for w in (browser, child))
                     and rect(browser) == (80, 90, 160, 70) and rect(child) == (130, 105, 60, 40))
        with running(["Xephyr", "-displayfd", "1", "-auth", auth, "-screen", "640x480",
                      "-extension", "RANDR", "-nolisten", "tcp", "-noreset"],
                     stdout=subprocess.PIPE, text=True, env=host_env) as fallback_server:
            fallback_name = f":{int(fallback_server.stdout.readline())}"
            authorize(fallback_name)
            with closing(display.Display(fallback_name)) as fallback:
                isolate_xephyr_input(fallback)
                assert not fallback.has_extension("RANDR")
                root = fallback.screen().root
                win = root.create_window(10, 30, 70, 50, 0, X.CopyFromParent)
                win.map()
                fallback.sync()
                with running([binary], env={**os.environ, "DISPLAY": fallback_name}):
                    wait_for("root-screen fallback without RandR", lambda:
                             fallback.get_input_focus().focus == win and rect(win, outer=True)[2] == 640 and
                             rect(win)[1] + rect(win, outer=True)[3] == 480)
                    press_shortcut(fallback, "period")
                    request_fullscreen(fallback, win, 1)
                    wait_for("root-screen fullscreen without RandR", lambda: rect(win) == (0, 0, 640, 480))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=("all", "monitors", "focus", "hints", "fullscreen", "borders"), default="all")
    case = parser.parse_args().case
    main(case)
    print(f"Window manager integration tests passed ({case}).")
