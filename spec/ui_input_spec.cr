require "spec"
require "../src/garnet-platform/ui_input"
require "../src/garnet-platform/testing"

private class StubImeFont < Garnet::Text::Font
  def metrics : Garnet::Text::Metrics
    Garnet::Text::Metrics.new(0.8_f32, 0.2_f32, 0.1_f32)
  end

  def glyph_path(id : UInt32) : Garnet::Vector::Path
    Garnet::Vector::Path.new([] of Garnet::Vector::Command)
  end

  def shape(text : String, size : Float32, direction : Garnet::Text::Direction = Garnet::Text::Direction::LTR,
            script : String? = nil, language : String = "und",
            features : Enumerable(String) = [] of String) : Garnet::Text::GlyphRun
    glyphs = [] of Garnet::Text::Glyph
    advance = size * 0.5_f32
    cursor_x = 0_f32
    offset = 0
    text.each_char do |char|
      next_offset = offset + char.bytesize
      glyphs << Garnet::Text::Glyph.new(char.ord.to_u32, offset, next_offset, cursor_x, 0_f32, advance, 0_f32)
      cursor_x += advance
      offset = next_offset
    end
    Garnet::Text::GlyphRun.new(self, text, size, glyphs, direction)
  end
end

describe Garnet::Platform::UIInput do
  it "forwards unclaimed keys, drops, and scroll events with backend-neutral types" do
    window = Garnet::Platform::MockWindow.new
    router = Garnet::UI::Router.new
    devices = Garnet::Input::Devices.new
    unhandled_keys = [] of Tuple(Garnet::Input::Key, Garnet::Input::Transition, Garnet::Input::Modifiers)
    unhandled_scroll = [] of Tuple(Float32, Float32, Float32)
    unhandled_drops = [] of Array(String)

    input = Garnet::Platform::UIInput.new(
      window, router, escape_closes: false,
      devices: devices,
      on_unhandled_key: ->(key : Garnet::Input::Key, tr : Garnet::Input::Transition, mods : Garnet::Input::Modifiers) {
        unhandled_keys << {key, tr, mods}
        nil
      },
      on_unhandled_scroll: ->(x : Float32, y : Float32, delta : Float32) {
        unhandled_scroll << {x, y, delta}
        nil
      },
      on_unhandled_drop: ->(paths : Array(String), _x : Float32, _y : Float32) {
        unhandled_drops << paths
        nil
      },
    )

    window.push(Garnet::Platform::WindowEvent.key(Garnet::Input::Key::S, Garnet::Input::Transition::Press, Garnet::Input::Modifiers::Super))
    window.push(Garnet::Platform::WindowEvent.key(Garnet::Input::Key::S, Garnet::Input::Transition::Release, Garnet::Input::Modifiers::Super))
    window.push(Garnet::Platform::WindowEvent.mouse_scroll(100_f32, 200_f32, 0_f32, 1_f32))
    window.push(Garnet::Platform::WindowEvent.drop_files(["/tmp/a.png"], 50_f32, 60_f32))
    input.poll.should be_true

    unhandled_keys.size.should eq 2
    unhandled_keys[0].should eq({Garnet::Input::Key::S, Garnet::Input::Transition::Press, Garnet::Input::Modifiers::Super})
    unhandled_scroll.should eq([{100_f32, 200_f32, -36_f32}])
    unhandled_drops.should eq([["/tmp/a.png"]])
    input.close
  end

  it "resyncs modifiers on focus regain and releases held keys on blur" do
    window = Garnet::Platform::MockWindow.new
    router = Garnet::UI::Router.new
    released = [] of Garnet::Input::Key
    blurred = false

    input = Garnet::Platform::UIInput.new(
      window, router, escape_closes: false,
      on_blur: -> { blurred = true; nil },
      on_unhandled_key: ->(key : Garnet::Input::Key, tr : Garnet::Input::Transition, _mods : Garnet::Input::Modifiers) {
        released << key if tr.release?
        nil
      },
    )

    window.push(Garnet::Platform::WindowEvent.key(Garnet::Input::Key::W, Garnet::Input::Transition::Press))
    window.push(Garnet::Platform::WindowEvent.focus(false))
    input.poll.should be_true

    blurred.should be_true
    released.should eq([Garnet::Input::Key::W])

    window.query_modifiers = Garnet::Input::Modifiers::Shift | Garnet::Input::Modifiers::Control
    window.push(Garnet::Platform::WindowEvent.focus(true))
    input.poll.should be_true
    router.modifiers.should eq(Garnet::Input::Modifiers::Shift | Garnet::Input::Modifiers::Control)
    input.close
  end

  it "sets close_requested on Escape when escape_closes is enabled" do
    window = Garnet::Platform::MockWindow.new
    router = Garnet::UI::Router.new
    input = Garnet::Platform::UIInput.new(window, router, escape_closes: true)

    window.push(Garnet::Platform::WindowEvent.key(Garnet::Input::Key::Escape, Garnet::Input::Transition::Press))
    input.poll.should be_false
    window.close_requested?.should be_true
    input.close
  end

  it "routes TextEditing pre-edit composition and syncs Window#text_input_rect" do
    window = Garnet::Platform::MockWindow.new
    family = Garnet::Text::FontFamily.new([StubImeFont.new.as(Garnet::Text::Font)])
    field = Garnet::UI::TextField.new("", family, 16_f32)
    node = Garnet::UI::Widgets.text_field(
      field,
      Garnet::UI::Style.new(Garnet::Layout::Style.new(width: 200_f32, height: 32_f32, padding: 6_f32))
    )
    panel = Garnet::UI::Widgets.panel(Garnet::UI::Style.new(Garnet::Layout::Style.new(padding: 20_f32)))
    panel << node

    ui = Garnet::UI::Root.new(panel)
    router = Garnet::UI::Router.new
    input = Garnet::Platform::UIInput.new(window, router, escape_closes: false)

    input.present(ui.layout(300_f32, 100_f32))
    window.text_input_rect.should be_nil

    router.focus_entity(node).should be_true
    input.present(ui.layout(300_f32, 100_f32))
    focused_rect = window.text_input_rect
    focused_rect.should_not be_nil
    if rect = focused_rect
      rect[0].should be >= 20
      rect[1].should be >= 20
      rect[3].should be > 0
    end

    # Pre-edit composition updates buffer composition without committing.
    window.push(Garnet::Platform::WindowEvent.text_editing("ni", 0, 2))
    input.poll.should be_true
    field.buffer.composition.should eq("ni")
    field.buffer.display.should eq("ni")
    field.buffer.text.should eq("")

    # Empty pre-edit cancels composition.
    window.push(Garnet::Platform::WindowEvent.text_editing("", 0, 0))
    input.poll.should be_true
    field.buffer.composition.should be_nil

    # Re-compose then commit final IME text and advance caret rect.
    window.push(Garnet::Platform::WindowEvent.text_editing("ni", 0, 2))
    window.push(Garnet::Platform::WindowEvent.text("你"))
    input.poll.should be_true
    field.buffer.composition.should be_nil
    field.buffer.text.should eq("你")

    input.present(ui.layout(300_f32, 100_f32))
    after_rect = window.text_input_rect
    after_rect.should_not be_nil
    if before = focused_rect
      if moved = after_rect
        moved[0].should be > before[0]
      end
    end

    # Window blur clears text_input_rect.
    window.push(Garnet::Platform::WindowEvent.focus(false))
    input.poll.should be_true
    window.text_input_rect.should be_nil

    input.close
    ui.close
  end
end
