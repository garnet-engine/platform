require "garnet-input"

{% if flag?(:darwin) && !flag?(:ios) %}
  @[Link(framework: "GameController")]
  @[Link(framework: "Foundation")]
  @[Link(ldflags: "-fobjc-arc '#{__DIR__}/../../native/gamepads.m'")]
  lib LibGarnetMacPads
    fun poll = garnet_mac_gamepads(list : Void*, context : Void*, sample : Void*, Int32, UInt16, Float32* ->)
  end

  # Standard controller snapshots for native macOS hosts. Poll on the main thread.
  module Garnet::Platform::MacGamepads
    private alias Samples = Hash(Int32, Garnet::Input::GamepadSample)

    def self.samples(controllers : Void* = Pointer(Void).null) : Hash(Int32, Garnet::Input::GamepadSample)
      samples = Samples.new
      LibGarnetMacPads.poll(controllers, Box.box(samples), ->(context : Void*, id : Int32, buttons : UInt16, axes : Float32*) {
        Box(Samples).unbox(context)[id] = Garnet::Input::GamepadSample.new(buttons, StaticArray(Float32, 6).new { |i| axes[i] })
        nil
      })
      samples
    end
  end
{% end %}
