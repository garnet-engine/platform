# garnet-platform

Backend-neutral desktop windowing, event, native-surface, and UI input
abstraction for Garnet.

## Why this shard exists

Desktop Garnet applications and the Garnet Editor (`garnet-scene-data`) can run
on multiple windowing backends without coupling to any single library:

| Host shard | Platform | Dependencies |
|---|---|---|
| `garnet-platform-appkit` | macOS | First-party (`appkit.cr`, zero external C libraries) |
| `garnet-platform-win32` | Windows | First-party (Win32 DLLs only, zero external C libraries) |
| `garnet-platform-wayland` | Linux (Wayland) | First-party (`libwayland-client`, `libxkbcommon`) |
| `garnet-platform-sdl3` | macOS, Windows, Linux | `sdl3.cr` (`libSDL3`) |
| `garnet-platform-glfw` | macOS, Windows, Linux | `glfw.cr` (`libglfw`) |

## Entry points

- `require "garnet-platform"` — core contract (`Window`, `WindowHost`,
  `WindowOptions`, `WindowEvent`, `NativeHandles`, `HostKind`, `GraphicsAPI`).
  Depends only on `garnet-input`.
- `require "garnet-platform/ui_input"` — `Garnet::Platform::UIInput`, routing
  any `Window` directly into `Garnet::UI::Router` (and optional `Input::Devices`
  / `Input::Actions`) with shortcuts, text commands, clipboard, cursors, file
  drops, and tablet pen support.
- `require "garnet-platform/testing"` — `Garnet::Platform::MockWindow` for
  deterministic headless specs.

## Custom window chrome

Set `WindowOptions#unified_titlebar` to draw into the titlebar on supporting hosts.
Keep interactive controls clear of the left and right logical point offsets from
`Window#titlebar_insets`. Titlebar buttons can call `toggle_maximize` and
`minimize`. Call `begin_drag` while handling the titlebar's press event.
Hosts without native controls return zero insets and ignore unsupported actions.
Register synchronous resize redraws with `on_live_resize` and remove them with
`clear_live_resize` before tearing down the renderer.

## Native macOS input

When a Cocoa window is available, `UIInput#present` publishes the frame's
visible semantics in reading order to AppKit. Bounds are in content-view
points, including when the UI uses a different logical resolution. The
bridge reports labels, values, enabled state and keyboard focus. Native
presses are delivered through the router on the next `poll`. A disabled
or removed control cannot receive a queued press. Hosts that use
`UIInput#handle` directly should call `dispatch_accessibility` after each
event batch, even if no events arrived. A true result requests a redraw.
Call `close` before
releasing the window to restore its original accessibility children.

Hosts driving a UI plugin themselves can require
`garnet-platform/macos_accessibility` alongside Garnet UI and use
`Garnet::Platform::MacAccessibility.new(ns_window)` on the main thread.
Call `present(frame)`, `dispatch(router)` after polling, and `close` at teardown.
Pass `nil` to `present` to remove the tree while a screen is hidden.

For native AppKit hosts, `require "garnet-platform/macos_gamepads"` provides
`Garnet::Platform::MacGamepads.samples`. This polls Apple's extended gamepads
with stable per-controller IDs and standard Garnet button and axis ordering.
Feed the result to `Gamepads#poll` or `Devices#poll_gamepads` once per poll.
GLFW hosts already have their own controller source.
The controller bridge reads buttons individually to avoid adding an
Objective-C exception handler to games that also link Crystal, Rust and
C++. The macOS specs check the compiled object for this constraint.

The macOS specs use an AppKit window and writable Game Controller snapshots.
They run with VoiceOver off and without paired hardware. They verify the
native API boundary. Testing spoken navigation and physical reconnects
still requires the corresponding system setup.
