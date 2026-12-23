require "garnet-input"

{% if flag?(:darwin) && !flag?(:ios) %}
  @[Link(framework: "AppKit")]
  @[Link(ldflags: "-fobjc-arc '#{__DIR__}/../../native/accessibility.m'")]
  lib LibGarnetAX
    fun open = garnet_ax_open(window : Void*) : Void*
    fun node = garnet_ax_node(handle : Void*, token : UInt64, role : UInt8*, label : UInt8*, value : UInt8*, enabled : Bool, focused : Bool, actionable : Bool, x : Float32, y : Float32, w : Float32, h : Float32)
    fun commit = garnet_ax_commit(handle : Void*)
    fun take = garnet_ax_take(handle : Void*) : UInt64
    fun close = garnet_ax_close(handle : Void*)
  end

  # Mirrors the clipped, modal-filtered UI frame on a Cocoa content view.
  # All operations, including close, belong to the window's main thread.
  class Garnet::Platform::MacAccessibility
    @entities = {} of UInt64 => Garnet::Entity

    def initialize(window : Void*)
      @handle = LibGarnetAX.open(window)
    end

    # The optional viewport is the logical screen's fraction of the content
    # view in top-left coordinates (x, y, width, height), excluding bars.
    def present(frame : Garnet::UI::Frame?, viewport = {0_f32, 0_f32, 1_f32, 1_f32}) : Nil
      return if @handle.null?
      @entities.clear
      if frame && frame.width > 0 && frame.height > 0
        x, y, width, height = viewport
        frame.accessibility.each do |node|
          rect = node.bounds
          token = node.entity.object_id
          @entities[token] = node.entity
          LibGarnetAX.node(@handle, token, native_role(node.role), optional_string(node.label), optional_string(node.value),
            node.enabled, node.focused, actionable?(node.role),
            x + rect.x / frame.width * width, y + rect.y / frame.height * height,
            rect.width / frame.width * width, rect.height / frame.height * height)
        end
      end
      LibGarnetAX.commit(@handle)
    end

    def dispatch(router : Garnet::UI::Router) : Bool
      handled = false
      until @handle.null? || (token = LibGarnetAX.take(@handle)).zero?
        if entity = @entities[token]?
          handled = true if router.activate(entity)
        end
      end
      handled
    end

    def close : Nil
      return if @handle.null?
      LibGarnetAX.close(@handle)
      @handle = Pointer(Void).null
      @entities.clear
    end

    private def optional_string(text : String?) : UInt8*
      text.try(&.to_unsafe) || Pointer(UInt8).null
    end

    private def actionable?(role : Garnet::UI::Role) : Bool
      case role
      when .button?, .checkbox?, .switch?, .radio?, .tab?, .menu_item?, .combo_box?, .tree_item?
        true
      else
        false
      end
    end

    private def native_role(role : Garnet::UI::Role) : String
      case role
      in .button?                               then "AXButton"
      in .text?, .status?, .tooltip?            then "AXStaticText"
      in .text_field?                           then "AXTextField"
      in .scroll_view?                          then "AXScrollArea"
      in .checkbox?, .switch?                   then "AXCheckBox"
      in .slider?                               then "AXSlider"
      in .radio?, .tab?                         then "AXRadioButton"
      in .dialog?, .alert_dialog?, .navigation? then "AXGroup"
      in .menu?                                 then "AXMenu"
      in .menu_item?                            then "AXMenuItem"
      in .progress_bar?                         then "AXProgressIndicator"
      in .combo_box?                            then "AXComboBox"
      in .spin_button?                          then "AXIncrementor"
      in .tree?                                 then "AXOutline"
      in .tree_item?, .row?                     then "AXRow"
      in .table?                                then "AXTable"
      in .column_header?                        then "AXColumn"
      in .cell?                                 then "AXCell"
      in .toolbar?                              then "AXToolbar"
      in .separator?                            then "AXSplitter"
      in .image?                                then "AXImage"
      end
    end
  end
{% end %}
