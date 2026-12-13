module Garnet::Platform
  # Base error raised by desktop window hosts.
  class Error < Exception
  end

  # Raised when a host or window method is called after `#close`.
  class ClosedError < Error
  end

  # Raised when an operation (for example, an OpenGL context or Vulkan surface)
  # is unsupported by the active window host or operating system.
  class UnsupportedError < Error
  end

  # Desktop windowing backend.
  enum HostKind
    Auto
    AppKit
    Win32
    Wayland
    SDL3
    GLFW

    # Parses a `garnet.project.json` `window_host` value.
    def self.parse?(name : String) : self?
      case name
      when "auto"    then Auto
      when "appkit"  then AppKit
      when "win32"   then Win32
      when "wayland" then Wayland
      when "sdl3"    then SDL3
      when "glfw"    then GLFW
      end
    end

    # The canonical `garnet.project.json` name for this host.
    def slug : String
      to_s.downcase
    end

    # The first-party native host preferred on the current OS.
    def self.native_for_os : self
      {% if flag?(:darwin) %}
        AppKit
      {% elsif flag?(:win32) %}
        Win32
      {% elsif flag?(:linux) %}
        Wayland
      {% else %}
        GLFW
      {% end %}
    end
  end

  # Graphics API a window should be prepared to host.
  enum GraphicsAPI
    # No client context (used with Metal, Vulkan, Direct3D 12, or offscreen hosts).
    None
    OpenGL
    Metal
    Vulkan
    D3D12

    def d3d12? : Bool
      self == D3D12
    end
  end

  # How a window occupies its display.
  enum WindowMode
    Windowed
    Fullscreen
    Borderless
  end

  # Construction parameters for opening a `Window` through a `WindowHost`.
  record WindowOptions,
    width : Int32 = 1280,
    height : Int32 = 720,
    title : String = "Garnet",
    visible : Bool = true,
    resizable : Bool = true,
    graphics_api : GraphicsAPI = GraphicsAPI::None,
    vsync : Bool = true,
    min_size : Tuple(Int32, Int32)? = nil,
    unified_titlebar : Bool = false,
    titlebar_height : Int32 = 44,
    dark_appearance : Bool? = nil

  # OS-native window and surface handles exported by a `Window` for GPU
  # presenters (`Metal`, `D3D12`, `Vulkan`) and accessibility bridges.
  record NativeHandles,
    ns_window : Void* = Pointer(Void).null,
    ns_view : Void* = Pointer(Void).null,
    metal_layer : Void* = Pointer(Void).null,
    hwnd : Void* = Pointer(Void).null,
    hinstance : Void* = Pointer(Void).null,
    wl_display : Void* = Pointer(Void).null,
    wl_surface : Void* = Pointer(Void).null,
    vulkan_extensions : Array(String) = [] of String
end
