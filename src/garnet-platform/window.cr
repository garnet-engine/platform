module Garnet::Platform
  # Backend-neutral desktop window contract implemented by first-party OS hosts
  # (`garnet-platform-appkit`, `garnet-platform-win32`, `garnet-platform-wayland`)
  # and library hosts (`garnet-platform-sdl3`, `garnet-platform-glfw`).
  #
  # Window creation, event polling, and property changes stay on the process
  # main thread. Only `#wake_events` and backend-documented GPU presentation
  # helpers (such as `#make_gl_context_current` / `#swap_gl_buffers` or using
  # `native_handles.metal_layer` / `hwnd`) are safe from a dedicated render
  # thread.
  abstract class Window
    # Identifies which concrete host created this window.
    abstract def host_kind : HostKind

    # Processes pending OS events, yielding each translated `WindowEvent` to the
    # block. Returns `true` while the window remains open (not closed and not
    # close-requested).
    abstract def poll_events(& : WindowEvent ->) : Bool

    # Convenience overload when no event listener needs individual events.
    def poll_events : Bool
      poll_events { }
    end

    # Blocks up to *timeout* until an OS event or `#wake_events` arrives.
    abstract def wait_events(timeout : Time::Span) : Nil

    # Thread-safe signal that wakes a main thread blocked in `#wait_events`.
    abstract def wake_events : Nil

    # Backing framebuffer dimensions in physical pixels.
    abstract def framebuffer_size : Tuple(Int32, Int32)

    # Window content dimensions in logical points.
    abstract def logical_size : Tuple(Int32, Int32)

    # Horizontal and vertical backing scale factors (`framebuffer / logical`).
    def content_scale : Tuple(Float32, Float32)
      fb_w, fb_h = framebuffer_size
      lw, lh = logical_size
      return {1_f32, 1_f32} if lw <= 0 || lh <= 0
      {fb_w.to_f32 / lw, fb_h.to_f32 / lh}
    end

    # Reports whether the window currently has keyboard focus.
    abstract def focused? : Bool

    # Reports whether the window is minimized / iconified.
    abstract def iconified? : Bool

    # Reports whether the user requested to close the window.
    abstract def close_requested? : Bool

    # Overrides the close-requested state (e.g. `false` to cancel a quit while
    # showing an unsaved-changes confirmation dialog, or `true` to exit).
    abstract def close_requested=(close_requested : Bool)

    # Reports whether `#close` has completed or a close was requested.
    def closed? : Bool
      close_requested?
    end

    # Closes the window and releases native resources. Idempotent.
    abstract def close : Nil

    # Updates the window title bar text.
    abstract def title=(title : String)

    # Shows or hides the window.
    abstract def visible=(visible : Bool)

    # Sets the active pointer cursor shape.
    abstract def cursor=(cursor : Garnet::Input::Cursor)

    # Reads UTF-8 text from the OS clipboard, or `nil` when empty/unavailable.
    abstract def clipboard : String?

    # Replaces the OS clipboard with UTF-8 *clipboard* text.
    abstract def clipboard=(clipboard : String)

    # Exports OS-native window and surface handles for GPU presenters.
    abstract def native_handles : NativeHandles

    # Queries the currently held keyboard modifiers (used on focus regain).
    def query_modifiers : Garnet::Input::Modifiers
      Garnet::Input::Modifiers::None
    end

    # Switches between windowed, fullscreen, and borderless modes.
    def mode=(mode : WindowMode) : WindowMode
      mode
    end

    # Sets display-sync presentation when controlled by the window surface.
    def vsync=(enabled : Bool) : Bool
      enabled
    end

    # Enables or disables relative pointer lock for mouse-look cameras.
    def pointer_lock=(locked : Bool) : Bool
      locked
    end

    # Updates the IME candidate-window anchor rectangle in logical points
    # (`{x, y, width, height}`), or `nil` when text input stops.
    def text_input_rect=(rect : Tuple(Int32, Int32, Int32, Int32)?) : Nil
    end

    # Updates the macOS `CAMetalLayer` backing pixel size and contents scale.
    # Call on the main thread before submitting a Metal frame.
    def sync_metal_layer(width : Int32, height : Int32, scale : Float64) : Nil
    end

    # Makes the window's OpenGL context current on the calling thread.
    def make_gl_context_current : Nil
      raise UnsupportedError.new("#{host_kind} window does not provide an OpenGL context")
    end

    # Detaches the current OpenGL context from the calling thread.
    def detach_gl_context : Nil
    end

    # Swaps OpenGL front and back buffers on the calling thread.
    def swap_gl_buffers : Nil
      raise UnsupportedError.new("#{host_kind} window does not provide an OpenGL context")
    end

    # Sets the OpenGL swap interval (`1` for vsync, `0` for immediate).
    def gl_swap_interval=(interval : Int32) : Int32
      interval
    end

    # Creates a `VkSurfaceKHR` handle (raw `UInt64`) for *instance* (`VkInstance`).
    def create_vulkan_surface(instance : Void*) : UInt64
      raise UnsupportedError.new("#{host_kind} window does not provide a Vulkan surface")
    end

    # Polls gamepads exposed by this host into *gamepads*.
    def poll_gamepads(gamepads : Garnet::Input::Gamepads) : Nil
    end
  end

  # Scoped factory opening one `Window` for the duration of a block.
  module WindowHost
    abstract def open(options : WindowOptions, & : Window ->)
  end
end
