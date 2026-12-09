{% if flag?(:linux) %}
  # The runtime package provides this library even without the development symlink.
  @[Link(ldflags: "-l:libX11.so.6")]
  lib LibX11
  end
{% else %}
  @[Link("X11")]
  lib LibX11
  end
{% end %}

lib LibX11
  type Display = Void
  type GraphicsContext = Void
  type FontSet = Void
  alias Window = LibC::ULong
  alias Atom = LibC::ULong

  struct Color
    pixel : LibC::ULong
    red, green, blue : LibC::UShort
    flags : LibC::Char
    pad : LibC::Char
  end

  struct ClassHint
    res_name, res_class : UInt8*
  end

  struct TextProperty
    value : UInt8*
    encoding : Atom
    format : LibC::Int
    nitems : LibC::ULong
  end

  fun open_display = XOpenDisplay(name : UInt8*) : Display*
  fun close_display = XCloseDisplay(display : Display*) : LibC::Int
  fun default_root_window = XDefaultRootWindow(display : Display*) : Window
  fun query_pointer = XQueryPointer(display : Display*, window : Window, root : Window*, child : Window*,
                                    root_x : LibC::Int*, root_y : LibC::Int*, x : LibC::Int*, y : LibC::Int*, mask : LibC::UInt*) : LibC::Int
  fun query_tree = XQueryTree(display : Display*, window : Window, root : Window*,
                              parent : Window*, children : Window**, count : LibC::UInt*) : LibC::Int
  fun free = XFree(data : Void*) : LibC::Int

  # The first five fields of each window event match XAnyEvent. The last of
  # these names the recipient, which can be the parent of the affected window.
  struct AnyEvent
    type : LibC::Int
    serial : LibC::ULong
    send_event : LibC::Int
    display : Display*
    window : Window
  end

  struct ChildEvent
    header : AnyEvent
    window : Window
  end

  struct FocusEvent
    header : AnyEvent
    mode, detail : LibC::Int
  end

  struct KeyEvent
    header : AnyEvent
    root, subwindow : Window
    time : LibC::ULong
    x, y : LibC::Int
    x_root, y_root : LibC::Int
    state : LibC::UInt
    keycode : LibC::UInt
    same_screen : LibC::Int
  end

  struct ButtonEvent
    header : AnyEvent
    root, subwindow : Window
    time : LibC::ULong
    x, y : LibC::Int
    x_root, y_root : LibC::Int
    state : LibC::UInt
    button : LibC::UInt
    same_screen : LibC::Int
  end

  struct MotionEvent
    header : AnyEvent
    root, subwindow : Window
    time : LibC::ULong
    x, y : LibC::Int
    x_root, y_root : LibC::Int
    state : LibC::UInt
    is_hint : LibC::Char
    same_screen : LibC::Int
  end

  struct MappingEvent
    header : AnyEvent
    request : LibC::Int
    first_keycode : LibC::Int
    count : LibC::Int
  end

  struct PropertyEvent
    header : AnyEvent
    atom : Atom
    time : LibC::ULong
    state : LibC::Int
  end

  struct CrossingEvent
    header : AnyEvent
    root, subwindow : Window
    time : LibC::ULong
    x, y : LibC::Int
    x_root, y_root : LibC::Int
    mode : LibC::Int
    detail : LibC::Int
    same_screen : LibC::Int
    focus : LibC::Int
    state : LibC::UInt
  end

  struct ModifierKeymap
    max_keypermod : LibC::Int
    modifiermap : UInt8*
  end

  struct ConfigureEvent
    header : AnyEvent
    window : Window
    x, y : LibC::Int
    width, height : LibC::Int
    border_width : LibC::Int
    above : Window
    override_redirect : LibC::Int
  end

  struct ConfigureRequestEvent
    header : AnyEvent
    window : Window
    x, y : LibC::Int
    width, height : LibC::Int
    border_width : LibC::Int
    above : Window
    detail : LibC::Int
    value_mask : LibC::ULong
  end

  struct ClientMessageEvent
    header : AnyEvent
    message_type : Atom
    format : LibC::Int
    # The format-32 member of XClientMessageEvent.data is five native C longs.
    data : LibC::Long[5]
  end

  union Event
    type : LibC::Int
    any : AnyEvent
    child : ChildEvent
    client_message : ClientMessageEvent
    motion : MotionEvent
    button : ButtonEvent
    key : KeyEvent
    crossing : CrossingEvent
    focus : FocusEvent
    mapping : MappingEvent
    property_event : PropertyEvent
    configure : ConfigureEvent
    configure_request : ConfigureRequestEvent
    pad : LibC::Long[24]
  end

  struct SizeHints
    flags : LibC::Long
    x, y : LibC::Int
    width, height : LibC::Int
    min_width, min_height : LibC::Int
    max_width, max_height : LibC::Int
    width_inc, height_inc : LibC::Int
    min_aspect, max_aspect : LibC::Int[2]
    base_width, base_height : LibC::Int
    win_gravity : LibC::Int
  end

  struct WindowAttributes
    x, y : LibC::Int
    width, height : LibC::Int
    border_width : LibC::Int
    depth : LibC::Int
    visual : Void*
    root : Window
    window_class : LibC::Int
    bit_gravity, win_gravity : LibC::Int
    backing_store : LibC::Int
    backing_planes, backing_pixel : LibC::ULong
    save_under : LibC::Int
    colormap : LibC::ULong
    map_installed : LibC::Int
    map_state : LibC::Int
    all_event_masks, your_event_mask, do_not_propagate_mask : LibC::Long
    override_redirect : LibC::Int
    screen : Void*
  end

  struct WMHints
    flags : LibC::Long
    input : LibC::Int
    initial_state : LibC::Int
    icon_pixmap : LibC::ULong
    icon_window : Window
    icon_x, icon_y : LibC::Int
    icon_mask : LibC::ULong
    window_group : Window
  end

  struct SetWindowAttributes
    background_pixmap, background_pixel : LibC::ULong
    border_pixmap, border_pixel : LibC::ULong
    bit_gravity, win_gravity : LibC::Int
    backing_store : LibC::Int
    backing_planes, backing_pixel : LibC::ULong
    save_under : LibC::Int
    event_mask, do_not_propagate_mask : LibC::Long
    override_redirect : LibC::Int
    colormap : LibC::ULong
    cursor : LibC::ULong
  end

  struct CharMetrics
    lbearing, rbearing : LibC::Short
    width : LibC::Short
    ascent, descent : LibC::Short
    attributes : LibC::UShort
  end

  struct Rectangle
    x, y : LibC::Short
    width, height : LibC::UShort
  end

  struct FontSetExtents
    ink, logical : Rectangle
  end

  struct WindowChanges
    x, y : LibC::Int
    width, height : LibC::Int
    border_width : LibC::Int
    sibling : Window
    stack_mode : LibC::Int
  end

  struct ErrorEvent
    type : LibC::Int
    display : Display*
    resource_id : LibC::ULong
    serial : LibC::ULong
    error_code : UInt8
    request_code : UInt8
    minor_code : UInt8
  end

  alias ErrorHandler = Display*, ErrorEvent* -> LibC::Int

  KEY_PRESS         =  2
  BUTTON_PRESS      =  4
  BUTTON_RELEASE    =  5
  MOTION_NOTIFY     =  6
  EXPOSE            = 12
  ENTER_NOTIFY      =  7
  FOCUS_IN          =  9
  DESTROY_NOTIFY    = 17
  UNMAP_NOTIFY      = 18
  MAP_REQUEST       = 20
  CONFIGURE_NOTIFY  = 22
  CONFIGURE_REQUEST = 23
  PROPERTY_NOTIFY   = 28
  CLIENT_MESSAGE    = 33
  MAPPING_NOTIFY    = 34

  NOTIFY_NORMAL   = 0
  NOTIFY_INFERIOR = 2
  NOTIFY_POINTER  = 5

  SHIFT_MASK      = 1_u32 << 0
  LOCK_MASK       = 1_u32 << 1
  CONTROL_MASK    = 1_u32 << 2
  MOD4_MASK       = 1_u32 << 6
  ANY_MODIFIER    = 1_u32 << 15
  ANY_KEY         = 0
  GRAB_MODE_ASYNC = 1
  GRAB_MODE_SYNC  = 0
  REPLAY_POINTER  = 2
  MAPPING_POINTER = 2

  CW_X                       = LibC::ULong.new(1)
  CW_Y                       = LibC::ULong.new(1) << 1
  CW_WIDTH                   = LibC::ULong.new(1) << 2
  CW_HEIGHT                  = LibC::ULong.new(1) << 3
  CW_BACK_PIXEL              = LibC::ULong.new(1) << 1
  CW_OVERRIDE_REDIRECT       = LibC::ULong.new(1) << 9
  CW_EVENT_MASK              = LibC::ULong.new(1) << 11
  BUTTON_PRESS_MASK          = LibC::Long.new(1) << 2
  BUTTON_RELEASE_MASK        = LibC::Long.new(1) << 3
  POINTER_MOTION_MASK        = LibC::Long.new(1) << 6
  EXPOSURE_MASK              = LibC::Long.new(1) << 15
  ENTER_WINDOW_MASK          = LibC::Long.new(1) << 4
  STRUCTURE_NOTIFY_MASK      = LibC::Long.new(1) << 17
  SUBSTRUCTURE_NOTIFY_MASK   = LibC::Long.new(1) << 19
  SUBSTRUCTURE_REDIRECT_MASK = LibC::Long.new(1) << 20
  PROPERTY_CHANGE_MASK       = LibC::Long.new(1) << 22
  FOCUS_CHANGE_MASK          = LibC::Long.new(1) << 21

  XA_ATOM             = Atom.new(4)
  XA_WINDOW           = Atom.new(33)
  XA_WM_HINTS         = Atom.new(35)
  XA_WM_NAME          = Atom.new(39)
  URGENCY_HINT        = LibC::Long.new(1) << 8
  INPUT_HINT          = LibC::Long.new(1)
  XA_WM_NORMAL_HINTS  = Atom.new(40)
  XA_WM_TRANSIENT_FOR = Atom.new(68)
  P_RESIZE_INC        = LibC::Long.new(1) << 6
  P_ASPECT            = LibC::Long.new(1) << 7
  P_BASE_SIZE         = LibC::Long.new(1) << 8
  P_MIN_SIZE          = LibC::Long.new(1) << 4
  P_MAX_SIZE          = LibC::Long.new(1) << 5

  INPUT_OUTPUT     = 1
  INPUT_ONLY       = 2
  IS_VIEWABLE      = 2
  ICONIC_STATE     = 3
  REVERT_TO_PARENT = 2
  CURRENT_TIME     = 0

  SET_INPUT_FOCUS = 42

  BAD_WINDOW =  3
  BAD_MATCH  =  8
  BAD_ACCESS = 10

  fun default_screen = XDefaultScreen(display : Display*) : LibC::Int
  fun default_colormap = XDefaultColormap(display : Display*, screen : LibC::Int) : LibC::ULong
  fun alloc_named_color = XAllocNamedColor(display : Display*, colormap : LibC::ULong, name : UInt8*, screen_color : Color*, exact_color : Color*) : LibC::Int
  fun free_colors = XFreeColors(display : Display*, colormap : LibC::ULong, pixels : LibC::ULong*, count : LibC::Int, planes : LibC::ULong) : LibC::Int
  fun black_pixel = XBlackPixel(display : Display*, screen : LibC::Int) : LibC::ULong
  fun white_pixel = XWhitePixel(display : Display*, screen : LibC::Int) : LibC::ULong
  fun create_window = XCreateWindow(display : Display*, parent : Window, x : LibC::Int, y : LibC::Int,
                                    width : LibC::UInt, height : LibC::UInt, border_width : LibC::UInt,
                                    depth : LibC::Int, window_class : LibC::UInt, visual : Void*,
                                    mask : LibC::ULong, attributes : SetWindowAttributes*) : Window
  fun store_name = XStoreName(display : Display*, window : Window, name : UInt8*) : LibC::Int
  fun destroy_window = XDestroyWindow(display : Display*, window : Window) : LibC::Int
  fun create_gc = XCreateGC(display : Display*, drawable : Window, mask : LibC::ULong, values : Void*) : GraphicsContext*
  fun free_gc = XFreeGC(display : Display*, gc : GraphicsContext*) : LibC::Int
  fun create_font_set = XCreateFontSet(display : Display*, names : UInt8*, missing : UInt8***, count : LibC::Int*, default_string : UInt8**) : FontSet*
  fun free_font_set = XFreeFontSet(display : Display*, font : FontSet*)
  fun extents_of_font_set = XExtentsOfFontSet(font : FontSet*) : FontSetExtents*
  fun utf8_text_escapement = Xutf8TextEscapement(font : FontSet*, text : UInt8*, size : LibC::Int) : LibC::Int
  fun utf8_draw_string = Xutf8DrawString(display : Display*, drawable : Window, font : FontSet*, gc : GraphicsContext*, x : LibC::Int, y : LibC::Int, text : UInt8*, size : LibC::Int)
  fun gc_context = XGContextFromGC(gc : GraphicsContext*) : LibC::ULong
  fun query_text_extents = XQueryTextExtents(display : Display*, font : LibC::ULong, text : UInt8*, count : LibC::Int,
                                             direction : LibC::Int*, ascent : LibC::Int*, descent : LibC::Int*, metrics : CharMetrics*) : LibC::Int
  fun set_foreground = XSetForeground(display : Display*, gc : GraphicsContext*, pixel : LibC::ULong) : LibC::Int
  fun fill_rectangle = XFillRectangle(display : Display*, drawable : Window, gc : GraphicsContext*, x : LibC::Int, y : LibC::Int,
                                      width : LibC::UInt, height : LibC::UInt) : LibC::Int
  fun draw_string = XDrawString(display : Display*, drawable : Window, gc : GraphicsContext*, x : LibC::Int, y : LibC::Int,
                                text : UInt8*, length : LibC::Int) : LibC::Int
  fun set_error_handler = XSetErrorHandler(handler : ErrorHandler) : ErrorHandler
  fun select_input = XSelectInput(display : Display*, window : Window, mask : LibC::Long) : LibC::Int
  fun sync = XSync(display : Display*, discard : LibC::Int) : LibC::Int
  fun connection_number = XConnectionNumber(display : Display*) : LibC::Int
  fun pending = XPending(display : Display*) : LibC::Int
  fun next_event = XNextEvent(display : Display*, event : Event*) : LibC::Int
  fun get_transient_for_hint = XGetTransientForHint(display : Display*, window : Window, parent : Window*) : LibC::Int
  fun get_wm_normal_hints = XGetWMNormalHints(display : Display*, window : Window, hints : SizeHints*, supplied : LibC::Long*) : LibC::Int
  fun get_window_property = XGetWindowProperty(display : Display*, window : Window, property : Atom,
                                               offset : LibC::Long, length : LibC::Long, delete : LibC::Int, requested_type : Atom,
                                               actual_type : Atom*, format : LibC::Int*, count : LibC::ULong*, bytes_after : LibC::ULong*,
                                               data : UInt8**) : LibC::Int
  fun raise_window = XRaiseWindow(display : Display*, window : Window) : LibC::Int
  fun restack_windows = XRestackWindows(display : Display*, windows : Window*, count : LibC::Int) : LibC::Int
  fun get_window_attributes = XGetWindowAttributes(display : Display*, window : Window, attributes : WindowAttributes*) : LibC::Int
  fun map_window = XMapWindow(display : Display*, window : Window) : LibC::Int
  fun unmap_window = XUnmapWindow(display : Display*, window : Window) : LibC::Int
  fun add_to_save_set = XAddToSaveSet(display : Display*, window : Window) : LibC::Int
  fun remove_from_save_set = XRemoveFromSaveSet(display : Display*, window : Window) : LibC::Int
  fun move_resize_window = XMoveResizeWindow(display : Display*, window : Window, x : LibC::Int, y : LibC::Int,
                                             width : LibC::UInt, height : LibC::UInt) : LibC::Int
  fun configure_window = XConfigureWindow(display : Display*, window : Window, mask : LibC::UInt, changes : WindowChanges*) : LibC::Int
  fun send_event = XSendEvent(display : Display*, window : Window, propagate : LibC::Int, mask : LibC::Long, event : Event*) : LibC::Int
  fun intern_atom = XInternAtom(display : Display*, name : UInt8*, only_if_exists : LibC::Int) : Atom
  fun get_wm_protocols = XGetWMProtocols(display : Display*, window : Window, protocols : Atom**, count : LibC::Int*) : LibC::Int
  fun kill_client = XKillClient(display : Display*, resource : LibC::ULong) : LibC::Int
  fun alloc_wm_hints = XAllocWMHints : WMHints*
  fun set_wm_hints = XSetWMHints(display : Display*, window : Window, hints : WMHints*) : LibC::Int
  fun get_wm_hints = XGetWMHints(display : Display*, window : Window) : WMHints*
  fun get_class_hint = XGetClassHint(display : Display*, window : Window, hint : ClassHint*) : LibC::Int
  fun get_text_property = XGetTextProperty(display : Display*, window : Window, text : TextProperty*, property : Atom) : LibC::Int
  fun utf8_text_property_to_text_list = Xutf8TextPropertyToTextList(display : Display*, text : TextProperty*, list : UInt8***, count : LibC::Int*) : LibC::Int
  fun free_string_list = XFreeStringList(list : UInt8**)
  fun change_property = XChangeProperty(display : Display*, window : Window, property : Atom, type : Atom,
                                        format : LibC::Int, mode : LibC::Int, data : UInt8*, count : LibC::Int) : LibC::Int
  fun delete_property = XDeleteProperty(display : Display*, window : Window, property : Atom) : LibC::Int
  fun set_window_border_width = XSetWindowBorderWidth(display : Display*, window : Window, width : LibC::UInt) : LibC::Int
  fun set_window_border = XSetWindowBorder(display : Display*, window : Window, pixel : LibC::ULong) : LibC::Int
  fun set_input_focus = XSetInputFocus(display : Display*, window : Window, revert_to : LibC::Int, time : LibC::ULong) : LibC::Int
  fun get_input_focus = XGetInputFocus(display : Display*, window : Window*, revert_to : LibC::Int*) : LibC::Int
  fun allow_events = XAllowEvents(display : Display*, mode : LibC::Int, time : LibC::ULong) : LibC::Int
  fun string_to_keysym = XStringToKeysym(name : UInt8*) : LibC::ULong
  fun keysym_to_keycode = XKeysymToKeycode(display : Display*, keysym : LibC::ULong) : UInt8
  fun get_modifier_mapping = XGetModifierMapping(display : Display*) : ModifierKeymap*
  fun free_modifiermap = XFreeModifiermap(map : ModifierKeymap*) : LibC::Int
  fun refresh_keyboard_mapping = XRefreshKeyboardMapping(event : MappingEvent*) : LibC::Int
  fun grab_button = XGrabButton(display : Display*, button : LibC::UInt, modifiers : LibC::UInt, window : Window,
                                owner_events : LibC::Int, mask : LibC::UInt, pointer_mode : LibC::Int, keyboard_mode : LibC::Int,
                                confine_to : Window, cursor : LibC::ULong) : LibC::Int
  fun ungrab_button = XUngrabButton(display : Display*, button : LibC::UInt, modifiers : LibC::UInt, window : Window) : LibC::Int
  fun grab_key = XGrabKey(display : Display*, keycode : LibC::Int, modifiers : LibC::UInt, window : Window,
                          owner_events : LibC::Int, pointer_mode : LibC::Int, keyboard_mode : LibC::Int) : LibC::Int
  fun ungrab_key = XUngrabKey(display : Display*, keycode : LibC::Int, modifiers : LibC::UInt, window : Window) : LibC::Int
  fun next_request = XNextRequest(display : Display*) : LibC::ULong
  fun no_op = XNoOp(display : Display*) : LibC::Int
end

# Crystal-owned results for Xlib queries that allocate native memory.
module X11
  # XFree releases the pointer after the block. Copy any data that must outlive it.
  def self.with_xfree(pointer, &)
    yield pointer
  ensure
    LibX11.free(pointer) unless pointer.null?
  end

  # Returns the children in stacking order, or nil if XQueryTree fails.
  def self.children(display, window)
    return if LibX11.query_tree(display, window, out _, out _, out children, out count) == 0
    with_xfree(children) { Slice.new(children, count.to_i).to_a }
  end
end

lib LibC
  {% if flag?(:darwin) || flag?(:bsd) %}
    LC_CTYPE = 2
  {% else %}
    LC_CTYPE = 0
  {% end %}
  fun setlocale(category : Int, locale : Char*) : Char*
  fun dup(fd : Int) : Int
end

{% if flag?(:linux) %}
  @[Link(ldflags: "-l:libXrandr.so.2")]
  lib LibRandR
  end
{% else %}
  @[Link("Xrandr")]
  lib LibRandR
  end
{% end %}

lib LibRandR
  struct MonitorInfo
    name : LibX11::Atom
    primary : LibC::Int
    automatic : LibC::Int
    noutput : LibC::Int
    x, y : LibC::Int
    width, height : LibC::Int
    mwidth, mheight : LibC::Int
    outputs : LibC::ULong*
  end

  SCREEN_CHANGE   = 1 << 0
  CRTC_CHANGE     = 1 << 1
  OUTPUT_CHANGE   = 1 << 2
  RESOURCE_CHANGE = 1 << 6

  fun query_extension = XRRQueryExtension(display : LibX11::Display*, event_base : LibC::Int*, error_base : LibC::Int*) : LibC::Int
  fun query_version = XRRQueryVersion(display : LibX11::Display*, major : LibC::Int*, minor : LibC::Int*) : LibC::Int
  fun select_input = XRRSelectInput(display : LibX11::Display*, window : LibX11::Window, mask : LibC::Int)
  fun get_monitors = XRRGetMonitors(display : LibX11::Display*, window : LibX11::Window, active : LibC::Int, count : LibC::Int*) : MonitorInfo*
  fun free_monitors = XRRFreeMonitors(monitors : MonitorInfo*)
end

{% if flag?(:linux) %}
  @[Link(ldflags: "-l:libXinerama.so.1")]
  lib LibXinerama
  end
{% else %}
  @[Link("Xinerama")]
  lib LibXinerama
  end
{% end %}

lib LibXinerama
  struct ScreenInfo
    screen_number : LibC::Int
    x, y : LibC::Short
    width, height : LibC::Short
  end

  fun query_screens = XineramaQueryScreens(display : LibX11::Display*, count : LibC::Int*) : ScreenInfo*
end
