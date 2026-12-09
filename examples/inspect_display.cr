require "../src/x11"

display = LibX11.open_display(nil)
abort "Cannot open X display (DISPLAY=#{ENV["DISPLAY"]? || "unset"})" if display.null?

begin
  root = LibX11.default_root_window(display)
  children = X11.children(display, root) || raise IO::Error.new("Cannot query the root window")
  puts "Root window 0x#{root.to_s(16)} (#{children.size} children)"
  children.each { |window| puts "  0x#{window.to_s(16)}" }
ensure
  LibX11.close_display(display)
end
