require "spec"
require "../src/garnet-platform/ui_input"
require "../src/garnet-platform/testing"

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
end
