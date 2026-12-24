require "spec"
require "../src/garnet-platform/ui_input"
require "../src/garnet-platform/testing"
require "../src/garnet-platform/macos_gamepads"

{% if flag?(:darwin) && !flag?(:ios) %}
  @[Link(framework: "AppKit")]
  @[Link(ldflags: "-fobjc-arc '#{__DIR__}/macos_probe.m'")]
  lib MacProbe
    fun pad = probe_pad : Void*
    fun release = probe_release(obj : Void*)
    fun window = probe_window : Void*
    fun button = probe_button(window : Void*) : Void*
    fun press = probe_press(element : Void*) : Bool
    fun focused = probe_focused(element : Void*) : Bool
    fun visible = probe_visible(window : Void*, element : Void*) : Bool
    fun label = probe_label(element : Void*, label : UInt8*) : Bool
    fun bounds = probe_bounds(element : Void*) : Bool
  end

  describe Garnet::Platform::MacGamepads do
    it "leaves a compact unwind slot for desktop games linking both Rust and C++" do
      File.tempfile("gamepads", ".o") do |file|
        source = File.expand_path("../native/gamepads.m", __DIR__)
        Process.run("xcrun", ["clang", "-fobjc-arc", "-c", source, "-o", file.path], error: STDERR).success?.should be_true
        symbols = IO::Memory.new
        Process.run("xcrun", ["nm", "-u", file.path], output: symbols, error: STDERR).success?.should be_true
        symbols.to_s.should_not contain("__objc_personality")
      end
    end

    it "maps native extended controller snapshots and keeps IDs stable across polls" do
      list = MacProbe.pad
      samples = Garnet::Platform::MacGamepads.samples(list)
      samples.size.should eq(1)
      sample = samples.values.first
      sample.buttons.should eq((1 << 13) | 1)
      sample.axes.should eq(StaticArray[0.5_f32, -1_f32, -1_f32, 0.25_f32, -1_f32, 1_f32])
      Garnet::Platform::MacGamepads.samples(list).keys.should eq(samples.keys)
      other = MacProbe.pad
      Garnet::Platform::MacGamepads.samples(other).keys.should_not eq(samples.keys)
    ensure
      MacProbe.release(list) if list
      MacProbe.release(other) if other
    end
  end

  describe Garnet::Platform::UIInput do
    it "exposes the live semantic tree to AppKit and invalidates removed controls" do
      native = MacProbe.window
      window = Garnet::Platform::MockWindow.new
      window.native_handles = Garnet::Platform::NativeHandles.new(ns_window: native)
      router = Garnet::UI::Router.new
      input = Garnet::Platform::UIInput.new(window, router)
      button = Garnet::UI::Widgets.button(style: Garnet::UI::Style.new(Garnet::Layout::Style.new(width: 60_f32, height: 20_f32)))
      button << Garnet::UI::Semantics.new(:button, "العب")
      clicks = 0
      button[Garnet::UI::Interactive].state.on(:click) { |_| clicks += 1 }
      root = Garnet::UI::Widgets.panel
      root << button
      ui = Garnet::UI::Root.new(root)
      input.present(ui.layout(120_f32, 80_f32))
      first = MacProbe.button(native)
      first.null?.should be_false
      MacProbe.label(first, "العب").should be_true
      MacProbe.bounds(first).should be_true
      MacProbe.visible(native, first).should be_true
      router.tab
      input.present(ui.layout(120_f32, 80_f32))
      MacProbe.focused(first).should be_true
      root << Garnet::UI::Style.new(enabled: false)
      input.present(ui.layout(120_f32, 80_f32))
      MacProbe.press(first).should be_false
      root << Garnet::UI::Style.new
      input.present(ui.layout(120_f32, 80_f32))
      MacProbe.press(first).should be_true
      input.poll
      clicks.should eq(1)
      MacProbe.press(first).should be_true
      input.dispatch_accessibility.should be_true
      input.dispatch_accessibility.should be_false
      clicks.should eq(2)
      button << Garnet::UI::Semantics.new(:button, "開始")
      input.present(ui.layout(120_f32, 80_f32))
      updated = MacProbe.button(native)
      updated.should eq(first)
      MacProbe.label(first, "開始").should be_true
      MacProbe.press(first).should be_true
      replacement = Garnet::UI::Root.new(Garnet::UI::Widgets.panel)
      input.present(replacement.layout(120_f32, 80_f32))
      input.poll
      clicks.should eq(2)
      MacProbe.press(first).should be_false
      MacProbe.button(native).null?.should be_true
      input.present(ui.layout(120_f32, 80_f32))
      restored = MacProbe.button(native)
      input.close
      MacProbe.press(restored).should be_false
      MacProbe.button(native).null?.should be_true
    ensure
      input.try &.close
      router.try &.close
      ui.try &.close
      replacement.try &.close
      MacProbe.release(first) if first
      MacProbe.release(updated) if updated
      MacProbe.release(restored) if restored
      MacProbe.release(native) if native
    end
  end
{% end %}
