module Garnet::Platform
  # One backend-neutral event delivered by `Window#poll_events`.
  #
  # Coordinates (`x`, `y`) are in logical window points with a top-left origin.
  # Scroll deltas (`dx`, `dy`) are in scroll lines with positive `dy` scrolling
  # up (matching GLFW, AppKit, and SDL3).
  record WindowEvent,
    kind : Kind,
    key : Garnet::Input::Key = Garnet::Input::Key::Unknown,
    transition : Garnet::Input::Transition = Garnet::Input::Transition::Press,
    modifiers : Garnet::Input::Modifiers = Garnet::Input::Modifiers::None,
    button : Garnet::Input::MouseButton = Garnet::Input::MouseButton::Left,
    pressed : Bool = false,
    x : Float32 = 0_f32,
    y : Float32 = 0_f32,
    dx : Float32 = 0_f32,
    dy : Float32 = 0_f32,
    pointer : Garnet::Input::PointerInfo = Garnet::Input::PointerInfo::MOUSE,
    text : String = "",
    edit_start : Int32 = 0,
    edit_length : Int32 = 0,
    focused : Bool = false,
    entered : Bool = false,
    width : Int32 = 0,
    height : Int32 = 0,
    fb_width : Int32 = 0,
    fb_height : Int32 = 0,
    paths : Array(String) = [] of String do
    enum Kind
      Key
      Text
      TextEditing
      MouseMove
      MouseButton
      MouseScroll
      CursorEnter
      Focus
      Resize
      DropFiles
      CloseRequested
    end

    def self.key(key : Garnet::Input::Key, transition : Garnet::Input::Transition,
                 modifiers : Garnet::Input::Modifiers = Garnet::Input::Modifiers::None) : self
      new(Kind::Key, key: key, transition: transition, modifiers: modifiers)
    end

    def self.text(text : String) : self
      new(Kind::Text, text: text)
    end

    def self.text_editing(text : String, start : Int32 = 0, length : Int32 = 0) : self
      new(Kind::TextEditing, text: text, edit_start: start, edit_length: length)
    end

    def self.mouse_move(x : Float32, y : Float32, dx : Float32 = 0_f32, dy : Float32 = 0_f32,
                        pointer : Garnet::Input::PointerInfo = Garnet::Input::PointerInfo::MOUSE) : self
      new(Kind::MouseMove, x: x, y: y, dx: dx, dy: dy, pointer: pointer)
    end

    def self.mouse_button(button : Garnet::Input::MouseButton, pressed : Bool, x : Float32, y : Float32,
                          modifiers : Garnet::Input::Modifiers = Garnet::Input::Modifiers::None,
                          pointer : Garnet::Input::PointerInfo = Garnet::Input::PointerInfo::MOUSE) : self
      new(Kind::MouseButton, button: button, pressed: pressed, x: x, y: y, modifiers: modifiers, pointer: pointer)
    end

    def self.mouse_scroll(x : Float32, y : Float32, dx : Float32, dy : Float32) : self
      new(Kind::MouseScroll, x: x, y: y, dx: dx, dy: dy)
    end

    def self.cursor_enter(entered : Bool) : self
      new(Kind::CursorEnter, entered: entered)
    end

    def self.focus(focused : Bool) : self
      new(Kind::Focus, focused: focused)
    end

    def self.resize(width : Int32, height : Int32, fb_width : Int32, fb_height : Int32) : self
      new(Kind::Resize, width: width, height: height, fb_width: fb_width, fb_height: fb_height)
    end

    def self.drop_files(paths : Array(String), x : Float32, y : Float32) : self
      new(Kind::DropFiles, paths: paths, x: x, y: y)
    end

    def self.close_requested : self
      new(Kind::CloseRequested)
    end
  end
end
