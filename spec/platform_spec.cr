require "spec"
require "../src/garnet-platform/testing"

describe Garnet::Platform do
  it "parses host kinds and exposes canonical slugs" do
    Garnet::Platform::HostKind.parse?("auto").should eq Garnet::Platform::HostKind::Auto
    Garnet::Platform::HostKind.parse?("appkit").should eq Garnet::Platform::HostKind::AppKit
    Garnet::Platform::HostKind.parse?("win32").should eq Garnet::Platform::HostKind::Win32
    Garnet::Platform::HostKind.parse?("wayland").should eq Garnet::Platform::HostKind::Wayland
    Garnet::Platform::HostKind.parse?("sdl3").should eq Garnet::Platform::HostKind::SDL3
    Garnet::Platform::HostKind.parse?("glfw").should eq Garnet::Platform::HostKind::GLFW
    Garnet::Platform::HostKind.parse?("unknown").should be_nil
    Garnet::Platform::HostKind::Wayland.slug.should eq "wayland"
  end

  it "computes content scale from framebuffer and logical sizes" do
    window = Garnet::Platform::MockWindow.new({800, 600}, {1600, 1200})
    window.content_scale.should eq({2.0_f32, 2.0_f32})

    zero = Garnet::Platform::MockWindow.new({0, 0}, {0, 0})
    zero.content_scale.should eq({1.0_f32, 1.0_f32})
  end

  it "delivers queued events and tracks close_requested through MockWindow" do
    window = Garnet::Platform::MockWindow.new
    seen = [] of Garnet::Platform::WindowEvent::Kind
    window.push(Garnet::Platform::WindowEvent.focus(true))
    window.push(Garnet::Platform::WindowEvent.text("hi"))
    window.push(Garnet::Platform::WindowEvent.close_requested)

    window.poll_events { |event| seen << event.kind }.should be_false
    seen.should eq [
      Garnet::Platform::WindowEvent::Kind::Focus,
      Garnet::Platform::WindowEvent::Kind::Text,
      Garnet::Platform::WindowEvent::Kind::CloseRequested,
    ]
    window.close_requested?.should be_true
    window.closed?.should be_true

    window.close_requested = false
    window.closed?.should be_false
    window.close
    window.closed?.should be_true
  end
end

it "exposes native window controls and records custom titlebar actions" do
  window = Garnet::Platform::MockWindow.new({800, 600}, {1600, 1200})
  window.titlebar_insets.should eq({0, 0})
  window.titlebar_insets = {76, 8}
  window.dark_appearance = false
  window.toggle_maximize
  window.toggle_maximize
  window.minimize
  window.begin_drag
  window.titlebar_insets.should eq({76, 8})
  window.dark_appearance.should be_false
  {window.maximize_count, window.minimize_count, window.drag_count}.should eq({2, 1, 1})
end
