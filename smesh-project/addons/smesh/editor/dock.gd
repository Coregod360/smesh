@tool
extends VBoxContainer

signal add_primitive_requested(type: String)
## Emitted with a SmeshSelection mode constant when a mode button is toggled.
signal mode_changed(mode: int)
## Emitted with a transform-mode constant when a gizmo button is toggled.
signal transform_mode_changed(xform: int)
## Emitted when the Extrude button is pressed.
signal extrude_requested()
## Emitted when a Cut button is pressed; `vertical` = vertical cut line.
signal cut_requested(vertical: bool)
## Emitted when the Delete button is pressed.
signal delete_requested()
## Emitted when the Invert (normals) button is pressed.
signal invert_requested()
## Emitted when the Loop (select edge loop) button is pressed.
signal select_loop_requested()
## Emitted when the Bridge button is pressed.
signal bridge_requested()
## Emitted when the Bevel button is pressed.
signal bevel_requested()
## Emitted when the Snap toggle changes (true = grid-snap transforms).
signal snap_changed(enabled: bool)
## Emitted when the Displace button is pressed.
signal displace_requested()
## Emitted with the picked texture when Apply is pressed (may be null).
signal apply_material_requested(texture: Texture2D)
## Emitted when a UV spinbox changes, with the current row values.
signal uv_changed(scale: Vector2, offset: Vector2, rotation_deg: float)
## Emitted with a UV op name: "fit", "reset", "left", "right", "top", "bottom", "center".
signal uv_op_requested(op: String)

# Created in code (EditorResourcePicker is an editor-only control; building it
# programmatically avoids .tscn serialization quirks).
var _texture_picker: EditorResourcePicker
var _suppress_uv := false

# Mirror SmeshSelection's constants to avoid a load-order dependency.
const OBJECT := 0
const VERTEX := 1
const EDGE := 2
const FACE := 3

# Transform modes (which gizmo is active).
const XFORM_MOVE := 0
const XFORM_ROTATE := 1
const XFORM_SCALE := 2

func _ready() -> void:
    %BlockButton.pressed.connect(func(): add_primitive_requested.emit("block"))
    %WedgeButton.pressed.connect(func(): add_primitive_requested.emit("wedge"))
    %CylinderButton.pressed.connect(func(): add_primitive_requested.emit("cylinder"))
    %SphereButton.pressed.connect(func(): add_primitive_requested.emit("sphere"))
    %ObjectButton.pressed.connect(func(): mode_changed.emit(OBJECT))
    %VertexButton.pressed.connect(func(): mode_changed.emit(VERTEX))
    %EdgeButton.pressed.connect(func(): mode_changed.emit(EDGE))
    %FaceButton.pressed.connect(func(): mode_changed.emit(FACE))
    %MoveButton.pressed.connect(func(): transform_mode_changed.emit(XFORM_MOVE))
    %RotateButton.pressed.connect(func(): transform_mode_changed.emit(XFORM_ROTATE))
    %ScaleButton.pressed.connect(func(): transform_mode_changed.emit(XFORM_SCALE))
    %ExtrudeButton.pressed.connect(func(): extrude_requested.emit())
    %CutHButton.pressed.connect(func(): cut_requested.emit(false))
    %CutVButton.pressed.connect(func(): cut_requested.emit(true))
    %DeleteButton.pressed.connect(func(): delete_requested.emit())
    %InvertButton.pressed.connect(func(): invert_requested.emit())
    %LoopButton.pressed.connect(func(): select_loop_requested.emit())
    %BridgeButton.pressed.connect(func(): bridge_requested.emit())
    %BevelButton.pressed.connect(func(): bevel_requested.emit())
    %SnapButton.toggled.connect(func(on: bool): snap_changed.emit(on))
    %DisplaceButton.pressed.connect(func(): displace_requested.emit())
    _texture_picker = EditorResourcePicker.new()
    _texture_picker.base_type = "Texture2D"
    _texture_picker.custom_minimum_size = Vector2(140, 0)
    %MatRow.add_child(_texture_picker)
    %MatRow.move_child(_texture_picker, %ApplyMatButton.get_index())   # before Apply
    %ApplyMatButton.pressed.connect(func(): apply_material_requested.emit(_texture_picker.edited_resource as Texture2D))
    for sb in [%ScaleX, %ScaleY, %ShiftX, %ShiftY, %RotSpin]:
        sb.value_changed.connect(func(_v): _emit_uv())
    %FitButton.pressed.connect(func(): uv_op_requested.emit("fit"))
    %ResetButton.pressed.connect(func(): uv_op_requested.emit("reset"))
    %JLeft.pressed.connect(func(): uv_op_requested.emit("left"))
    %JRight.pressed.connect(func(): uv_op_requested.emit("right"))
    %JTop.pressed.connect(func(): uv_op_requested.emit("top"))
    %JBottom.pressed.connect(func(): uv_op_requested.emit("bottom"))
    %JCenter.pressed.connect(func(): uv_op_requested.emit("center"))
    set_editing_visible(false)

func _emit_uv() -> void:
    if _suppress_uv:
        return
    uv_changed.emit(
        Vector2(%ScaleX.value, %ScaleY.value),
        Vector2(%ShiftX.value, %ShiftY.value),
        %RotSpin.value)

## Set the spinboxes to reflect a face's transform without re-emitting.
func set_uv_fields(scale: Vector2, offset: Vector2, rotation_deg: float) -> void:
    _suppress_uv = true
    %ScaleX.value = scale.x
    %ScaleY.value = scale.y
    %ShiftX.value = offset.x
    %ShiftY.value = offset.y
    %RotSpin.value = rotation_deg
    _suppress_uv = false

## Show/hide the UV row (only meaningful in Face mode).
func set_uv_visible(visible_now: bool) -> void:
    %UVBar.visible = visible_now

## Show/hide the editing controls. Called by the plugin on selection change.
func set_editing_visible(visible_now: bool) -> void:
    %SelectGroup.visible = visible_now
    %GizmoGroup.visible = visible_now
    %OpsGroup.visible = visible_now
    %MatGroup.visible = visible_now
    for sep in ["S1", "S2", "S3", "S4"]:
        $Tools.get_node(sep).visible = visible_now
    if not visible_now:
        %ObjectButton.button_pressed = true
        %MoveButton.button_pressed = true
        %UVBar.visible = false
