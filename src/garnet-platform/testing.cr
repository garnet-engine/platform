require "../garnet-platform"

module Garnet::Platform
  # In-memory `Window` implementation for deterministic, headless unit tests of
  # input routing, editor hosts, and platform adapters.
  class MockWindow < Window
    property host_kind : HostKind
    property framebuffer_size : Tuple(Int32, Int32)
    property logical_size : Tuple(Int32, Int32)
    property? focused : Bool = true
    property? iconified : Bool = false
    property? close_requested : Bool = false
    property? visible : Bool = true
    property title : String = "Mock"
    property cursor : Garnet::Input::Cursor = Garnet::Input::Cursor::Arrow
    property text_input_rect : Tuple(Int32, Int32, Int32, Int32)? = nil
    property clipboard : String? = nil
    property native_handles : NativeHandles = NativeHandles.new
    property query_modifiers : Garnet::Input::Modifiers = Garnet::Input::Modifiers::None
    getter wake_count : Int32 = 0
    getter wait_count : Int32 = 0
    getter swap_count : Int32 = 0
    getter metal_sync_size : Tuple(Int32, Int32, Float64)? = nil
    property titlebar_insets : Tuple(Int32, Int32) = {0, 0}
    getter dark_appearance : Bool? = nil
    getter maximize_count : Int32 = 0
    getter minimize_count : Int32 = 0
    getter drag_count : Int32 = 0
    @closed = false
    @events = Deque(WindowEvent).new

    def initialize(@logical_size = {1280, 720}, @framebuffer_size = {1280, 720},
                   @host_kind = HostKind::GLFW)
    end

    def push(event : WindowEvent) : Nil
      @events << event
    end

    def poll_events(& : WindowEvent ->) : Bool
      until @events.empty?
        event = @events.shift
        @close_requested = true if event.kind.close_requested?
        yield event
      end
      !closed?
    end

    def wait_events(timeout : Time::Span) : Nil
      @wait_count += 1
    end

    def wake_events : Nil
      @wake_count += 1
    end

    def closed? : Bool
      @closed || @close_requested
    end

    def close : Nil
      @closed = true
    end

    def sync_metal_layer(width : Int32, height : Int32, scale : Float64) : Nil
      @metal_sync_size = {width, height, scale}
    end

    def make_gl_context_current : Nil
    end

    def detach_gl_context : Nil
    end

    def swap_gl_buffers : Nil
      @swap_count += 1
    end

    def dark_appearance=(dark : Bool) : Bool
      @dark_appearance = dark
    end

    def toggle_maximize : Nil
      @maximize_count += 1
    end

    def minimize : Nil
      @minimize_count += 1
    end

    def begin_drag : Nil
      @drag_count += 1
    end
  end
end
