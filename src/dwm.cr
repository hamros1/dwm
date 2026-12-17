require "./x11"

module DWM
  # Edit this section, rebuild dwm, and restart it to use the new settings.
  module Config
    MOD   = LibX11::MOD4_MASK # Super
    SHIFT = LibX11::SHIFT_MASK
    CTRL  = LibX11::CONTROL_MASK

    # Strings are literal arguments. ActiveMonitor expands to dmenu's screen index.
    LAUNCHER = ["dmenu_run", "-b"]
    TERMINAL = [ENV["DWM_TERMINAL"]? || "alacritty"]

    LOGOUT = ["sh", "-c", "xmessage -center -buttons 'Cancel:1,Log out:0' -default Cancel 'End the DWM session?' && kill -TERM #{Process.pid}"]

    INITIAL_LAYOUT   = Layout::Columns
    ALTERNATE_LAYOUT = Layout::Floating
    MASTER_COUNT     =  1
    MASTER_PERCENT   = 55
    SNAP_DISTANCE    = 32
    RESIZE_HINTS     = true # Honor application size hints in tiled and monocle layouts.
    LOCK_FULLSCREEN  = true # Keep keyboard focus on the selected fullscreen client when cycling.

    SHOW_BAR       = true
    BAR_FONT       = "monospace:size=16" # Fontconfig family and point size.
    BAR_HEIGHT     = 34
    BAR_PADDING    =  5
    TAG_CELL_WIDTH = 28
    BAR_BACKGROUND = "black"
    BAR_FOREGROUND = "white"

    SHOW_SYSTEM_STATUS = true
    STATUS_INTERVAL    = 5 # Seconds between updates.
    STATUS_FILESYSTEM  = "/"
    CLOCK_FORMAT       = "%Y-%m-%d %H:%M:%S"
    {% raise "STATUS_INTERVAL must be positive" unless STATUS_INTERVAL > 0 %}

    BORDER_WIDTH    = 2 # Pixels on each edge. Zero hides the border.
    BORDER_NORMAL   = "#222222"
    BORDER_SELECTED = "#285577"
    {% unless 0 <= BORDER_WIDTH && BORDER_WIDTH <= 65535 %}
      {% raise "BORDER_WIDTH must fit an unsigned 16-bit X11 width" %}
    {% end %}

    # One X11 keysym per numbered tag, in order (up to 16 tags).
    TAG_KEYS = %w(1 2 3 4 5 6 7 8 9 0)
    {% unless 1 <= TAG_KEYS.size && TAG_KEYS.size <= 16 %}
      {% raise "TAG_KEYS must contain between 1 and 16 key names" %}
    {% end %}
    ALL_TAGS     = ((1_u32 << TAG_KEYS.size) - 1).to_u16
    INITIAL_VIEW = 1_u16 # Tag 1

    MOVE_BUTTON       = 1_u32
    RESIZE_BUTTON     = 3_u32
    TAG_BUTTON        = 1_u32
    TOGGLE_TAG_BUTTON = 3_u32
    LAYOUT_BUTTON     = 1_u32
    RETAG_MODIFIERS   = MOD | SHIFT # Either modifier on a tag click assigns the window.

    # Client window bindings use {X11 button, modifiers} and act on the clicked client.
    BUTTONS = {
      {MOVE_BUTTON, MOD}   => DragMode::Move,
      {2_u32, MOD}         => Keyboard::Action::ToggleFloating,
      {RESIZE_BUTTON, MOD} => DragMode::Resize,
    } of Tuple(UInt32, UInt32) => (Keyboard::Command | DragMode)

    BAR_BUTTONS = {
      {BarRegion::Layout, LAYOUT_BUTTON, 0_u32} => Keyboard::Action::PreviousLayout,
      {BarRegion::Layout, 3_u32, 0_u32}         => Layout::Monocle,
      {BarRegion::Title, 2_u32, 0_u32}          => Keyboard::Action::Promote,
      {BarRegion::Status, 2_u32, 0_u32}         => Spawn.new(TERMINAL),
    } of Tuple(BarRegion, UInt32, UInt32) => Keyboard::Command

    # Tag numbers start at 1. Matching rules combine tags. The last explicit floating setting wins.
    # An optional monitor name (e.g. monitor: "DP-1") comes from xrandr --listmonitors.
    RULES = [] of Rule

    DIRECTION_KEYS = {FocusDirection::Left => %w(h Left), FocusDirection::Down => %w(j Down),
                      FocusDirection::Up => %w(k Up), FocusDirection::Right => %w(l Right)}

    # Each row binds an X11 key name and modifier mask to a typed action.
    KEYS = [
      {"comma", MOD, ChangeMonitor.new(-1)},
      {"period", MOD, ChangeMonitor.new(1)},
      {"comma", MOD | SHIFT, ChangeMonitor.new(-1, send_window: true)},
      {"period", MOD | SHIFT, ChangeMonitor.new(1, send_window: true)},
      {"j", MOD | CTRL, Keyboard::Action::FocusNext},
      {"k", MOD | CTRL, Keyboard::Action::FocusPrevious},
      {"j", MOD | CTRL | SHIFT, MoveStack.new(1)},
      {"k", MOD | CTRL | SHIFT, MoveStack.new(-1)},
      {"Return", MOD | SHIFT, Keyboard::Action::Promote},
      {"Return", MOD, Spawn.new(TERMINAL)},
      {"d", MOD, Spawn.new(LAUNCHER)},
      {"b", MOD, Keyboard::Action::ToggleBar},
      {"q", MOD | SHIFT, Keyboard::Action::CloseWindow},
      {"e", MOD | SHIFT, Spawn.new(LOGOUT)},
      {"XF86AudioRaiseVolume", 0_u32, Spawn.new(%w(pactl set-sink-volume @DEFAULT_SINK@ +10%))},
      {"XF86AudioLowerVolume", 0_u32, Spawn.new(%w(pactl set-sink-volume @DEFAULT_SINK@ -10%))},
      {"XF86AudioMute", 0_u32, Spawn.new(%w(pactl set-sink-mute @DEFAULT_SINK@ toggle))},
      {"XF86AudioMicMute", 0_u32, Spawn.new(%w(pactl set-source-mute @DEFAULT_SOURCE@ toggle))},
      {"Tab", MOD, Keyboard::Action::PreviousView},
      {"Tab", MOD | SHIFT, Keyboard::Action::SendToPreviousView},
      {"i", MOD, AdjustMasterCount.new(1)},
      {"d", MOD | CTRL, AdjustMasterCount.new(-1)},
      {"h", MOD | CTRL, AdjustMasterWidth.new(-10)},
      {"l", MOD | CTRL, AdjustMasterWidth.new(10)},
      {"e", MOD, Layout::Columns},
      {"t", MOD, Layout::Tile},
      {"m", MOD, Layout::Monocle},
      {"f", MOD, Keyboard::Action::ToggleFullscreen},
      {"f", MOD | CTRL, Layout::Floating},
      {"space", MOD, Keyboard::Action::ToggleFocusMode},
      {"space", MOD | CTRL, Keyboard::Action::PreviousLayout},
      {"space", MOD | SHIFT, Keyboard::Action::ToggleFloating},
      {"minus", MOD, ViewTag.new(ALL_TAGS)},
      {"minus", MOD | SHIFT, MoveToTag.new(ALL_TAGS)},
    ] of Tuple(String, UInt32, Keyboard::Command)

    # Emits tag shortcuts first so an explicit KEYS entry can override a tag chord.
    def self.each_key(&)
      TAG_KEYS.each_with_index do |name, index|
        tag = 1_u16 << index
        yield name, MOD, ViewTag.new(tag)
        yield name, MOD | SHIFT, MoveToTag.new(tag)
        yield name, MOD | CTRL, ViewTag.new(tag, toggle: true)
        yield name, MOD | CTRL | SHIFT, MoveToTag.new(tag, toggle: true)
      end
      DIRECTION_KEYS.each do |direction, names|
        names.each do |name|
          yield name, MOD, direction
          yield name, MOD | SHIFT, SwapTile.new(direction)
        end
      end
      KEYS.each { |name, modifiers, action| yield name, modifiers, action }
    end
  end

  record Rule, app_class : Regex? = nil, instance : Regex? = nil, title : Regex? = nil,
    tags : Array(Int32) = [] of Int32, floating : Bool? = nil, monitor : String? = nil do
    # All configured patterns must match their respective X11 properties.
    def matches?(app_class, instance, title)
      matches_field?(@app_class, app_class) && matches_field?(@instance, instance) && matches_field?(@title, title)
    end

    private def matches_field?(pattern, value)
      return true unless pattern
      return false unless value
      pattern.matches?(value)
    end
  end

  record ViewTag, mask : UInt16, toggle : Bool = false
  record MoveToTag, mask : UInt16, toggle : Bool = false

  enum SpawnArgument
    ActiveMonitor
  end

  record Spawn, argv : Array(String) | Array(String | SpawnArgument) do
    # Expands the monitor argument at keypress time, then waits for the child on a separate fiber.
    def run(&) : Nil
      command = argv.map { |arg| arg.is_a?(SpawnArgument) ? yield.to_s : arg }
      return unless executable = command.first?
      spawn execute(executable, command.skip(1))
    end

    # Runs a command outside the WM using the default screen index.
    def run : Nil
      run { 0 }
    end

    private def execute(executable, args)
      Process.run(executable, args, error: STDERR)
    rescue ex : IO::Error
      STDERR.puts "Cannot launch #{executable}: #{ex.message}"
    end
  end

  enum Layout
    Columns
    Tile
    Monocle
    Floating
  end

  record AdjustMasterCount, delta : Int32
  record AdjustMasterWidth, percent : Int32
  record ChangeMonitor, step : Int32, send_window : Bool = false
  record MoveStack, step : Int32
  record SwapTile, direction : FocusDirection

  enum FocusDirection
    Left
    Right
    Up
    Down

    # Prefer tiles sharing a row or column, then the nearest edge and center line.
    def rank(origin, candidate)
      origin, candidate = candidate, origin if left? || up?
      if left? || right?
        gap = candidate.x - (origin.x + origin.width)
        start, span = origin.y, origin.height
        other_start, other_span = candidate.y, candidate.height
      else
        gap = candidate.y - (origin.y + origin.height)
        start, span = origin.x, origin.width
        other_start, other_span = candidate.x, candidate.width
      end
      return if gap < 0
      aligned = start < other_start + other_span && other_start < start + span
      center_distance = (2 * (start - other_start) + span - other_span).abs
      {aligned ? 0 : 1, gap, center_distance}
    end
  end

  record Geometry, x : Int32, y : Int32, width : Int32, height : Int32 do
    # Returns the shared area in root coordinates.
    def overlap(other)
      w = Math.min(x + width, other.x + other.width) - Math.max(x, other.x)
      h = Math.min(y + height, other.y + other.height) - Math.max(y, other.y)
      Math.max(0, w).to_i64 * Math.max(0, h)
    end

    # Translates a rectangle without resizing it.
    def translate(dx, dy)
      Geometry.new(x + dx, y + dy, width, height)
    end
  end

  enum DragMode
    Move
    Resize
  end

  record Drag, client : Client, button : UInt32, mode : DragMode, pointer_x : Int32, pointer_y : Int32, start : Geometry,
    screen : Geometry? = nil

  # ICCCM size hints describe the window interior, excluding its X11 border.
  struct SizeHints
    @min_ratio : Tuple(Int64, Int64)?
    @max_ratio : Tuple(Int64, Int64)?

    def initialize(hints : LibX11::SizeHints)
      flags = hints.flags
      @minimum = flags.bits_set?(LibX11::P_MIN_SIZE) ? {hints.min_width, hints.min_height} : {0, 0}
      @base = flags.bits_set?(LibX11::P_BASE_SIZE) ? {hints.base_width, hints.base_height} : @minimum
      @minimum = @base unless flags.bits_set?(LibX11::P_MIN_SIZE)
      @maximum = flags.bits_set?(LibX11::P_MAX_SIZE) ? {hints.max_width, hints.max_height} : {0, 0}
      @increment = flags.bits_set?(LibX11::P_RESIZE_INC) ? {hints.width_inc, hints.height_inc} : {1, 1}
      if flags.bits_set?(LibX11::P_ASPECT)
        @min_ratio = ratio(hints.min_aspect)
        @max_ratio = ratio(hints.max_aspect)
      end
      @aspect_base = flags.bits_set?(LibX11::P_BASE_SIZE) ? @base : {0, 0}
    end

    # A positive, identical minimum and maximum makes this a fixed-size client.
    def fixed?
      @minimum == @maximum && @minimum.all? { |n| n > 0 }
    end

    # Fits a requested interior to the available space and the client's size grid.
    def fit(width, height, limit_w, limit_h)
      w = fit_axis(0, width, limit_w)
      h = fit_axis(1, height, limit_h)
      base_w, base_h = @aspect_base.map { |n| Math.max(0, n) }
      preferred = {w, h}
      # Shrink along the grid first. At a minimum, grow the opposite axis instead.
      grow = false
      loop do
        cw, ch = w - base_w, h - base_h
        break if cw <= 0 || ch <= 0
        if (ratio = @max_ratio) && cw * ratio[1] > ch * ratio[0]
          if grow
            next_h = fit_axis(1, base_h + (cw * ratio[1] + ratio[0] - 1) // ratio[0], limit_h, up: true)
            return preferred if next_h <= h
            h = next_h
          else
            next_w = fit_axis(0, base_w + ch * ratio[0] // ratio[1], limit_w)
            grow = next_w == w
            w = next_w
          end
        elsif (ratio = @min_ratio) && cw * ratio[1] < ch * ratio[0]
          if grow
            next_w = fit_axis(0, base_w + (ch * ratio[0] + ratio[1] - 1) // ratio[1], limit_w, up: true)
            return preferred if next_w <= w
            w = next_w
          else
            next_h = fit_axis(1, base_h + cw * ratio[1] // ratio[0], limit_h)
            grow = next_h == h
            h = next_h
          end
        else
          break
        end
      end
      {w, h}
    end

    private def ratio(pair)
      {pair[0].to_i64, pair[1].to_i64} if pair[0] > 0 && pair[1] > 0
    end

    private def fit_axis(axis, requested, limit, *, up = false)
      limit = Math.max(1, limit)
      maximum = @maximum[axis]
      limit = Math.min(limit, maximum) if maximum > 0
      base = @base[axis].clamp(0, limit)
      minimum = @minimum[axis].clamp(Math.max(1, base), limit)
      step = Math.max(@increment[axis], 1)
      size = requested.clamp(minimum, limit).to_i
      aligned = size - (size - base) % step
      if aligned < minimum || (up && aligned < size)
        return aligned + step if aligned <= limit - step
      end
      Math.max(minimum, aligned)
    end
  end

  class Client
    property monitor : Monitor
    getter window : LibX11::Window
    # Width supplied by the application, restored when WM ownership ends.
    getter normal_border : Int32
    property restore_geometry : Geometry?
    property tags : UInt16
    property parent : Client?
    property title : String?
    getter dialogs = [] of Client
    property? accepts_input = true
    property? urgent = false
    property? takes_focus = false
    property? floating = false
    property? dialog_type = false
    property size_hints : SizeHints?
    property requested_geometry : Geometry
    property geometry : Geometry
    # A dragged dialog keeps its position relative to its owner.
    property drag_position : Tuple(Int32, Int32)?
    getter pending_unmaps = Set(LibC::ULong).new

    # Records the window's initial tags and the geometry requested by its application.
    def initialize(@monitor, @window, @normal_border, @tags, @requested_geometry)
      @geometry = @requested_geometry
      @notified_geometry = nil.as(Tuple(Geometry, Int32)?)
    end

    # Tells the client where its interior is. ICCCM section 4.1.5 wants root coordinates adjusted for the
    # border the client asked for, not the one we draw. The server's own ConfigureNotify gives the outer
    # corner, so without this Wine misplaces the pointer by our border and mouselook in games drifts.
    def notify_geometry(display, *, force = false)
      current = {@geometry, border}
      return if !force && @notified_geometry == current
      @notified_geometry = current
      offset = border - @normal_border
      header = LibX11::AnyEvent.new(type: LibX11::CONFIGURE_NOTIFY, display: display, window: @window)
      reply = LibX11::ConfigureEvent.new(header: header, window: @window, x: @geometry.x + offset, y: @geometry.y + offset,
        width: @geometry.width, height: @geometry.height, border_width: @normal_border)
      event = LibX11::Event.new(configure: reply)
      LibX11.send_event(display, @window, 0, LibX11::STRUCTURE_NOTIFY_MASK, pointerof(event))
    end

    # Moves saved root coordinates with the monitor, keeping dialog offsets relative.
    def translate(dx, dy)
      @requested_geometry = @requested_geometry.translate(dx, dy)
      @geometry = @geometry.translate(dx, dy)
      @restore_geometry = @restore_geometry.try &.translate(dx, dy)
      if (pos = @drag_position) && !@parent
        @drag_position = {pos[0] + dx, pos[1] + dy}
      end
    end

    # Applies the fields selected by XConfigureRequest, preserving the others.
    def apply_geometry_request(request)
      mask = request.value_mask
      previous = @requested_geometry
      if @drag_position && !@parent && (mask & (LibX11::CW_X | LibX11::CW_Y)) != 0
        previous = previous.copy_with(x: @geometry.x, y: @geometry.y)
        @drag_position = nil
      end
      @requested_geometry = Geometry.new(
        mask.bits_set?(LibX11::CW_X) ? request.x : previous.x,
        mask.bits_set?(LibX11::CW_Y) ? request.y : previous.y,
        mask.bits_set?(LibX11::CW_WIDTH) ? request.width : previous.width,
        mask.bits_set?(LibX11::CW_HEIGHT) ? request.height : previous.height)
    end

    # Fullscreen temporarily overrides the client's usual border and geometry.
    def fullscreen?
      !@restore_geometry.nil?
    end

    # Returns the border currently used to place the client.
    def border
      fullscreen? ? 0 : Config::BORDER_WIDTH
    end

    # Keeps transient dialogs and their fullscreen owner in the same stacking layer.
    def fullscreen_family? : Bool
      fullscreen? || @dialogs.any?(&.fullscreen_family?)
    end

    # Finds the top-level owner whose tags this client shares.
    def owner : Client
      @parent.try(&.owner) || self
    end

    # Includes the branch root so a dialog can never adopt itself or one of its descendants.
    def in_branch?(root) : Bool
      self == root || (@parent.try(&.in_branch?(root)) || false)
    end

    # Returns whether this client belongs to any tag in the view.
    def visible_on?(view)
      (@tags & view) != 0
    end

    # Tag masks are local to the monitor that owns this client.
    def visible?
      visible_on?(@monitor.view)
    end

    # Reports whether the client fixes both interior dimensions.
    def fixed?
      @size_hints.try(&.fixed?) || false
    end

    # Returns whether a parent or application hint requires floating placement.
    def auto_floating?
      @dialog_type || !@parent.nil? || fixed?
    end

    # Fits the hinted or requested client size and its border inside the work area.
    def floating_size(max_width, max_height)
      border = 2 * self.border
      limit_w, limit_h = Math.max(1, max_width - border), Math.max(1, max_height - border)
      w = Math.min(@requested_geometry.width, limit_w)
      h = Math.min(@requested_geometry.height, limit_h)
      if hints = @size_hints
        w, h = hints.fit(w, h, limit_w, limit_h)
      end
      {Math.min(w + border, max_width), Math.min(h + border, max_height)}
    end
  end

  class Keyboard
    enum Action
      FocusNext
      FocusPrevious
      Promote
      CloseWindow
      Quit
      PreviousView
      SendToPreviousView
      PreviousLayout
      ToggleBar
      ToggleFloating
      ToggleFullscreen
      ToggleFocusMode
    end

    alias ViewTag = DWM::ViewTag
    alias MoveToTag = DWM::MoveToTag
    alias Command = ChangeMonitor | Action | ViewTag | MoveToTag | Layout | AdjustMasterCount | AdjustMasterWidth | Spawn | FocusDirection | MoveStack | SwapTile

    @actions = {} of Tuple(UInt32, UInt32) => Command
    @buttons = {} of Tuple(UInt32, UInt32) => (Command | DragMode)
    @locks = [] of UInt32

    # Installs passive key grabs on the root window for the current keymap.
    def initialize(@display : LibX11::Display*, @root : LibX11::Window)
      refresh_bindings
    end

    # Looks up the shortcut, ignoring pointer button and keyboard group bits.
    def action(event : LibX11::KeyEvent)
      @actions[{event.keycode, event.state & 0xff_u32}]?
    end

    # Looks up the client binding for the button and current modifier state.
    def action(event : LibX11::ButtonEvent)
      @buttons[{event.button, event.state & 0xff_u32}]?
    end

    # Removes lock and pointer-button bits before matching a bar shortcut.
    def modifiers(state)
      @locks.reduce(state & 0xff_u32) { |mask, lock| mask & ~lock }
    end

    # Rebuilds the grabs after a keyboard or modifier mapping change.
    def refresh(event : LibX11::MappingEvent, clients)
      return if event.request == LibX11::MAPPING_POINTER
      LibX11.refresh_keyboard_mapping(pointerof(event))
      LibX11.ungrab_key(@display, LibX11::ANY_KEY, LibX11::ANY_MODIFIER, @root)
      refresh_bindings
      clients.each { |client| grab_buttons(client.window, client.monitor.active? && client == client.monitor.selected) }
    end

    # Installs client button grabs for each binding and lock combination.
    def grab_buttons(window, focused = false)
      LibX11.ungrab_button(@display, 0, LibX11::ANY_MODIFIER, window)
      unless focused
        # Freeze the first ordinary press until selection changes, then replay it to the application.
        LibX11.grab_button(@display, 0, LibX11::ANY_MODIFIER, window, 0, LibX11::BUTTON_PRESS_MASK.to_u32,
          LibX11::GRAB_MODE_SYNC, LibX11::GRAB_MODE_ASYNC, 0, 0)
      end
      mask = LibX11::BUTTON_PRESS_MASK | LibX11::BUTTON_RELEASE_MASK | LibX11::POINTER_MOTION_MASK
      @buttons.each_key do |(button, modifiers)|
        LibX11.grab_button(@display, button, modifiers, window, 0, mask.to_u32,
          LibX11::GRAB_MODE_ASYNC, LibX11::GRAB_MODE_ASYNC, 0, 0)
      end
    end

    private def keycode(name)
      LibX11.keysym_to_keycode(@display, LibX11.string_to_keysym(name))
    end

    private def refresh_bindings
      @actions.clear
      @buttons.clear
      @locks = lock_combinations
      Config.each_key { |name, modifiers, action| bind(name, modifiers, action) }
      Config::BUTTONS.each do |(button, modifiers), action|
        @locks.each { |lock| @buttons[{button, modifiers | lock}] = action }
      end
    end

    private def bind(name, modifiers, command)
      code = keycode(name)
      return if code.zero?
      @locks.each do |lock|
        mask = modifiers | lock
        LibX11.grab_key(@display, code, mask, @root, 0, LibX11::GRAB_MODE_ASYNC, LibX11::GRAB_MODE_ASYNC)
        @actions[{code.to_u32, mask}] = command
      end
    end

    private def lock_combinations
      locks = [0_u32, LibX11::LOCK_MASK]
      num_lock = keycode("Num_Lock")
      return locks if num_lock.zero?
      map = LibX11.get_modifier_mapping(@display)
      return locks if map.null?
      begin
        width = map.value.max_keypermod
        8.times do |slot|
          if width.times.any? { |i| map.value.modifiermap[slot * width + i] == num_lock }
            locks |= locks.map { |mask| mask | (1_u32 << slot) }
          end
        end
      ensure
        LibX11.free_modifiermap(map)
      end
      locks
    end
  end

  enum BarRegion
    Layout
    Title
    Status
  end

  # Pixel values are specific to the display's colormap.
  def self.color_pixel(display, colormap, name)
    if LibX11.alloc_named_color(display, colormap, name, out color, out _) == 0
      raise StartupError.new("Cannot allocate color #{name.inspect}")
    end
    color.pixel
  end

  module SystemStatus
    # Formats the available counters and local time as one bar update.
    def self.text
      [memory, disk, load, Time.local.to_s(Config::CLOCK_FORMAT)].compact.join(" | ")
    end

    private def self.memory
      values = File.read("/proc/meminfo").scan(/^(MemTotal|MemAvailable):[ \t]+(\d+) kB$/m)
        .to_h { |entry| {entry[1], entry[2].to_u64 * 1024} }
      if (total = values["MemTotal"]?) && (available = values["MemAvailable"]?) && available <= total
        "RAM #{(total - available).humanize_bytes}/#{total.humanize_bytes}"
      end
    rescue File::Error
      nil
    end

    private def self.disk
      {% if flag?(:linux) && flag?(:bits64) %}
        if LibC.statvfs(Config::STATUS_FILESYSTEM, out data) == 0
          "Disk #{(data.available_blocks.to_u64 * data.fragment_size).humanize_bytes} free"
        end
      {% end %}
    end

    private def self.load
      if load = File.read("/proc/loadavg")[/\A\d+(?:\.\d+)?/]?
        "Load #{load}"
      end
    rescue File::Error
      nil
    end
  end

  class Bar
    getter window
    getter height : Int32
    @shown = Config::SHOW_BAR
    @baseline_offset : Int32
    @background : LibXft::Color
    @foreground : LibXft::Color

    @selected = 0_u16
    @occupied = 0_u16
    @urgent = 0_u16
    @symbol = "[]="
    @title = ""
    @status = ""

    # Creates an X11 window for the tag row, outside the managed client list.
    def initialize(@display : LibX11::Display*, root, bounds : Geometry)
      screen = LibX11.default_screen(@display)
      @colormap = LibX11.default_colormap(@display, screen)
      @visual = LibX11.default_visual(@display, screen)
      @background = allocate_color(Config::BAR_BACKGROUND)
      @foreground = allocate_color(Config::BAR_FOREGROUND)
      @font = LibXft.font_open_name(@display, screen, Config::BAR_FONT)
      raise StartupError.new("Cannot load bar font #{Config::BAR_FONT.inspect}") if @font.null?
      @width = bounds.width
      @height = row_height(bounds.height)
      attrs = LibX11::SetWindowAttributes.new(background_pixel: @background.pixel, override_redirect: 1,
        event_mask: LibX11::EXPOSURE_MASK | LibX11::BUTTON_PRESS_MASK | LibX11::ENTER_WINDOW_MASK)
      mask = LibX11::CW_BACK_PIXEL | LibX11::CW_OVERRIDE_REDIRECT | LibX11::CW_EVENT_MASK
      @window = LibX11.create_window(@display, root, bounds.x, bounds.y, @width.to_u32, Math.max(@height, 1).to_u32,
        0, 0, LibX11::INPUT_OUTPUT, nil, mask, pointerof(attrs))
      LibX11.store_name(@display, @window, "dwm tag bar")
      @draw = LibXft.draw_create(@display, @window, @visual, @colormap)
      raise StartupError.new("Cannot create the bar drawing context") if @draw.null?
      @baseline_offset = @font.value.ascent - @font.value.descent
      LibX11.map_window(@display, @window) if @height > 0
    end

    # Changes visibility and updates the reserved height for this monitor.
    def toggle(bounds)
      @shown = !@shown
      resize(bounds)
    end

    # Fits the row to its monitor and reserves at least one pixel for clients.
    def resize(bounds)
      @width = bounds.width
      @height = row_height(bounds.height)
      if @height.zero?
        LibX11.unmap_window(@display, @window)
      else
        LibX11.move_resize_window(@display, @window, bounds.x, bounds.y, @width.to_u32, @height.to_u32)
        LibX11.map_window(@display, @window)
        draw
      end
    end

    # Maps a click in the rendered bar to its configured command.
    def action(event : LibX11::ButtonEvent, modifiers)
      return unless event.header.window == @window
      return unless event.y >= 0 && event.y < @height && 0 <= event.x < @width
      index = event.x // cell_width
      if index >= Config::TAG_KEYS.size
        region = if event.x < title_start
                   BarRegion::Layout
                 elsif event.x < status_start
                   BarRegion::Title
                 else
                   BarRegion::Status
                 end
        return Config::BAR_BUTTONS[{region, event.button, modifiers}]?
      end
      return unless event.button == Config::TAG_BUTTON || event.button == Config::TOGGLE_TAG_BUTTON
      mask = 1_u16 << index
      toggle = event.button == Config::TOGGLE_TAG_BUTTON
      if (event.state & Config::RETAG_MODIFIERS).zero?
        ViewTag.new(mask, toggle: toggle)
      else
        MoveToTag.new(mask, toggle: toggle)
      end
    end

    # Repaints the row when its tags, layout or focused title change.
    def update(selected, occupied, urgent, symbol, title)
      return if {@selected, @occupied, @urgent, @symbol, @title} == {selected, occupied, urgent, symbol, title}
      @selected, @occupied, @urgent, @symbol, @title = selected, occupied, urgent, symbol, title
      draw
    end

    # Repaints when the root window's status text changes.
    def status=(text)
      return if @status == text
      @status = text
      draw
    end

    # Paints the tags, layout, focused title and right-aligned status.
    def draw
      return if @height.zero?
      width = cell_width
      LibXft.draw_rect(@draw, pointerof(@background), 0, 0, @width.to_u32, @height.to_u32)
      Config::TAG_KEYS.size.times do |i|
        tag = 1_u16 << i
        x = i * width
        selected = (@selected & tag) != 0
        LibXft.draw_rect(@draw, pointerof(@foreground), x, 0, width.to_u32, @height.to_u32) if selected
        ink = selected ? @background : @foreground
        if @urgent.bits_set?(tag)
          LibXft.draw_rect(@draw, pointerof(ink), x + width // 4, 3, Math.max(1, width // 2).to_u32, 2)
        end
        label = (i + 1).to_s
        label_width = text_width(label)
        draw_text(label, x + (width - label_width) // 2, ink) if width >= label_width
        if (@occupied & tag) != 0
          inset = width // 4
          LibXft.draw_rect(@draw, pointerof(ink), x + inset, @height - 3, (width - 2 * inset).to_u32, 2)
        end
      end
      x = Config::TAG_KEYS.size * width
      draw_field(@symbol, x, Math.min(symbol_width, @width - x))
      x = title_start
      return if x >= @width
      status_x = status_start
      draw_field(@title, x, status_x - x)
      draw_field(@status, status_x, @width - status_x, right: true)
    end

    # Releases the graphics context and its window before the display closes.
    def close
      LibXft.draw_destroy(@draw)
      LibXft.font_close(@display, @font)
      LibXft.color_free(@display, @visual, @colormap, pointerof(@background))
      LibXft.color_free(@display, @visual, @colormap, pointerof(@foreground))
      LibX11.destroy_window(@display, @window)
    end

    private def allocate_color(name)
      if LibXft.color_alloc_name(@display, @visual, @colormap, name, out color) == 0
        raise StartupError.new("Cannot allocate bar color #{name.inspect}")
      end
      color
    end

    private def cell_width
      ((@width - symbol_width) // Config::TAG_KEYS.size).clamp(1, Config::TAG_CELL_WIDTH)
    end

    private def symbol_width
      text_width(@symbol) + 2 * Config::BAR_PADDING
    end

    private def title_start
      Config::TAG_KEYS.size * cell_width + symbol_width
    end

    private def status_start
      return @width if @status.empty?
      Math.max(title_start, @width - text_width(@status) - 2 * Config::BAR_PADDING)
    end

    private def text_width(text)
      LibXft.text_extents(@display, @font, text, text.bytesize, out extents)
      extents.x_off.to_i
    end

    private def draw_text(text, x, color = @foreground)
      LibXft.draw_string(@draw, pointerof(color), @font, x, (@height + @baseline_offset) // 2, text, text.bytesize)
    end

    private def draw_field(text, x, width, *, right = false)
      space = width - 2 * Config::BAR_PADDING
      return if text.empty? || space <= 0
      if text_width(text) > space
        overflow = (1..text.size).bsearch { |n| text_width(text[right ? -n : 0, n]) > space }
        if overflow
          count = overflow - 1
          text = text[right ? text.size - count : 0, count]
        end
      end
      x += space - text_width(text) if right
      draw_text(text, x + Config::BAR_PADDING)
    end

    private def row_height(screen_height)
      @shown ? Math.min(Config::BAR_HEIGHT, screen_height - 1) : 0
    end
  end

  class ClientProtocols
    getter window, wm_protocols, active_window
    @pending_time : LibC::ULong?
    @highlighted : Client?
    @normal_pixel : LibC::ULong
    @selected_pixel : LibC::ULong

    # Creates an offscreen input-only window for neutral focus and server timestamps.
    def initialize(@display : LibX11::Display*, @root : LibX11::Window, @keyboard : Keyboard = Keyboard.new(@display, @root))
      colormap = LibX11.default_colormap(@display, LibX11.default_screen(@display))
      @normal_pixel = DWM.color_pixel(@display, colormap, Config::BORDER_NORMAL)
      @selected_pixel = DWM.color_pixel(@display, colormap, Config::BORDER_SELECTED)
      @wm_protocols = LibX11.intern_atom(@display, "WM_PROTOCOLS", 0)
      @delete_window = LibX11.intern_atom(@display, "WM_DELETE_WINDOW", 0)
      @take_focus = LibX11.intern_atom(@display, "WM_TAKE_FOCUS", 0)
      @active_window = LibX11.intern_atom(@display, "_NET_ACTIVE_WINDOW", 0)
      @timestamp = LibX11.intern_atom(@display, "_DWM_TIMESTAMP", 0)
      attrs = LibX11::SetWindowAttributes.new(override_redirect: 1, event_mask: LibX11::PROPERTY_CHANGE_MASK)
      @window = LibX11.create_window(@display, @root, -1, -1, 1, 1, 0, 0, LibX11::INPUT_ONLY, nil,
        LibX11::CW_OVERRIDE_REDIRECT | LibX11::CW_EVENT_MASK, pointerof(attrs))
      LibX11.map_window(@display, @window)
    end

    # Updates the input model and reports whether either focus decision changed.
    def refresh(client)
      wm_hints = X11.with_xfree(LibX11.get_wm_hints(@display, client.window)) { |ptr| ptr.value unless ptr.null? }
      urgent = wm_hints.try(&.flags.bits_set?(LibX11::URGENCY_HINT)) || false
      input = !wm_hints || !wm_hints.flags.bits_set?(LibX11::INPUT_HINT) || wm_hints.input != 0
      if urgent != client.urgent?
        client.urgent = urgent
        if urgent && client.monitor.active? && client == client.monitor.selected
          set_urgent(client, false)
        else
          client.monitor.update_bar
        end
      end
      take_focus = supports?(client.window, @take_focus)
      changed = {input, take_focus} != {client.accepts_input?, client.takes_focus?}
      client.accepts_input, client.takes_focus = input, take_focus
      changed
    end

    # Updates the urgency bit while preserving the other ICCCM hints.
    def set_urgent(client, enabled)
      return if client.urgent? == enabled
      hints = LibX11.get_wm_hints(@display, client.window)
      hints = LibX11.alloc_wm_hints if hints.null? && enabled
      X11.with_xfree(hints) do
        next if hints.null?
        flags = hints.value.flags
        hints.value.flags = enabled ? flags | LibX11::URGENCY_HINT : flags & ~LibX11::URGENCY_HINT
        LibX11.set_wm_hints(@display, client.window, hints)
      end
      client.urgent = enabled
      client.monitor.update_bar
    end

    # A destroyed window can still be the last one we highlighted.
    def reset_border(client, *, destroyed = false)
      @highlighted = nil if @highlighted == client
      LibX11.set_window_border(@display, client.window, @normal_pixel) unless destroyed
    end

    # Selection is visible even when the application handles keyboard focus itself.
    def focus(client, time)
      if client != @highlighted
        if previous = @highlighted
          @keyboard.grab_buttons(previous.window)
          reset_border(previous)
        end
        if client
          @keyboard.grab_buttons(client.window, focused: true)
          LibX11.set_window_border(@display, client.window, @selected_pixel)
        end
        @highlighted = client
      end
      if time.zero?
        # Map, unmap and startup carry no timestamp. Ask X for one without blocking dispatch.
        @pending_time = LibX11.next_request(@display)
        LibX11.change_property(@display, @window, @timestamp, LibX11::XA_ATOM, 32, 0, nil, 0)
        return
      end
      @pending_time = nil
      set_urgent(client, false) if client && client.urgent?
      active = client && (client.accepts_input? || client.takes_focus?) ? client.window : LibX11::Window.new(0)
      LibX11.change_property(@display, @root, @active_window, LibX11::XA_WINDOW, 32, 0, pointerof(active).as(UInt8*), 1)
      target = client.try(&.window) || @root
      target = @window if client && !client.accepts_input?
      LibX11.set_input_focus(@display, target, LibX11::REVERT_TO_PARENT, time)
      send_protocol(client.window, @take_focus, time) if client && client.takes_focus?
    end

    # Completes only the latest outstanding focus request with the server's event time.
    def timestamp_received(event, selected)
      if event.atom == @timestamp && event.header.serial == @pending_time && event.header.send_event == 0
        focus(selected, event.time)
      end
    end

    # Focus events can be stale by dispatch time. Only reclaim a different managed client's subtree.
    def recover_focus(event, selected)
      return unless selected && !@pending_time && event.mode == LibX11::NOTIFY_NORMAL && event.detail < LibX11::NOTIFY_POINTER
      return if event.header.window == selected.window || event.header.send_event != 0
      LibX11.get_input_focus(@display, out current, out _)
      until current == event.header.window
        return if current <= 1 || current == @root || current == selected.window || current == @window
        return if LibX11.query_tree(@display, current, out _, out parent, out children, out _) == 0
        LibX11.free(children) unless children.null?
        current = parent
      end
      focus(selected, LibX11::CURRENT_TIME)
    end

    # Clients without WM_DELETE_WINDOW lose their X connection, including any sibling windows.
    def request_close(client, time)
      return unless client
      if supports?(client.window, @delete_window)
        send_protocol(client.window, @delete_window, time)
      else
        LibX11.kill_client(@display, client.window)
      end
    end

    private def supports?(window, protocol)
      return false if LibX11.get_wm_protocols(@display, window, out protocols, out count) == 0
      X11.with_xfree(protocols) { Slice.new(protocols, count).includes?(protocol) }
    end

    private def send_protocol(window, protocol, time)
      header = LibX11::AnyEvent.new(type: LibX11::CLIENT_MESSAGE, display: @display, window: window)
      data = StaticArray(LibC::Long, 5).new(0)
      data[0] = LibC::Long.new!(protocol)
      data[1] = LibC::Long.new!(time)
      message = LibX11::ClientMessageEvent.new(header: header, message_type: @wm_protocols, format: 32, data: data)
      event = LibX11::Event.new(client_message: message)
      LibX11.send_event(@display, window, 0, 0, pointerof(event))
    end
  end

  class Monitor
    property id : LibX11::Atom
    getter bounds : Geometry
    property? active = false
    getter bar
    getter clients = [] of Client
    getter selected : Client?
    getter view = Config::INITIAL_VIEW
    @previous_view = Config::INITIAL_VIEW
    getter layout_serial = LibC::ULong.new(0)
    @focus_history = [] of Client
    @master_count = Config::MASTER_COUNT
    @master_percent = Config::MASTER_PERCENT
    @layout = Config::INITIAL_LAYOUT
    @previous_layout = Config::ALTERNATE_LAYOUT

    # Creates the work area and bar for one logical monitor.
    def initialize(@display : LibX11::Display*, root, @id, @bounds, @protocols : ClientProtocols)
      @bar = Bar.new(@display, root, @bounds)
    end

    # Keeps the same tag and layout state when a monitor moves or resizes.
    def resize(bounds)
      return if bounds == @bounds
      @clients.each { |client| client.translate(bounds.x - @bounds.x, bounds.y - @bounds.y) }
      @bounds = bounds
      @bar.resize(bounds)
    end

    # Shows or hides this monitor's bar and refits clients to its work area.
    def toggle_bar
      @bar.toggle(@bounds)
      arrange
    end

    # Returns the most recently focused client in this monitor's view.
    def preferred_client
      @focus_history.find(&.visible_on?(@view))
    end

    # Inserts a newly managed window at the head of both orders.
    def attach(client)
      client.monitor = self
      @clients.unshift(client)
      @focus_history.unshift(client)
    end

    # Removes the window from both orders, even if its tag is hidden.
    def detach(client)
      @clients.delete(client)
      @focus_history.delete(client)
      @selected = nil if @selected == client
    end

    # Selects a client or restores the most recently focused visible one.
    def focus(client = preferred_client, *, time = LibX11::CURRENT_TIME, force = false)
      return if !force && client && client == @selected
      if client && client != @focus_history.first?
        @focus_history.delete(client)
        @focus_history.unshift(client)
        # Within each transient family, the most recently focused branch is on top.
        member = client
        while parent = member.parent
          parent.dialogs.delete(member)
          parent.dialogs << member
          member = parent
        end
      end
      @selected = client
      update_bar
      restack
      @protocols.focus(client, time) if active?
    end

    # Finds a managed client by its X window ID.
    def client_for(window)
      @clients.find { |client| client.window == window }
    end

    private def visible_clients
      clients = @clients.select(&.visible_on?(@view))
      # New clients are prepended. In columns they appear to the right.
      @layout.columns? ? clients.reverse! : clients
    end

    # Selects a view, or swaps back to the previous one when called without a mask.
    # Toggling a tag edits the active view and preserves the previous combination.
    def view_tag(mask = @previous_view, *, toggle = false, time = LibX11::CURRENT_TIME)
      tags = (toggle ? @view ^ mask : mask) & Config::ALL_TAGS
      return if tags.zero? || tags == @view
      previous = @view
      @previous_view = previous unless toggle
      @view = tags
      @clients.each do |client|
        visible = client.visible_on?(@view)
        next if visible == client.visible_on?(previous)
        visible ? show(client) : hide(client)
      end
      arrange
      focus(time: time) unless @selected.try(&.visible_on?(@view))
    end

    # Moves the selected family to the given tags, or to the previous view.
    def move_to_tag(mask = @previous_view, *, toggle = false, time = LibX11::CURRENT_TIME)
      return unless client = @selected
      tags = (toggle ? client.tags ^ mask : mask) & Config::ALL_TAGS
      return if tags.zero? || tags == client.tags
      owner = client.owner
      @clients.each do |member|
        next unless member.owner == owner
        member.tags = tags
        hide(member) unless member.visible_on?(@view)
      end
      return update_bar if client.visible?
      arrange
      focus(time: time)
    end

    # Maps a previously hidden client and removes its save-set entry.
    def show(client)
      LibX11.map_window(@display, client.window)
      LibX11.remove_from_save_set(@display, client.window)
    end

    # Keep hidden clients in the save set, including already-unmapped iconic windows at startup.
    def hide(client, *, mapped = true)
      # The server remaps hidden clients if the manager exits or disconnects.
      LibX11.add_to_save_set(@display, client.window)
      return unless mapped
      client.pending_unmaps << LibX11.next_request(@display)
      LibX11.unmap_window(@display, client.window)
    end

    # Cycles through visible clients in tile order.
    def cycle_focus(step, time)
      return if Config::LOCK_FULLSCREEN && @selected.try(&.fullscreen?)
      clients = visible_clients
      return if clients.empty?
      index = clients.index(@selected)
      target = index ? (index + step) % clients.size : 0
      focus(clients[target], time: time)
    end

    # Switches to the most recently focused visible client in the other layer.
    def toggle_focus_mode(time)
      return unless selected = @selected
      return if Config::LOCK_FULLSCREEN && selected.fullscreen?
      if other = @focus_history.find { |c| c.visible? && floating?(c) != floating?(selected) }
        focus(other, time: time)
      end
    end

    private def tiled_clients
      visible_clients.reject { |client| floating?(client) }
    end

    # Selects or swaps the neighboring tile on this monitor, stopping at its edge.
    def focus_direction(direction, time, *, swap = false)
      return if @layout.monocle?
      return unless (selected = @selected) && !floating?(selected)
      candidates = tiled_clients.compact_map do |client|
        direction.rank(selected.geometry, client.geometry).try { |rank| {rank, client} }
      end
      return unless nearest = candidates.min_by?(&.first)
      if swap
        @clients.swap(@clients.index!(selected), @clients.index!(nearest.last))
        arrange
      else
        focus(nearest.last, time: time)
      end
    end

    # Swaps visible tiles in layout order without changing focus or moving hidden clients.
    def move_stack(step)
      clients = tiled_clients
      return unless clients.size > 1 && (index = clients.index(@selected))
      neighbor = clients[(index + step) % clients.size]
      @clients.swap(@clients.index!(clients[index]), @clients.index!(neighbor))
      arrange
    end

    # Promotes the selected tiled client or the first stack client.
    def promote(time)
      return if @layout.columns?
      clients = tiled_clients
      return if clients.size < 2
      return unless selected = @selected
      return if floating?(selected)
      master = selected == clients.first ? clients[1] : selected
      @clients.delete(master)
      @clients.unshift(master)
      arrange
      focus(master, time: time)
    end

    # Refreshes the bar after a change to tag occupancy or selection.
    def update_bar
      occupied = @clients.reduce(0_u16) { |tags, client| tags | client.tags }
      symbol = case @layout
               when .monocle?
                 count = @clients.count { |c| c.visible_on?(@view) && !floating?(c) }
                 "[#{count}]"
               when .columns?  then "|||"
               when .floating? then "><>"
               else                 "[]="
               end
      urgent = @clients.reduce(0_u16) { |tags, client| client.urgent? ? tags | client.tags : tags }
      @bar.update(@view, occupied, urgent, symbol, @selected.try(&.title) || "")
    end

    # Selects a layout or swaps back to the previously used one.
    def set_layout(layout = @previous_layout)
      return if layout == @layout
      @previous_layout, @layout = @layout, layout
      arrange
    end

    # Adds or removes places in the master column. Zero gives the stack the whole width.
    def adjust_master_count(delta)
      @master_count = Math.max(0, @master_count + delta)
      arrange if @layout.tile?
    end

    # Adjusts the master column's percentage of the work area.
    def adjust_master_width(delta)
      return if @layout.floating?
      @master_percent = (@master_percent + delta).clamp(5, 95)
      arrange if @layout.tile?
    end

    # Returns whether the client uses application-requested geometry in this layout.
    def floating?(client)
      client.fullscreen? || @layout.floating? || client.floating? || client.auto_floating?
    end

    # Toggles the selected top-level window's participation in tiling.
    def toggle_floating
      return unless client = @selected
      return if client.auto_floating? || client.fullscreen?
      client.floating = !client.floating?
      arrange
    end

    # Reports whether the gesture applied. A tiled client detaches only past the snap distance.
    def drag(drag, pointer_x, pointer_y)
      client = drag.client
      dx, dy = pointer_x - drag.pointer_x, pointer_y - drag.pointer_y
      tiled = !floating?(client)
      return false if tiled && Math.max(dx.abs, dy.abs) <= Config::SNAP_DISTANCE
      start = drag.start
      x, y = start.x, start.y
      width, height = start.width, start.height
      if drag.mode.move?
        x = snap(x + dx, @bounds.x, @bounds.x + @bounds.width - width - 2 * client.border)
        y = snap(y + dy, @bounds.y + @bar.height, @bounds.y + @bounds.height - height - 2 * client.border)
      else
        return false if client.fixed?
        width, height = Math.max(1, width + dx), Math.max(1, height + dy)
      end
      client.drag_position = if parent = client.parent
                               {x - parent.geometry.x, y - parent.geometry.y}
                             else
                               {x, y}
                             end
      client.requested_geometry = client.requested_geometry.copy_with(width: width, height: height)
      if tiled
        client.floating = true
        arrange
      end
      place_floating(client, drag.screen || work_area) if drag.screen || !tiled
      true
    end

    private def snap(value, first, last)
      edge = (value - first).abs <= (value - last).abs ? first : last
      (value - edge).abs <= Config::SNAP_DISTANCE ? edge : value
    end

    # Places the visible windows and keeps their dialogs above them.
    def arrange
      update_bar
      roots = visible_clients.reject(&.parent)
      floating, tiled = roots.partition { |client| floating?(client) }
      floating.each { |client| place_floating(client) }
      case @layout
      when .columns?
        tile_row(tiled)
      when .monocle?
        tiled.each { |client| place(client, @bounds.x, @bounds.y + @bar.height, @bounds.width, @bounds.height - @bar.height, tiled: true) }
      else
        tile_clients(tiled)
      end
      restack
    end

    private def tile_row(clients)
      area = work_area
      x = area.x
      clients.each_with_index do |client, index|
        remaining = clients.size - index
        width = (area.x + area.width - x + remaining - 1) // remaining
        place(client, Math.min(x, area.x + area.width - 1), area.y, width, area.height, tiled: true)
        x += width
      end
    end

    private def tile_clients(clients)
      return tile_column(clients, 0, @bounds.width) unless 0 < @master_count < clients.size
      width = Math.max(1, @bounds.width * @master_percent // 100)
      x = Math.min(width, @bounds.width - 1)
      tile_column(clients.first(@master_count), 0, width)
      tile_column(clients.skip(@master_count), x, @bounds.width - x)
    end

    private def tile_column(clients, x, width)
      y = @bounds.y + @bar.height
      bottom = @bounds.y + @bounds.height
      clients.each_with_index do |client, index|
        remaining = clients.size - index
        height = (bottom - y + remaining - 1) // remaining
        place(client, @bounds.x + x, Math.min(y, bottom - 1), width, height, tiled: true)
        y += Math.min(height, client.geometry.height + 2 * client.border)
      end
    end

    private def restack
      # The focused fullscreen family covers the bar. Other fullscreen families yield to it or to ordinary clients.
      owners = @focus_history.select(&.visible_on?(@view)).map(&.owner).uniq
      fullscreen, normal = owners.partition(&.fullscreen_family?)
      floating, tiled = normal.partition { |client| floating?(client) }
      windows = [] of LibX11::Window
      if owner = @selected.try(&.owner)
        append_family(windows, owner) if fullscreen.delete(owner)
      end
      windows << @bar.window
      (floating + tiled + fullscreen).each { |client| append_family(windows, client) }
      LibX11.restack_windows(@display, windows, windows.size) if windows.size > 1
      # Restacking makes the server repeat each outer corner, so the interior position has to follow it.
      visible_clients.each &.notify_geometry(@display, force: true)
      # Ignore crossings caused by our moves and stacking changes.
      @layout_serial = LibX11.next_request(@display)
      LibX11.no_op(@display)
    end

    private def append_family(windows, client) : Nil
      client.dialogs.reverse_each { |dialog| append_family(windows, dialog) }
      windows << client.window
    end

    private def work_area
      @bounds.copy_with(y: @bounds.y + @bar.height, height: @bounds.height - @bar.height)
    end

    private def place_floating(client, area = work_area) : Nil
      return place(client, @bounds.x, @bounds.y, @bounds.width, @bounds.height) if client.fullscreen?
      width, height = client.floating_size(area.width, area.height)
      parent = client.parent
      if position = client.drag_position
        # A full-height or full-width tile can still be moved. Keep a strip reachable.
        x, y = position
        if parent
          x += parent.geometry.x
          y += parent.geometry.y
        end
        strip = Math.max(1, Config::SNAP_DISTANCE)
        reach_x, reach_y = Math.min(strip, width), Math.min(strip, height)
        x = x.clamp(area.x + reach_x - width, area.x + area.width - reach_x)
        y = y.clamp(area.y + reach_y - height, area.y + area.height - reach_y)
      else
        x, y = client.requested_geometry.x, client.requested_geometry.y
        if parent
          owner = parent.geometry
          x = owner.x + (owner.width + 2 * parent.border - width) // 2
          y = owner.y + (owner.height + 2 * parent.border - height) // 2
        end
        x = x.clamp(area.x, area.x + area.width - width)
        y = y.clamp(area.y, area.y + area.height - height)
      end
      place(client, x, y, width, height, area: area)
    end

    private def place(client, x, y, width, height, *, tiled = false, area = work_area)
      inner_width = Math.max(1, width - 2 * client.border)
      inner_height = Math.max(1, height - 2 * client.border)
      if tiled && Config::RESIZE_HINTS && (hints = client.size_hints)
        inner_width, inner_height = hints.fit(inner_width, inner_height, inner_width, inner_height)
      end
      client.geometry = Geometry.new(x, y, inner_width, inner_height)
      LibX11.move_resize_window(@display, client.window, x, y, inner_width.to_u32, inner_height.to_u32)
      client.notify_geometry(@display)
      client.dialogs.each { |dialog| place_floating(dialog, area) }
    end
  end

  class StartupError < Exception
  end

  class WindowManager
    @@claim_error = 0_u8
    @client_windows = [] of LibX11::Window
    @system_status = ""
    @drag : Drag?
    @randr_event : Int32?
    @monitors : Array(Monitor)
    @monitor : Monitor

    # Opens the default X display and manages its default screen until *stop* receives a signal or closes.
    def self.run(stop : Channel(Nil))
      # Xlib uses the C character locale when converting window titles.
      locale = LibC.setlocale(LibC::LC_CTYPE, "")
      if locale.null? || String.new(locale).in?("C", "POSIX")
        LibC.setlocale(LibC::LC_CTYPE, "C.UTF-8")
      end
      display = LibX11.open_display(nil)
      raise StartupError.new("Cannot open X display (DISPLAY=#{ENV["DISPLAY"]? || "unset"})") if display.null?

      previous_handler = LibX11.set_error_handler(->(_display, error) {
        @@claim_error = error.value.error_code
        0
      })
      begin
        root = LibX11.default_root_window(display)
        claim_root(display, root)
        new(display, root, stop).run
      ensure
        LibX11.close_display(display)
        LibX11.set_error_handler(previous_handler)
      end
    end

    private def self.claim_root(display, root)
      # XSelectInput reports ownership conflicts asynchronously via XErrorHandler.
      @@claim_error = 0_u8
      mask = LibX11::SUBSTRUCTURE_REDIRECT_MASK | LibX11::SUBSTRUCTURE_NOTIFY_MASK | LibX11::STRUCTURE_NOTIFY_MASK | LibX11::PROPERTY_CHANGE_MASK | LibX11::POINTER_MOTION_MASK
      LibX11.select_input(display, root, mask)
      LibX11.sync(display, 0)
      if @@claim_error == LibX11::BAD_ACCESS
        raise StartupError.new("Another window manager already manages this screen")
      elsif @@claim_error != 0
        raise StartupError.new("Cannot select root window events (X error #{@@claim_error})")
      end
      LibX11.set_error_handler(->(_display, error) {
        # A client can disappear or become unviewable before our request arrives.
        e = error.value
        unless e.error_code == LibX11::BAD_WINDOW || (e.error_code == LibX11::BAD_MATCH && e.request_code == LibX11::SET_INPUT_FOCUS)
          STDERR.puts "X error #{e.error_code} on request #{e.request_code} for 0x#{e.resource_id.to_s(16)}"
        end
        0
      })
    end

    private def initialize(@display : LibX11::Display*, @root : LibX11::Window, @stop : Channel(Nil))
      root = attributes(@root) || raise StartupError.new("Cannot read root window geometry")
      @keyboard = Keyboard.new(@display, @root)
      @protocols = ClientProtocols.new(@display, @root, @keyboard)
      @window_type = LibX11.intern_atom(@display, "_NET_WM_WINDOW_TYPE", 0)
      @dialog_type = LibX11.intern_atom(@display, "_NET_WM_WINDOW_TYPE_DIALOG", 0)
      @client_list = LibX11.intern_atom(@display, "_NET_CLIENT_LIST", 0)
      @icccm_state = LibX11.intern_atom(@display, "WM_STATE", 0)
      @wm_state = LibX11.intern_atom(@display, "_NET_WM_STATE", 0)
      @fullscreen = LibX11.intern_atom(@display, "_NET_WM_STATE_FULLSCREEN", 0)
      @supported = LibX11.intern_atom(@display, "_NET_SUPPORTED", 0)
      @wm_check = LibX11.intern_atom(@display, "_NET_SUPPORTING_WM_CHECK", 0)
      @wm_name = LibX11.intern_atom(@display, "_NET_WM_NAME", 0)
      @utf8 = LibX11.intern_atom(@display, "UTF8_STRING", 0)
      check = [@protocols.window]
      {@root, @protocols.window}.each { |window| write_atoms(window, @wm_check, check, LibX11::XA_WINDOW) }
      LibX11.change_property(@display, @protocols.window, @wm_name, @utf8, 8, 0, "dwm", 3)
      publish_client_list
      write_atoms(@root, @supported, [@supported, @wm_check, @wm_name, @window_type, @dialog_type, @wm_state, @fullscreen, @protocols.active_window, @client_list])
      @randr_event = watch_monitors
      @monitors = monitor_geometries(root.width, root.height).map do |id, bounds|
        Monitor.new(@display, @root, id, bounds, @protocols)
      end
      @monitor = @monitors.first
      if LibX11.query_pointer(@display, @root, out _, out _, out x, out y, out _, out _, out _) != 0
        @monitor = monitor_at(x, y) || @monitor
      end
      @monitor.active = true
      update_status
    end

    # Adopts viewable and iconic windows, then dispatches X events on the owning fiber.
    def run
      scan
      # Watch a duplicate so shutdown can interrupt the wait without closing
      # Xlib's descriptor. Only Xlib reads bytes from the connection.
      fd = LibC.dup(LibX11.connection_number(@display))
      raise IO::Error.from_errno("Cannot watch X connection") if fd < 0
      socket = IO::FileDescriptor.new(fd, blocking: true)
      socket.close_on_exec = true
      spawn close_on_stop(socket)

      next_status = Time.monotonic if Config::SHOW_SYSTEM_STATUS
      until socket.closed?
        if next_status && Time.monotonic >= next_status
          @system_status = SystemStatus.text
          update_status
          next_status = Time.monotonic + Config::STATUS_INTERVAL.seconds
        end
        if LibX11.pending(@display) == 0
          wait = next_status.try { |due| Math.max(0.seconds, due - Time.monotonic) }
          socket.wait_readable(wait, raise_if_closed: false) { }
        else
          LibX11.next_event(@display, out event)
          dispatch(event)
          Fiber.yield
        end
      end
    ensure
      socket.try &.close
      clients.each do |client|
        @protocols.reset_border(client)
        restore_geometry(client, client.normal_border)
        LibX11.delete_property(@display, client.window, @icccm_state)
      end
      {@supported, @wm_check, @protocols.active_window, @client_list}.each { |atom| LibX11.delete_property(@display, @root, atom) }
      @monitors.each(&.bar.close)
    end

    private def close_on_stop(socket)
      @stop.receive?
      socket.close
    end

    private def attributes(window)
      return if LibX11.get_window_attributes(@display, window, out attrs) == 0
      attrs
    end

    private def watch_monitors
      return if LibRandR.query_extension(@display, out base, out _) == 0
      return if LibRandR.query_version(@display, out major, out minor) == 0 || {major, minor} < {1, 5}
      mask = LibRandR::SCREEN_CHANGE | LibRandR::CRTC_CHANGE | LibRandR::OUTPUT_CHANGE | LibRandR::RESOURCE_CHANGE
      LibRandR.select_input(@display, @root, mask)
      base
    end

    private def monitor_geometries(width, height)
      root_screen = {LibX11::Atom.new(0), Geometry.new(0, 0, width, height)}
      return [root_screen] unless @randr_event
      list = LibRandR.get_monitors(@display, @root, 1, out count)
      return [root_screen] if list.null?
      begin
        screens = Slice.new(list, count).compact_map do |info|
          next unless info.width > 0 && info.height > 0
          {info.name, Geometry.new(info.x, info.y, info.width, info.height)}
        end
        return [root_screen] if screens.empty?
        screens.uniq(&.[1]).sort_by { |_, g| {g.x, g.y} }
      ensure
        LibRandR.free_monitors(list)
      end
    end

    private def refresh_monitors
      return unless root = attributes(@root)
      screens = monitor_geometries(root.width, root.height)
      return if screens == @monitors.map { |m| {m.id, m.bounds} }
      @drag = nil
      ids = screens.map(&.[0])
      removed = @monitors.reject { |m| ids.includes?(m.id) }
      @monitors = screens.map do |id, bounds|
        monitor = @monitors.find { |m| m.id == id }
        unless monitor
          # A logical split or rename can replace a monitor ID in the same location.
          if candidate = removed.max_by?(&.bounds.overlap(bounds))
            monitor = removed.delete(candidate) if candidate.bounds.overlap(bounds) > 0
          end
        end
        monitor ||= Monitor.new(@display, @root, id, bounds, @protocols)
        monitor.id = id
        monitor.resize(bounds)
        monitor
      end
      lost_focus = removed.includes?(@monitor)
      previous = @monitor.selected
      removed.each do |source|
        destination = monitor_for(source.bounds)
        source.clients.dup.reverse_each { |c| relocate(c, destination, c.tags) }
        source.bar.close
        if source == @monitor
          source.active = false
          @monitor = destination
          destination.active = true
        end
      end
      update_status
      @monitors.each do |m|
        m.arrange
        m.focus unless m.selected || (m.active? && lost_focus)
      end
      if lost_focus
        target = previous && previous.visible_on?(@monitor.view) ? previous : @monitor.preferred_client
        @monitor.focus(target, force: true)
      end
    end

    private def clients
      @monitors.flat_map(&.clients)
    end

    private def client_for(window)
      @monitors.each.compact_map(&.client_for(window)).first?
    end

    private def monitor_for_bar(window)
      @monitors.find { |monitor| monitor.bar.window == window }
    end

    private def monitor_at(x, y)
      @monitors.find { |m| m.bounds.x <= x < m.bounds.x + m.bounds.width && m.bounds.y <= y < m.bounds.y + m.bounds.height }
    end

    private def monitor_for(bounds)
      @monitors.max_by do |m|
        g = m.bounds
        distance = (g.x + g.width // 2 - bounds.x - bounds.width // 2).abs +
                   (g.y + g.height // 2 - bounds.y - bounds.height // 2).abs
        {g.overlap(bounds), -distance}
      end
    end

    private def focus_monitor(monitor, client = monitor.preferred_client, time = LibX11::CURRENT_TIME)
      changed = monitor != @monitor
      @monitor.active = false
      @monitor = monitor
      monitor.active = true
      monitor.focus(client, time: time, force: changed)
    end

    private def relocate(client, destination, tags, translate = true)
      source = client.monitor
      visible = client.visible_on?(source.view)
      if translate && source != destination
        client.translate(destination.bounds.x - source.bounds.x, destination.bounds.y - source.bounds.y)
      end
      assign_monitor(client, destination)
      client.tags = tags
      if visible != client.visible_on?(destination.view)
        visible ? destination.hide(client) : destination.show(client)
      end
    end

    private def send_family(client, destination, time, translate = true)
      source = client.monitor
      owner = client.owner
      @drag = nil if @drag.try(&.client.owner) == owner
      source.clients.select { |c| c.owner == owner }.reverse_each do |member|
        relocate(member, destination, destination.view, translate)
      end
      source.arrange
      source.focus(time: time) unless source.selected
      destination.arrange
      destination.focus(client, time: time)
    end

    private def scan
      return unless windows = X11.children(@display, @root)
      adopted = windows.compact_map do |window|
        next unless attrs = attributes(window)
        mapped = attrs.map_state == LibX11::IS_VIEWABLE
        next unless mapped || iconic?(window)
        if client = track(window, attrs, defer_parent: true)
          {client, mapped}
        end
      end
      publish_client_list
      # Stacking order can put a dialog before its owner during startup.
      clients.reverse_each { |client| attach_parent(client) }
      clients.each { |client| apply_rules(client) unless client.parent }
      adopted.each do |client, mapped|
        owner = client.owner
        assign_monitor(client, owner.monitor)
        client.tags = owner.tags
        if client.visible?
          LibX11.map_window(@display, client.window) unless mapped
        else
          client.monitor.hide(client, mapped: mapped)
        end
      end
      @monitors.each do |monitor|
        monitor.arrange
        monitor.focus
      end
    end

    private def iconic?(window)
      status = LibX11.get_window_property(@display, window, @icccm_state, 0, 1, 0, @icccm_state,
        out type, out format, out count, out _, out data)
      X11.with_xfree(data) do
        status.zero? && type == @icccm_state && format == 32 && count == 1 && data.as(LibC::Long*).value == LibX11::ICONIC_STATE
      end
    end

    private def track(window, attrs, *, defer_parent = false)
      return unless attrs.override_redirect == 0 && attrs.window_class == LibX11::INPUT_OUTPUT
      if existing = client_for(window)
        return existing
      end
      geometry = Geometry.new(attrs.x, attrs.y, attrs.width, attrs.height)
      monitor = defer_parent ? monitor_for(geometry) : @monitor
      client = Client.new(monitor, window, attrs.border_width, monitor.view, geometry)
      LibX11.set_window_border_width(@display, window, client.border.to_u32)
      @protocols.reset_border(client)
      monitor.attach(client)
      @client_windows << window
      publish_client_list unless defer_parent
      write_atoms(window, @icccm_state, StaticArray[LibC::Long.new(1), LibC::Long.new(0)], @icccm_state)
      @keyboard.grab_buttons(window)
      LibX11.select_input(@display, window, LibX11::ENTER_WINDOW_MASK | LibX11::PROPERTY_CHANGE_MASK | LibX11::FOCUS_CHANGE_MASK)
      client.title = window_title(window)
      client.size_hints = size_hints(window)
      client.dialog_type = atom_list(window, @window_type).includes?(@dialog_type)
      set_fullscreen(client, true) if atom_list(window, @wm_state).includes?(@fullscreen)
      unless defer_parent
        attach_parent(client)
        if parent = client.parent
          client.tags = parent.tags
          assign_monitor(client, parent.monitor)
        else
          apply_rules(client)
        end
        LibX11.add_to_save_set(@display, window) unless client.visible?
      end
      @protocols.refresh(client)
      client
    end

    private def assign_monitor(client, destination)
      return if destination == client.monitor
      client.monitor.detach(client)
      destination.attach(client)
    end

    private def attach_parent(client)
      if LibX11.get_transient_for_hint(@display, client.window, out window) != 0
        parent = client_for(window)
      end
      return false if parent == client.parent || parent.try(&.in_branch?(client))
      client.parent.try &.dialogs.delete(client)
      client.parent = parent
      parent.try &.dialogs.push(client)
      if client.drag_position
        client.drag_position = parent ? nil : {client.geometry.x, client.geometry.y}
      end
      true
    end

    private def transient_changed(client, time)
      return unless attach_parent(client)
      source = client.monitor
      if parent = client.parent
        destination = parent.monitor
        source.clients.select(&.in_branch?(client)).reverse_each do |member|
          relocate(member, destination, parent.tags)
        end
      end
      @drag = nil if @drag.try(&.client.in_branch?(client))
      source.arrange
      source.focus(time: time) unless source.selected.try(&.visible?)
      if destination && destination != source
        destination.arrange
        destination.focus(time: time) unless destination.selected
      end
    end

    private def size_hints(window)
      return if LibX11.get_wm_normal_hints(@display, window, out hints, out _) == 0
      SizeHints.new(hints)
    end

    private def apply_rules(client)
      return if Config::RULES.empty?
      app_class, instance = window_class(client.window)
      destination = client.monitor
      tags = 0_u16
      Config::RULES.each do |rule|
        next unless rule.matches?(app_class, instance, client.title)
        rule.tags.each { |n| tags |= 1_u16 << (n - 1) if 1 <= n <= Config::TAG_KEYS.size }
        if name = rule.monitor
          id = LibX11.intern_atom(@display, name, 1)
          destination = @monitors.find { |m| m.id == id } || destination unless id.zero?
        end
        floating = rule.floating
        client.floating = floating unless floating.nil?
      end
      assign_monitor(client, destination)
      client.tags = tags.zero? ? destination.view : tags
    end

    private def window_class(window)
      return {nil, nil} if LibX11.get_class_hint(@display, window, out hint) == 0
      names = {hint.res_class, hint.res_name}
      begin
        names.map { |name| String.new(name).scrub unless name.null? }
      ensure
        names.each { |name| LibX11.free(name) unless name.null? }
      end
    end

    private def window_title(window)
      text_property(window, @wm_name) || text_property(window, LibX11::XA_WM_NAME)
    end

    private def update_status
      status = text_property(@root, LibX11::XA_WM_NAME) || @system_status
      @monitors.each { |m| m.bar.status = status }
    end

    private def text_property(window, property)
      return if LibX11.get_text_property(@display, window, out text, property) == 0
      X11.with_xfree(text.value) do
        return if text.format != 8 || text.nitems.zero? || (property == @wm_name && text.encoding != @utf8)
        first_text_string(text)
      end
    end

    private def first_text_string(text)
      return if LibX11.utf8_text_property_to_text_list(@display, pointerof(text), out list, out count) < 0
      begin
        return unless count > 0
        value = String.new(list[0])
        value unless value.empty?
      ensure
        LibX11.free_string_list(list) unless list.null?
      end
    end

    private def atom_list(window, property)
      atoms = [] of LibX11::Atom
      offset = LibC::Long.new(0)
      loop do
        status = LibX11.get_window_property(@display, window, property, offset, 256, 0,
          LibX11::XA_ATOM, out type, out format, out count, out remaining, out data)
        X11.with_xfree(data) do
          return atoms unless status.zero? && type == LibX11::XA_ATOM && format == 32 && count > 0
          # Xlib stores each format-32 atom in a native unsigned long.
          atoms.concat(Slice.new(data.as(LibX11::Atom*), count.to_i))
        end
        break if remaining.zero?
        offset += count.to_i
      end
      atoms
    end

    private def publish_client_list
      write_atoms(@root, @client_list, @client_windows, LibX11::XA_WINDOW)
    end

    private def write_atoms(window, property, atoms, type = LibX11::XA_ATOM)
      LibX11.change_property(@display, window, property, type, 32, 0, atoms.to_unsafe.as(UInt8*), atoms.size)
    end

    private def restore_geometry(client, border_width)
      LibX11.set_window_border_width(@display, client.window, border_width.to_u32)
      return unless geometry = client.restore_geometry
      client.restore_geometry = nil
      LibX11.move_resize_window(@display, client.window, geometry.x, geometry.y, geometry.width.to_u32, geometry.height.to_u32)
      client.geometry = geometry
      client.notify_geometry(@display)
    end

    private def set_fullscreen(client, enabled)
      return if enabled == client.fullscreen?
      @drag = nil if @drag.try(&.client) == client
      if enabled
        client.restore_geometry = client.geometry
        LibX11.set_window_border_width(@display, client.window, 0)
      else
        restore_geometry(client, Config::BORDER_WIDTH)
      end
    end

    private def state_request(message)
      return unless message.format == 32
      return unless client = client_for(message.header.window)
      if message.message_type == @protocols.active_window
        @protocols.set_urgent(client, true) unless client == @monitor.selected
        return
      end
      return unless message.message_type == @wm_state
      data = message.data
      return unless data[1] == @fullscreen || data[2] == @fullscreen
      enabled = case data[0]
                when 0 then false
                when 1 then true
                when 2 then !client.fullscreen?
                else        return
                end
      update_fullscreen(client, enabled)
    end

    private def update_fullscreen(client, enabled)
      return if client.fullscreen? == enabled
      atoms = atom_list(client.window, @wm_state)
      atoms.delete(@fullscreen)
      atoms << @fullscreen if enabled
      write_atoms(client.window, @wm_state, atoms)
      set_fullscreen(client, enabled)
      client.monitor.arrange if client.visible?
    end

    private def property_changed(event)
      if event.header.window == @root
        update_status if event.atom == LibX11::XA_WM_NAME
        return
      end
      return @protocols.timestamp_received(event, @monitor.selected) if event.header.window == @protocols.window
      return unless client = client_for(event.header.window)
      case event.atom
      when LibX11::XA_WM_TRANSIENT_FOR
        return transient_changed(client, event.time)
      when @wm_name, LibX11::XA_WM_NAME
        client.title = window_title(client.window)
        client.monitor.update_bar if client == client.monitor.selected
        return
      when LibX11::XA_WM_HINTS, @protocols.wm_protocols
        @protocols.focus(client, event.time) if @protocols.refresh(client) && client == @monitor.selected
        return
      when LibX11::XA_WM_NORMAL_HINTS
        hints = size_hints(client.window)
        return if client.size_hints == hints
        client.size_hints = hints
      when @window_type
        dialog = atom_list(client.window, @window_type).includes?(@dialog_type)
        return if client.dialog_type? == dialog
        client.dialog_type = dialog
      else
        return
      end
      client.monitor.arrange if client.visible?
    end

    private def dispatch(event) : Nil
      if (base = @randr_event) && (base <= event.type <= base + 1)
        refresh_monitors
        return
      end
      case event.type
      when LibX11::CLIENT_MESSAGE
        state_request(event.client_message)
      when LibX11::KEY_PRESS
        if action = @keyboard.action(event.key)
          handle_action(action, event.key.time)
        end
      when LibX11::BUTTON_PRESS
        button_press(event.button)
      when LibX11::FOCUS_IN
        @protocols.recover_focus(event.focus, @monitor.selected) if client_for(event.any.window)
      when LibX11::MOTION_NOTIFY
        if drag = @drag
          drag.client.monitor.drag(drag, event.motion.x_root, event.motion.y_root) if drag.client.visible?
        elsif event.motion.header.window == @root && @monitors.size > 1
          hovered = client_for(event.motion.subwindow)
          monitor = hovered.try(&.monitor) || monitor_at(event.motion.x_root, event.motion.y_root)
          if monitor && monitor != @monitor
            focus_monitor(monitor, hovered || monitor.preferred_client, event.motion.time)
          end
        end
      when LibX11::BUTTON_RELEASE
        finish_drag(event.button)
      when LibX11::EXPOSE
        monitor_for_bar(event.any.window).try &.bar.draw
      when LibX11::MAPPING_NOTIFY
        @keyboard.refresh(event.mapping, clients)
      when LibX11::PROPERTY_NOTIFY
        property_changed(event.property_event)
      when LibX11::MAP_REQUEST
        window = event.child.window
        return unless attrs = attributes(window)
        client = track(window, attrs)
        return client.monitor.update_bar if client && !client.visible?
        LibX11.map_window(@display, window)
        return unless client
        client.monitor.arrange
        client.monitor.focus(client)
      when LibX11::UNMAP_NOTIFY, LibX11::DESTROY_NOTIFY
        unmanage(event)
      when LibX11::ENTER_NOTIFY
        return if @drag
        crossing = event.crossing
        return unless crossing.mode == LibX11::NOTIFY_NORMAL && crossing.detail != LibX11::NOTIFY_INFERIOR
        if client = client_for(crossing.header.window)
          return if crossing.header.serial < client.monitor.layout_serial
          focus_monitor(client.monitor, client, crossing.time) if client.visible?
        elsif monitor = monitor_for_bar(crossing.header.window)
          return if crossing.header.serial < monitor.layout_serial
          focus_monitor(monitor, time: crossing.time) unless monitor == @monitor
        end
      when LibX11::CONFIGURE_REQUEST
        configure(event.configure_request)
      when LibX11::CONFIGURE_NOTIFY
        refresh_monitors if event.configure.window == @root
      end
    end

    private def button_press(event)
      if monitor = monitor_for_bar(event.header.window)
        focus_monitor(monitor, time: event.time) unless monitor == @monitor
        if action = monitor.bar.action(event, @keyboard.modifiers(event.state))
          handle_action(action, event.time)
        end
      elsif !@drag
        unless action = @keyboard.action(event)
          if (client = client_for(event.header.window)) && client.visible?
            focus_monitor(client.monitor, client, event.time)
          end
          LibX11.allow_events(@display, LibX11::REPLAY_POINTER, event.time)
          return
        end
        return unless client = client_for(event.header.window)
        return unless client.visible?
        focus_monitor(client.monitor, client, event.time)
        if action.is_a?(DragMode)
          return if client.fullscreen?
          if @monitors.size > 1 && !client.parent && (root = attributes(@root))
            screen = Geometry.new(0, 0, root.width, root.height)
          end
          @drag = Drag.new(client, event.button, action, event.x_root, event.y_root, client.geometry, screen)
        else
          handle_action(action, event.time)
        end
      end
    end

    private def finish_drag(event)
      return unless (drag = @drag) && drag.button == event.button
      @drag = nil
      client = drag.client
      return unless drag.screen && client.visible?
      return if {event.x_root, event.y_root} == {drag.pointer_x, drag.pointer_y} && client.geometry == drag.start
      source = client.monitor
      return unless source.drag(drag, event.x_root, event.y_root)
      g = client.geometry
      outer = g.copy_with(width: g.width + 2 * client.border, height: g.height + 2 * client.border)
      # On an exact tie (including a gap between monitors), keep the current owner.
      destination = @monitors.max_by { |m| {m.bounds.overlap(outer), m == source ? 1 : 0} }
      return source.arrange if destination == source
      client.floating = true unless client.auto_floating?
      send_family(client, destination, event.time, translate: false)
      # On transfer, snap a move to the destination's edges and bar.
      destination.drag(drag.copy_with(screen: nil), event.x_root, event.y_root) if drag.mode.move?
      focus_monitor(destination, client, event.time)
    end

    private def change_monitor(action, time)
      return if @monitors.size < 2
      destination = @monitors[(@monitors.index!(@monitor) + action.step) % @monitors.size]
      if action.send_window
        return unless client = @monitor.selected
        send_family(client, destination, time)
      else
        focus_monitor(destination, time: time)
      end
    end

    private def handle_action(action : Keyboard::Command, time) : Nil
      case action
      in Keyboard::Action  then handle_key_action(action, time)
      in ChangeMonitor     then change_monitor(action, time)
      in FocusDirection    then @monitor.focus_direction(action, time)
      in SwapTile          then @monitor.focus_direction(action.direction, time, swap: true)
      in MoveStack         then @monitor.move_stack(action.step)
      in Layout            then @monitor.set_layout(action)
      in AdjustMasterCount then @monitor.adjust_master_count(action.delta)
      in AdjustMasterWidth then @monitor.adjust_master_width(action.percent)
      in ViewTag           then @monitor.view_tag(action.mask, toggle: action.toggle, time: time)
      in MoveToTag         then @monitor.move_to_tag(action.mask, toggle: action.toggle, time: time)
      in Spawn             then action.run { launcher_monitor_index }
      end
    end

    private def handle_key_action(action, time)
      case action
      in .focus_next?            then @monitor.cycle_focus(1, time)
      in .focus_previous?        then @monitor.cycle_focus(-1, time)
      in .promote?               then @monitor.promote(time)
      in .close_window?          then @protocols.request_close(@monitor.selected, time)
      in .quit?                  then @stop.close
      in .previous_view?         then @monitor.view_tag(time: time)
      in .send_to_previous_view? then @monitor.move_to_tag(time: time)
      in .previous_layout?       then @monitor.set_layout
      in .toggle_bar?            then @monitor.toggle_bar
      in .toggle_floating?       then @monitor.toggle_floating
      in .toggle_focus_mode?     then @monitor.toggle_focus_mode(time)
      in .toggle_fullscreen?
        return unless client = @monitor.selected
        update_fullscreen(client, !client.fullscreen?)
      end
    end

    # dmenu uses Xinerama's array order, which can differ from RandR's spatial order.
    private def launcher_monitor_index
      screens = LibXinerama.query_screens(@display, out count)
      return 0 if screens.null?
      X11.with_xfree(screens) do
        (0...count).max_by? do |i|
          s = screens[i]
          @monitor.bounds.overlap(Geometry.new(s.x.to_i, s.y.to_i, s.width.to_i, s.height.to_i))
        end || 0
      end
    end

    private def unmanage(event)
      return unless client = client_for(event.child.window)
      monitor = client.monitor
      @drag = nil if @drag.try(&.client) == client
      if event.type == LibX11::UNMAP_NOTIFY
        # A client withdrawal can be synthetic. Only consume real notifications
        # matching our own XUnmapWindow requests, even across rapid tag switches.
        return if event.any.send_event == 0 && client.pending_unmaps.delete(event.any.serial)
        restore_geometry(client, client.normal_border)
        LibX11.delete_property(@display, client.window, @icccm_state)
        LibX11.delete_property(@display, client.window, @wm_state)
        LibX11.ungrab_button(@display, 0, LibX11::ANY_MODIFIER, client.window)
        LibX11.remove_from_save_set(@display, client.window) unless client.visible_on?(monitor.view)
      end
      @protocols.reset_border(client, destroyed: event.type == LibX11::DESTROY_NOTIFY)
      parent = client.parent
      parent.try &.dialogs.delete(client)
      client.dialogs.each do |dialog|
        dialog.parent = nil
        dialog.drag_position = {dialog.geometry.x, dialog.geometry.y} if dialog.drag_position
      end
      @client_windows.delete(client.window)
      publish_client_list
      was_selected = monitor.selected == client
      monitor.detach(client)
      unless client.visible_on?(monitor.view)
        monitor.update_bar
        return
      end
      monitor.arrange
      return unless was_selected
      if parent && parent.visible_on?(monitor.view)
        monitor.focus(parent)
      else
        monitor.focus
      end
    end

    private def configure(request)
      if client = client_for(request.window)
        if !client.fullscreen? && client.monitor.floating?(client)
          client.apply_geometry_request(request)
          client.monitor.arrange if client.visible?
        end
        # Clients expect an answer even when the request changes nothing.
        client.notify_geometry(@display, force: true)
      else
        changes = LibX11::WindowChanges.new(x: request.x, y: request.y, width: request.width, height: request.height,
          border_width: request.border_width, sibling: request.above, stack_mode: request.detail)
        LibX11.configure_window(@display, request.window, request.value_mask.to_u32, pointerof(changes))
      end
    end
  end
end

# Preserve the original namespace for existing configurations.
alias Dwm = DWM

stop = Channel(Nil).new
Signal::INT.trap { stop.close }
Signal::TERM.trap { stop.close }

begin
  DWM::WindowManager.run(stop)
rescue ex : DWM::StartupError
  abort ex.message
ensure
  stop.close
end
