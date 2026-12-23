require "../garnet-platform"
require "garnet-ui/gamepad"
require "./macos_accessibility"

module Garnet::Platform
  # Bridges any `Garnet::Platform::Window`'s `WindowEvent` stream to a
  # `Garnet::UI::Router` (and optional `Garnet::Input::Devices` / `Actions`).
  #
  # Unlike `Garnet::UI::GLFWInput`, `UIInput` has zero dependency on GLFW:
  # the editor and applications use one code path across AppKit, Win32,
  # Wayland, SDL3, and GLFW hosts.
  class UIInput
    LOCKS = Garnet::Input::Modifiers::CapsLock | Garnet::Input::Modifiers::NumLock

    alias KeyCallback = Proc(Garnet::Input::Key, Garnet::Input::Transition, Garnet::Input::Modifiers, Nil)
    alias ScrollCallback = Proc(Float32, Float32, Float32, Nil)
    alias DropCallback = Proc(Array(String), Float32, Float32, Nil)

    @closed = false
    @focused = true
    @left_down = false
    @locks = Garnet::Input::Modifiers::None
    @applied_cursor = Garnet::UI::CursorShape::Arrow
    @applied_text_input_rect : Tuple(Int32, Int32, Int32, Int32)? = nil
    @keys = Garnet::Input::DigitalRoute(Garnet::Input::Key).new

    {% if flag?(:darwin) && !flag?(:ios) %}
      @accessibility : MacAccessibility?
    {% end %}

    def initialize(@window : Window, @router : Garnet::UI::Router, @escape_closes : Bool = true,
                   *, @on_unhandled_key : KeyCallback? = nil,
                   @actions : Garnet::Input::Actions? = nil,
                   @keyboard_device : Int32 = Garnet::Input::KEYBOARD_DEVICE,
                   @on_blur : Proc(Nil)? = nil,
                   @on_unhandled_scroll : ScrollCallback? = nil,
                   @devices : Garnet::Input::Devices? = nil,
                   @on_unhandled_drop : DropCallback? = nil)
      {% if flag?(:darwin) && !flag?(:ios) %}
        native = @window.native_handles.ns_window
        @accessibility = MacAccessibility.new(native) unless native.null?
      {% end %}
    end

    # Polls `@window` and dispatches every event through `@router` and the
    # configured unhandled callbacks. Returns `true` while the window stays open.
    def poll : Bool
      return false if @closed
      open = @window.poll_events { |event| handle(event) }
      dispatch_accessibility if open
      open
    end

    # Hosts that call #handle themselves must also drain native actions after
    # polling, including on iterations that yielded no window events.
    def dispatch_accessibility : Bool
      {% if flag?(:darwin) && !flag?(:ios) %}
        return false if @closed || @window.closed?
        return true if @accessibility.try &.dispatch(@router)
      {% end %}
      false
    end

    # Dispatches a single `WindowEvent` directly (used by `#poll` and specs).
    def handle(event : WindowEvent) : Nil
      return if @closed
      case event.kind
      in .key?
        key_event(event.key, event.transition, event.modifiers)
      in .text?
        text_event(event.text)
      in .text_editing?
        text_editing_event(event.text)
      in .mouse_move?
        mouse_move_event(event.x, event.y, event.pointer)
      in .mouse_button?
        mouse_button_event(event.button, event.pressed, event.x, event.y, event.modifiers, event.pointer)
      in .mouse_scroll?
        scroll_event(event.x, event.y, event.dx, event.dy)
      in .cursor_enter?
        @router.move(-1_f32, -1_f32) unless event.entered
        sync_cursor
      in .focus?
        focus_event(event.focused)
      in .drop_files?
        drop_event(event.paths, event.x, event.y)
      in .resize?, .close_requested?
        # Handled by the host loop.
      end
    end

    # Presents the new UI frame geometry and syncs the window cursor shape
    # and IME text-input candidate rectangle.
    def present(frame : Garnet::UI::Frame) : Nil
      @router.present(frame)
      {% if flag?(:darwin) && !flag?(:ios) %}
        @accessibility.try &.present(frame)
      {% end %}
      sync_cursor
      sync_text_input_rect
    end

    # Forwards gamepad input to `@router` while focused and open.
    def route_gamepad(pad : Garnet::Input::Gamepad) : Nil
      @router.route_gamepad(pad) if @focused && !@closed
    end

    # Releases any forwarded keys and restores the default arrow cursor.
    def close : Nil
      return if @closed
      @closed = true
      {% if flag?(:darwin) && !flag?(:ios) %}
        @accessibility.try &.close
      {% end %}
      unless @window.closed?
        @window.cursor = Garnet::Input::Cursor::Arrow
        @window.text_input_rect = nil unless @applied_text_input_rect.nil?
      end
      @applied_text_input_rect = nil
      release_forwarded_keys
    end

    def closed? : Bool
      @closed
    end

    private def mouse_move_event(x : Float32, y : Float32, pointer : Garnet::Input::PointerInfo) : Nil
      info = resolve_pointer(pointer)
      @router.move(x, y, info)
      sync_cursor
    end

    private def mouse_button_event(button : Garnet::Input::MouseButton, pressed : Bool,
                                   x : Float32, y : Float32, modifiers : Garnet::Input::Modifiers,
                                   pointer : Garnet::Input::PointerInfo) : Nil
      @router.modifiers = track_locks(modifiers)
      @left_down = pressed if button.left?
      info = resolve_pointer(pointer)
      @router.move(x, y, info)
      if pressed
        @router.down(info, button)
      else
        @router.up(info, button)
      end
      sync_cursor
      sync_text_input_rect
    end

    private def resolve_pointer(pointer : Garnet::Input::PointerInfo) : Garnet::Input::PointerInfo
      return pointer if pointer.stylus? || pointer.type.touch?
      pointer.copy_with(pressure: @left_down ? 1_f32 : 0_f32)
    end

    private def scroll_event(x : Float32, y : Float32, dx : Float32, dy : Float32) : Nil
      delta = (-dy * 36_f32)
      delta_x = (-dx * 36_f32)
      consumed = @router.wheel(x, y, delta, delta_x)
      @on_unhandled_scroll.try &.call(x, y, delta - consumed) if delta != consumed
    end

    private def text_event(text : String) : Nil
      return if text.empty?
      return if text == " " && @router.modifiers.control?
      @router.text_input(text)
      sync_text_input_rect
    rescue Garnet::UI::TextInputError
      # An insertion can exceed a field's configured character limit.
    end

    private def text_editing_event(text : String) : Nil
      @router.text_preedit(text.empty? ? nil : text)
      sync_text_input_rect
    rescue Garnet::UI::TextInputError
      # Pre-edit composition can exceed a field's configured character limit.
    end

    private def drop_event(paths : Array(String), x : Float32, y : Float32) : Nil
      return if paths.empty?
      @router.move(x, y)
      return if @router.drop_files(paths)
      @on_unhandled_drop.try &.call(paths, x, y)
    end

    private def focus_event(focused : Bool) : Nil
      @focused = focused
      @devices.try &.focus(focused)
      if focused
        @router.modifiers = @locks | (@window.query_modifiers & ~LOCKS)
      else
        @router.modifiers = @locks
        @left_down = false
        @router.blur
        release_forwarded_keys
        @on_blur.try &.call
      end
      sync_cursor
      sync_text_input_rect
    end

    private def key_event(key : Garnet::Input::Key, transition : Garnet::Input::Transition,
                          mods : Garnet::Input::Modifiers) : Nil
      reported = track_locks(mods)
      @router.modifiers = Garnet::UI.track_modifiers(reported, key, transition)
      if transition.release? && !key.unknown? && @focused && @router.key_focused?
        @router.key(Garnet::UI::KeyStroke.new(key, transition, @router.modifiers))
      end
      if @keys.forward?(key, transition) { !@focused || dispatch(key, transition, reported) || @router.captures_keyboard? }
        @actions.try &.button(Garnet::Input::Control.new(:key, key.value, @keyboard_device), transition)
        @devices.try &.key(key, transition, reported) unless key.unknown?
        @on_unhandled_key.try &.call(key, transition, reported)
      end
      sync_text_input_rect
    end

    private def track_locks(mods : Garnet::Input::Modifiers) : Garnet::Input::Modifiers
      @locks = mods & LOCKS
      mods
    end

    private def sync_cursor : Nil
      shape = @router.cursor
      return if shape == @applied_cursor
      @window.cursor = map_cursor(shape)
      @applied_cursor = shape
    end

    private def sync_text_input_rect : Nil
      rect = if @focused && (bounds = @router.text_input_rect)
               {
                 bounds.x.round.to_i,
                 bounds.y.round.to_i,
                 {bounds.width.round.to_i, 1}.max,
                 {bounds.height.round.to_i, 1}.max,
               }
             end
      return if rect == @applied_text_input_rect
      @window.text_input_rect = rect unless @window.closed?
      @applied_text_input_rect = rect
    end

    private def map_cursor(shape : Garnet::UI::CursorShape) : Garnet::Input::Cursor
      case shape
      in .arrow?             then Garnet::Input::Cursor::Arrow
      in .hand?              then Garnet::Input::Cursor::Hand
      in .text?              then Garnet::Input::Cursor::Text
      in .crosshair?         then Garnet::Input::Cursor::Crosshair
      in .resize_horizontal? then Garnet::Input::Cursor::ResizeHorizontal
      in .resize_vertical?   then Garnet::Input::Cursor::ResizeVertical
      in .move?              then Garnet::Input::Cursor::Move
      in .forbidden?         then Garnet::Input::Cursor::Forbidden
      end
    end

    private def release_forwarded_keys : Nil
      @keys.cancel.each do |key|
        @actions.try &.button(Garnet::Input::Control.new(:key, key.value, @keyboard_device), false)
        @devices.try &.key(key, Garnet::Input::Transition::Release, Garnet::Input::Modifiers::None) unless key.unknown?
        @on_unhandled_key.try &.call(key, Garnet::Input::Transition::Release, Garnet::Input::Modifiers::None)
      end
    end

    private def dispatch(key : Garnet::Input::Key, transition : Garnet::Input::Transition,
                         mods : Garnet::Input::Modifiers) : Bool
      shortcut = mods.super? || mods.control?
      return true if dispatch_canvas_key(key, transition, shortcut)
      if @router.editing_text?
        handled = dispatch_text_editing(key, transition, mods, shortcut)
        return handled unless handled.nil?
      end
      if (command = text_command_for(key, mods, shortcut)) && !transition.release?
        return true if @router.text_command(command, extend_selection: mods.shift?)
      end
      return false unless transition.press?
      dispatch_navigation(key, mods.shift?)
    end

    private def dispatch_text_editing(key : Garnet::Input::Key, transition : Garnet::Input::Transition,
                                      mods : Garnet::Input::Modifiers, shortcut : Bool) : Bool?
      return false if transition.release?
      if mods.control? && key.space?
        return transition.press? ? @router.text_command(Garnet::UI::TextCommand::Complete) : true
      end
      if shortcut
        handled = dispatch_editing_shortcut(key, transition, mods.shift?)
        return handled unless handled.nil?
      end
      @router.tab(mods.shift?) if key.tab?
    end

    NON_REPEAT_SHORTCUTS = {
      Garnet::Input::Key::C,
      Garnet::Input::Key::X,
      Garnet::Input::Key::V,
      Garnet::Input::Key::S,
      Garnet::Input::Key::Slash,
      Garnet::Input::Key::D,
    }

    DIRECT_EDIT_SHORTCUTS = {
      Garnet::Input::Key::Y     => Garnet::UI::TextCommand::Redo,
      Garnet::Input::Key::S     => Garnet::UI::TextCommand::Save,
      Garnet::Input::Key::Slash => Garnet::UI::TextCommand::ToggleComment,
      Garnet::Input::Key::D     => Garnet::UI::TextCommand::DuplicateLine,
    }

    SIMPLE_TEXT_COMMANDS = {
      Garnet::Input::Key::PageUp    => Garnet::UI::TextCommand::PageUp,
      Garnet::Input::Key::PageDown  => Garnet::UI::TextCommand::PageDown,
      Garnet::Input::Key::Enter     => Garnet::UI::TextCommand::Newline,
      Garnet::Input::Key::Backspace => Garnet::UI::TextCommand::Backspace,
      Garnet::Input::Key::Delete    => Garnet::UI::TextCommand::Delete,
    }

    private def dispatch_editing_shortcut(key : Garnet::Input::Key, transition : Garnet::Input::Transition,
                                          shift : Bool) : Bool?
      return true if !transition.press? && NON_REPEAT_SHORTCUTS.includes?(key)
      if command = DIRECT_EDIT_SHORTCUTS[key]?
        return @router.text_command(command)
      end
      case key
      when .c? then @router.copy_text { |value| @window.clipboard = value }
      when .x? then @router.cut_text { |value| @window.clipboard = value }
      when .v?
        paste_clipboard_into_text
        true
      when .z? then @router.text_command(shift ? Garnet::UI::TextCommand::Redo : Garnet::UI::TextCommand::Undo)
      end
    end

    private def paste_clipboard_into_text : Nil
      text = @window.clipboard
      return unless text
      @router.text_input(text)
    rescue Garnet::UI::TextInputError
      # A single-line field may reject the paste without changing its selection.
    end

    private def text_command_for(key : Garnet::Input::Key, mods : Garnet::Input::Modifiers,
                                 shortcut : Bool) : Garnet::UI::TextCommand?
      if simple = SIMPLE_TEXT_COMMANDS[key]?
        return simple
      end
      case key
      when .left?, .right? then horizontal_text_command(mods, left: key.left?)
      when .up?, .down?    then vertical_text_command(mods, up: key.up?)
      when .home?, .end?   then home_end_text_command(shortcut, home: key.home?)
      when .a?             then Garnet::UI::TextCommand::SelectAll if shortcut
      end
    end

    private def vertical_text_command(mods : Garnet::Input::Modifiers, *, up : Bool) : Garnet::UI::TextCommand
      if mods.super?
        up ? Garnet::UI::TextCommand::DocumentStart : Garnet::UI::TextCommand::DocumentEnd
      else
        up ? Garnet::UI::TextCommand::Up : Garnet::UI::TextCommand::Down
      end
    end

    private def home_end_text_command(shortcut : Bool, *, home : Bool) : Garnet::UI::TextCommand
      if shortcut
        home ? Garnet::UI::TextCommand::DocumentStart : Garnet::UI::TextCommand::DocumentEnd
      else
        home ? Garnet::UI::TextCommand::Home : Garnet::UI::TextCommand::End
      end
    end

    private def horizontal_text_command(mods : Garnet::Input::Modifiers, *, left : Bool) : Garnet::UI::TextCommand
      if mods.super?
        left ? Garnet::UI::TextCommand::Home : Garnet::UI::TextCommand::End
      elsif mods.alt? || mods.control?
        left ? Garnet::UI::TextCommand::WordLeft : Garnet::UI::TextCommand::WordRight
      else
        left ? Garnet::UI::TextCommand::Left : Garnet::UI::TextCommand::Right
      end
    end

    private def dispatch_navigation(key : Garnet::Input::Key, shift : Bool) : Bool
      case key
      when .tab?   then @router.tab(shift)
      when .enter? then @router.activate; true
      when .space?
        @router.activate unless @router.editing_text?
        true
      when .escape? then handle_escape
      when .menu?   then @router.context_menu(keyboard: true)
      when .left?   then @router.navigate(:left)
      when .right?  then @router.navigate(:right)
      when .up?     then @router.navigate(:up)
      when .down?   then @router.navigate(:down)
      else               false
      end
    end

    private def handle_escape : Bool
      return true if @router.escape
      return true if @router.editing_text?
      @window.close_requested = true if @escape_closes
      @escape_closes
    end

    private def dispatch_canvas_key(key : Garnet::Input::Key, transition : Garnet::Input::Transition,
                                    shortcut : Bool) : Bool
      return false if transition.release? || key.unknown? || !@router.key_focused?
      return true if @router.key(Garnet::UI::KeyStroke.new(key, transition, @router.modifiers))
      return false unless shortcut && transition.press?
      case key
      when .c? then @router.copy_text { |value| @window.clipboard = value }
      when .x? then @router.cut_text { |value| @window.clipboard = value }
      when .v? then !!(text = @window.clipboard) && @router.paste_text(text)
      else          false
      end
    end
  end
end
