@tool
extends EditorPlugin

const SmeshSceneActions = preload("res://addons/smesh/editor/scene_actions.gd")
const SmeshSelection = preload("res://addons/smesh/editor/selection.gd")
const SmeshPicker = preload("res://addons/smesh/editor/picker.gd")
const SmeshOverlay = preload("res://addons/smesh/editor/overlay.gd")
const SmeshTransform = preload("res://addons/smesh/editor/transform.gd")
const SmeshExtrude = preload("res://addons/smesh/runtime/mesh/extrude.gd")
const SmeshMaterials = preload("res://addons/smesh/editor/materials.gd")
const SmeshUVEdit = preload("res://addons/smesh/editor/uv_edit.gd")
const SmeshCut = preload("res://addons/smesh/runtime/mesh/cut.gd")
const SmeshFaceOps = preload("res://addons/smesh/runtime/mesh/face_ops.gd")
const SmeshLoop = preload("res://addons/smesh/runtime/mesh/loop.gd")
const SmeshDisplace = preload("res://addons/smesh/runtime/mesh/displace.gd")
const SmeshDrawPreview = preload("res://addons/smesh/editor/draw_preview.gd")

const GIZMO_AXES := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
const HANDLE_PIXELS := 16.0          # grab tolerance (px)
const GIZMO_PIXELS := 80.0           # on-screen gizmo radius (constant size)
var _last_camera: Camera3D = null    # cached so the overlay can size gizmos to screen
var _hover_axis := -1                # gizmo axis/ring under the cursor
var _gizmo_draw_dist := 0.0          # camera distance the gizmo was last sized for
var _snap_enabled := false           # Snap toggle (off by default, like Godot); Ctrl inverts it

# Box / marquee select (drag a rectangle in a sub-object mode).
var _box_active := false             # a press started; may become a box drag
var _box_dragging := false
var _box_start := Vector2.ZERO
var _box_end := Vector2.ZERO
var _box_additive := false
var _box_toggle := false

# Block draw tool.
const BLOCK_HEIGHT := 1.0
const BLOCK_EDGES := [
    Vector2i(0, 1), Vector2i(2, 3), Vector2i(4, 5), Vector2i(6, 7),   # x edges
    Vector2i(0, 2), Vector2i(1, 3), Vector2i(4, 6), Vector2i(5, 7),   # y edges
    Vector2i(0, 4), Vector2i(1, 5), Vector2i(2, 6), Vector2i(3, 7),   # z edges
]
var _draw_mode := ""              # "" or "block"
var _draw_level: SmeshLevel = null
var _draw_active := false
var _draw_a := Vector3.ZERO
var _draw_preview: SmeshDrawPreview = null

const XFORM_MOVE := 0
const XFORM_ROTATE := 1
const XFORM_SCALE := 2

var _dock: Control
var _selection := SmeshSelection.new()
var _editing_mesh: SmeshMesh = null
var _overlay: SmeshOverlay = null
var _gizmo_center_local := Vector3.ZERO
var _transform_mode := XFORM_MOVE

# Move drag state (frozen at drag start so the axis math has a stable reference).
var _drag_axis := -1
var _drag_start_param := 0.0
var _drag_affected := PackedInt32Array()
var _drag_start_positions := PackedVector3Array()
var _drag_center_world := Vector3.ZERO
var _drag_center_local := Vector3.ZERO
var _drag_axis_len := 1.0

# Scale drag state (frozen at drag start).
var _scale_axis := -1            # 0/1/2, -1 = not scaling
var _scale_positive := false     # which face of the axis is being dragged
var _scale_anchor := 0.0         # fixed (opposite) plane coord
var _scale_start_plane := 0.0    # moving face start coord
var _scale_start_param := 0.0
var _scale_start_positions := PackedVector3Array()
var _scale_box := AABB()

# Rotate drag state (frozen at drag start). Angle is driven by horizontal mouse
# travel (predictable: drag right/left = opposite directions, never degenerate),
# not by angle-around-a-point (which breaks when the grabbed ring is edge-on).
const ROTATE_SNAP_DEG := 15.0
const ROTATE_DEG_PER_PX := 0.5
var _rot_axis := -1               # 0/1/2, -1 = not rotating
var _rot_affected := PackedInt32Array()
var _rot_start_positions := PackedVector3Array()
var _rot_center_local := Vector3.ZERO
var _rot_radius := 1.0
var _rot_start_x := 0.0

func _enter_tree() -> void:
    _dock = preload("res://addons/smesh/editor/dock.tscn").instantiate()
    _dock.add_primitive_requested.connect(_on_add_primitive)
    _dock.mode_changed.connect(_on_mode_changed)
    _dock.transform_mode_changed.connect(_on_transform_mode_changed)
    _dock.extrude_requested.connect(_on_extrude)
    _dock.cut_requested.connect(_on_cut)
    _dock.delete_requested.connect(_on_delete)
    _dock.invert_requested.connect(_on_invert)
    _dock.select_loop_requested.connect(_on_select_loop)
    _dock.bridge_requested.connect(_on_bridge)
    _dock.bevel_requested.connect(_on_bevel)
    _dock.snap_changed.connect(func(on: bool): _snap_enabled = on)
    _dock.displace_requested.connect(_on_displace)
    _dock.apply_material_requested.connect(_on_apply_material)
    _dock.uv_changed.connect(_on_uv_changed)
    _dock.uv_op_requested.connect(_on_uv_op)
    add_control_to_bottom_panel(_dock, "Smesh")
    EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)

func _exit_tree() -> void:
    EditorInterface.get_selection().selection_changed.disconnect(_on_selection_changed)
    if _editing_mesh != null and _editing_mesh.mesh_changed.is_connected(_on_mesh_changed):
        _editing_mesh.mesh_changed.disconnect(_on_mesh_changed)
    _clear_overlay()
    _clear_draw_preview()
    if _dock != null:
        remove_control_from_bottom_panel(_dock)
        _dock.free()
        _dock = null

func _on_selection_changed() -> void:
    var nodes := EditorInterface.get_selection().get_selected_nodes()
    var mesh: SmeshMesh = null
    if nodes.size() == 1 and nodes[0] is SmeshMesh:
        mesh = nodes[0]
    if mesh == _editing_mesh:
        return
    _drag_axis = -1
    _scale_axis = -1
    _hover_axis = -1
    _gizmo_draw_dist = 0.0
    _box_active = false
    _box_dragging = false
    if _editing_mesh != null and _editing_mesh.mesh_changed.is_connected(_on_mesh_changed):
        _editing_mesh.mesh_changed.disconnect(_on_mesh_changed)
    _editing_mesh = mesh
    if _editing_mesh != null:
        _editing_mesh.mesh_changed.connect(_on_mesh_changed)
    if mesh == null:
        _selection.set_mode(SmeshSelection.OBJECT)
    else:
        _selection.clear()   # switching meshes keeps the current sub-object mode
    _dock.set_editing_visible(mesh != null)
    _refresh_overlay()
    _update_uv_row()

## Fired by the edited mesh when its geometry changes (incl. undo/redo), so the
## overlay follows along without needing a re-select.
func _on_mesh_changed() -> void:
    if _editing_mesh == null:
        return
    _refresh_overlay()
    _update_uv_row()

func _on_mode_changed(mode: int) -> void:
    _box_active = false
    _box_dragging = false
    _selection.set_mode(mode)
    _refresh_overlay()
    _update_uv_row()

## Show the UV row only when faces are selected, reflecting the first face.
func _update_uv_row() -> void:
    var show_uv := _editing_mesh != null and _editing_mesh.data != null \
        and _selection.mode == SmeshSelection.FACE and not _selection.faces.is_empty()
    _dock.set_uv_visible(show_uv)
    if show_uv:
        var t := SmeshUVEdit.face_uv(_editing_mesh.data, _selection.faces[0])
        _dock.set_uv_fields(t.scale, t.offset, rad_to_deg(t.rotation))

func _on_uv_op(op: String) -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.FACE or _selection.faces.is_empty():
        return
    var before := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var after := _editing_mesh.data.duplicate(true) as SmeshMeshData
    match op:
        "fit": SmeshUVEdit.fit(after, _selection.faces)
        "reset": SmeshUVEdit.reset(after, _selection.faces)
        _: SmeshUVEdit.justify(after, _selection.faces, op)
    var ur := get_undo_redo()
    ur.create_action("UV " + op.capitalize())
    ur.add_do_method(_editing_mesh, "set_data", after)
    ur.add_undo_method(_editing_mesh, "set_data", before)
    ur.commit_action()
    _refresh_overlay()
    _update_uv_row()

func _on_uv_changed(scale: Vector2, offset: Vector2, rotation_deg: float) -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.FACE or _selection.faces.is_empty():
        return
    var before := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var after := _editing_mesh.data.duplicate(true) as SmeshMeshData
    SmeshUVEdit.set_face_uv(after, _selection.faces, scale, offset, deg_to_rad(rotation_deg))
    var ur := get_undo_redo()
    ur.create_action("Edit Face UV")
    ur.add_do_method(_editing_mesh, "set_data", after)
    ur.add_undo_method(_editing_mesh, "set_data", before)
    ur.commit_action()
    _refresh_overlay()

func _on_transform_mode_changed(xform: int) -> void:
    _transform_mode = xform
    _refresh_overlay()

func _on_apply_material(texture: Texture2D) -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if texture == null:
        push_warning("Smesh: pick a texture first.")
        return
    # Object mode textures the whole mesh; Face mode textures the selection.
    var faces := PackedInt32Array()
    if _selection.mode == SmeshSelection.OBJECT:
        for i in range(_editing_mesh.data.face_material_slot.size()):
            faces.append(i)
    elif _selection.mode == SmeshSelection.FACE and not _selection.faces.is_empty():
        faces = _selection.faces
    else:
        push_warning("Smesh: select the object or one or more faces to texture.")
        return
    var before := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var after := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var mat := _material_for_texture(after, texture)
    SmeshMaterials.assign_material(after, faces, mat)
    var ur := get_undo_redo()
    ur.create_action("Apply Material")
    ur.add_do_method(_editing_mesh, "set_data", after)
    ur.add_undo_method(_editing_mesh, "set_data", before)
    ur.commit_action()
    _refresh_overlay()

## Find an existing palette material that already wraps `texture`, else build a
## new StandardMaterial3D for it. Keeps the palette from growing on re-apply.
func _material_for_texture(data: SmeshMeshData, texture: Texture2D) -> Material:
    for m in data.materials:
        if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture == texture:
            return m
    var mat := StandardMaterial3D.new()
    mat.albedo_texture = texture
    return mat

func _commit_topology(new_m: HalfEdgeMesh, action: String) -> void:
    var before := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var after := SmeshMeshData.new()
    after.from_half_edge(new_m)
    after.materials = _editing_mesh.data.materials.duplicate()
    after.topology_dirty = true
    var ur := get_undo_redo()
    ur.create_action(action)
    ur.add_do_method(_editing_mesh, "set_data", after)
    ur.add_undo_method(_editing_mesh, "set_data", before)
    ur.commit_action()
    _selection.clear()
    _refresh_overlay()

func _on_delete() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    match _selection.mode:
        SmeshSelection.FACE:
            _delete_faces()
        SmeshSelection.EDGE:
            _dissolve_edges()
        SmeshSelection.VERTEX:
            _dissolve_vertices()
        _:
            push_warning("Smesh: Delete works on faces, edges, or vertices.")

func _delete_faces() -> void:
    if _selection.faces.is_empty():
        push_warning("Smesh: select one or more faces to delete.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var result := SmeshFaceOps.delete_faces(m, _selection.faces)
    _commit_topology(result, "Delete Faces")

func _dissolve_edges() -> void:
    if _selection.edges.is_empty():
        push_warning("Smesh: select one or more interior edges to dissolve.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var result := SmeshFaceOps.dissolve_edges(m, _selection.edges)
    _commit_topology(result, "Dissolve Edges")

func _dissolve_vertices() -> void:
    if _selection.verts.is_empty():
        push_warning("Smesh: select one or more vertices to dissolve.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var result := SmeshFaceOps.dissolve_vertices(m, _selection.verts)
    if result.vertex_count() == m.vertex_count():
        push_warning("Smesh: nothing dissolved (selection can't merge cleanly).")
        return
    _commit_topology(result, "Dissolve Vertices")

func _on_bridge() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.EDGE or _selection.edges.is_empty():
        push_warning("Smesh: select two boundary loops (Edge mode) to bridge.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var bhes := PackedInt32Array()
    for e in _selection.edges:
        if m.he_twin[e] == -1:
            bhes.append(e)
    if bhes.is_empty():
        push_warning("Smesh: select boundary (open) edges to bridge.")
        return
    # Exactly two edges -> span one face between them. Otherwise bridge two loops.
    if bhes.size() == 2:
        var quad := SmeshFaceOps.bridge_two_edges(m, bhes[0], bhes[1])
        _commit_topology(quad, "Bridge Edges")
        return
    var loops := SmeshFaceOps._boundary_loops(m, bhes)
    if loops.size() != 2:
        push_warning("Smesh: Bridge needs either two edges, or two full boundary loops; found %d loop(s)." % loops.size())
        return
    if loops[0].size() != loops[1].size():
        push_warning("Smesh: the two loops have different edge counts (%d vs %d) — bridge needs matching loops." % [loops[0].size(), loops[1].size()])
        return
    var result := SmeshFaceOps.bridge(m, bhes)
    _commit_topology(result, "Bridge")

func _on_displace() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.FACE or _selection.faces.is_empty():
        push_warning("Smesh: select a quad face (Face mode) to displace into terrain.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var face := -1
    for f in _selection.faces:
        if f >= 0 and f < m.face_count() and m.face_vertices(f).size() == 4:
            face = f
            break
    if face == -1:
        push_warning("Smesh: Displace needs a quad face.")
        return
    # Scale the noise to the face so it reads as terrain at any size.
    var lo := Vector3.INF
    var hi := -Vector3.INF
    for v in m.face_vertices(face):
        lo = lo.min(m.vertex_position[v])
        hi = hi.max(m.vertex_position[v])
    var ext := maxf((hi - lo).length(), 0.001)
    var result := SmeshDisplace.displace_face(m, face, 10, ext * 0.07, 1.6 / ext, randi())
    if result.vertex_count() == m.vertex_count():
        push_warning("Smesh: nothing displaced.")
        return
    _commit_topology(result, "Displace")

func _on_bevel() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.EDGE or _selection.edges.is_empty():
        push_warning("Smesh: select interior edges (Edge mode) to bevel.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var dist := minf(_grid_size(), 0.2)
    var result := SmeshFaceOps.bevel_edges(m, _selection.edges, dist)
    if result.vertex_count() == m.vertex_count():
        push_warning("Smesh: nothing beveled (need interior edges on box-like corners).")
        return
    _commit_topology(result, "Bevel Edges")

func _on_select_loop() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.EDGE or _selection.edges.is_empty():
        push_warning("Smesh: select an edge first, then Loop to expand it.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var seen := {}
    var result := PackedInt32Array()
    for e in _selection.edges:
        for le in SmeshLoop.select_loop(m, e):
            if not seen.has(le):
                seen[le] = true
                result.append(le)
    _selection.edges = result
    _refresh_overlay()

func _on_invert() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    var m := _editing_mesh.data.to_half_edge()
    var result := SmeshFaceOps.invert_normals(m)
    _commit_topology(result, "Invert Normals")

func _on_cut(vertical: bool) -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode != SmeshSelection.FACE or _selection.faces.is_empty():
        push_warning("Smesh: select a face (quad or larger) to cut.")
        return
    var m := _editing_mesh.data.to_half_edge()
    var before := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var any := false
    for face in _selection.faces:
        if m.face_vertices(face).size() < 3:
            continue
        var pn := _cut_plane_normal(m.face_normal[face], vertical)
        if SmeshCut.slice_face(m, face, _face_centroid(m, face), pn) != -1:
            any = true
    if not any:
        push_warning("Smesh: could not cut the selected face(s).")
        return
    var after := SmeshMeshData.new()
    after.from_half_edge(m)
    after.materials = _editing_mesh.data.materials.duplicate()
    after.topology_dirty = true
    var ur := get_undo_redo()
    ur.create_action("Cut Face")
    ur.add_do_method(_editing_mesh, "set_data", after)
    ur.add_undo_method(_editing_mesh, "set_data", before)
    ur.commit_action()
    _selection.clear()
    _refresh_overlay()

## Plane normal for a centered cut whose dividing edge runs vertically (world up
## projected into the face) when `vertical`, else horizontally. Flat faces fall
## back to world forward so the two directions stay distinct.
func _cut_plane_normal(n: Vector3, vertical: bool) -> Vector3:
    var vert_in_face := Vector3.UP - n * Vector3.UP.dot(n)
    if vert_in_face.length() < 0.001:
        vert_in_face = Vector3.FORWARD - n * Vector3.FORWARD.dot(n)
    vert_in_face = vert_in_face.normalized()
    var line := vert_in_face if vertical else n.cross(vert_in_face).normalized()
    return line.cross(n).normalized()

func _face_centroid(m: HalfEdgeMesh, f: int) -> Vector3:
    var c := Vector3.ZERO
    var vs := m.face_vertices(f)
    for v in vs:
        c += m.vertex_position[v]
    return c / vs.size()

func _on_extrude() -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    if _selection.mode == SmeshSelection.FACE:
        _extrude_face()
    elif _selection.mode == SmeshSelection.EDGE:
        _extrude_edges()
    else:
        push_warning("Smesh: extrude works on a selected face or boundary edges.")

func _extrude_face() -> void:
    if _selection.faces.size() != 1:
        push_warning("Smesh: select exactly one face to extrude.")
        return
    var face := _selection.faces[0]
    var before := _editing_mesh.data.duplicate(true) as SmeshMeshData
    var he := _editing_mesh.data.to_half_edge()
    he.compute_normals()
    SmeshExtrude.extrude_face(he, face, _grid_size())
    var after := SmeshMeshData.new()
    after.from_half_edge(he)
    # from_half_edge copies per-face slots but not the palette (render-side), so
    # carry it over; the extruded face + its new walls keep their slots.
    after.materials = _editing_mesh.data.materials.duplicate()
    after.topology_dirty = true
    var ur := get_undo_redo()
    ur.create_action("Extrude Face")
    ur.add_do_method(_editing_mesh, "set_data", after)
    ur.add_undo_method(_editing_mesh, "set_data", before)
    ur.commit_action()   # executes the do -> applies `after`
    _refresh_overlay()

func _extrude_edges() -> void:
    var m := _editing_mesh.data.to_half_edge()
    var bhes := PackedInt32Array()
    for e in _selection.edges:
        if m.he_twin[e] == -1:
            bhes.append(e)
    if bhes.is_empty():
        push_warning("Smesh: select boundary edges (e.g. a hole's loop) to extrude.")
        return
    var result := SmeshFaceOps.extrude_edges(m, bhes, _grid_size())
    _commit_topology(result, "Extrude Edges")

## Which custom gizmo is active for the current (transform, selection) combo:
## "move", "scale", or "" (none -> Godot handles it).
func _active_gizmo() -> String:
    if _editing_mesh == null or _editing_mesh.data == null:
        return ""
    if _selection.mode == SmeshSelection.OBJECT:
        return "scale" if _transform_mode == XFORM_SCALE else ""
    match _transform_mode:
        XFORM_MOVE:
            return "move"
        XFORM_ROTATE:
            return "rotate"
        _:
            return ""

func _on_add_primitive(type: String) -> void:
    var scene_root := EditorInterface.get_edited_scene_root()
    if scene_root == null:
        push_warning("Smesh: open or create a 3D scene before adding a primitive.")
        return
    if type == "block":
        _enter_block_draw(scene_root)
        return
    var sel := EditorInterface.get_selection().get_selected_nodes()
    var selected: Node = sel[0] if sel.size() > 0 else scene_root
    SmeshSceneActions.add_primitive(get_undo_redo(), scene_root, selected, type)

# --- Block draw tool ---

## Arm the draw-block tool: ensure a SmeshLevel exists and is selected (so the
## viewport routes input to us), then drag on the grid to draw the footprint.
func _enter_block_draw(scene_root: Node) -> void:
    var level := SmeshSceneActions.find_level(scene_root)
    if level == null:
        var ur := get_undo_redo()
        level = SmeshLevel.new()
        level.name = "SmeshLevel"
        ur.create_action("Add SmeshLevel")
        ur.add_do_method(scene_root, "add_child", level)
        ur.add_do_method(level, "set_owner", scene_root)
        ur.add_do_reference(level)
        ur.add_undo_method(scene_root, "remove_child", level)
        ur.commit_action()
    _draw_level = level
    var sel := EditorInterface.get_selection()
    sel.clear()
    sel.add_node(level)
    _draw_mode = "block"

func _draw_grid_size() -> float:
    if _draw_level != null and is_instance_valid(_draw_level):
        return _draw_level.default_grid_size
    return 0.25

## Cursor's grid-snapped point on the world Y=0 plane, or null if it can't hit.
func _grid_point(camera: Camera3D, screen_pos: Vector2):
    var o := camera.project_ray_origin(screen_pos)
    var d := camera.project_ray_normal(screen_pos)
    if absf(d.y) < 0.000001:
        return null
    var t := -o.y / d.y
    if t <= 0.0:
        return null
    var p := o + d * t
    var g := _draw_grid_size()
    return Vector3(roundf(p.x / g) * g, 0.0, roundf(p.z / g) * g)

func _aabb_corners(center: Vector3, size: Vector3) -> PackedVector3Array:
    var h := size * 0.5
    var c := PackedVector3Array()
    for zi in [-1, 1]:
        for yi in [-1, 1]:
            for xi in [-1, 1]:
                c.append(center + Vector3(xi * h.x, yi * h.y, zi * h.z))
    return c

func _ensure_draw_preview() -> void:
    if _draw_preview != null and is_instance_valid(_draw_preview):
        return
    _draw_preview = SmeshDrawPreview.new()
    EditorInterface.get_edited_scene_root().add_child(_draw_preview)

func _update_draw_preview(b: Vector3) -> void:
    var info := SmeshSceneActions.block_from_footprint(_draw_a, b, BLOCK_HEIGHT)
    _draw_preview.render(_aabb_corners(info.position, info.size), BLOCK_EDGES)

func _clear_draw_preview() -> void:
    if _draw_preview != null and is_instance_valid(_draw_preview):
        _draw_preview.get_parent().remove_child(_draw_preview)
        _draw_preview.free()
    _draw_preview = null

func _cancel_draw() -> void:
    _draw_active = false
    _draw_mode = ""
    _clear_draw_preview()

func _finish_draw(camera: Camera3D, screen_pos: Vector2) -> void:
    var b = _grid_point(camera, screen_pos)
    _draw_active = false
    _clear_draw_preview()
    _draw_mode = ""
    if b == null:
        return
    var info := SmeshSceneActions.block_from_footprint(_draw_a, b, BLOCK_HEIGHT)
    var size: Vector3 = info.size
    if size.x < _draw_grid_size() * 0.5 or size.z < _draw_grid_size() * 0.5:
        return   # no real footprint drawn
    var scene_root := EditorInterface.get_edited_scene_root()
    var node := SmeshSceneActions.add_drawn_block(
        get_undo_redo(), scene_root, _draw_level, size, info.position)
    var sel := EditorInterface.get_selection()
    sel.clear()
    sel.add_node(node)

func _draw_block_input(camera: Camera3D, event: InputEvent) -> int:
    if event is InputEventKey and (event as InputEventKey).pressed \
            and (event as InputEventKey).keycode == KEY_ESCAPE:
        _cancel_draw()
        return EditorPlugin.AFTER_GUI_INPUT_STOP
    if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
        var mb := event as InputEventMouseButton
        if mb.pressed:
            var hit = _grid_point(camera, mb.position)
            if hit == null:
                return EditorPlugin.AFTER_GUI_INPUT_STOP
            _draw_a = hit
            _draw_active = true
            _ensure_draw_preview()
            _update_draw_preview(_draw_a)
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        elif _draw_active:
            _finish_draw(camera, mb.position)
            return EditorPlugin.AFTER_GUI_INPUT_STOP
    if event is InputEventMouseMotion and _draw_active:
        var hit2 = _grid_point(camera, (event as InputEventMouseMotion).position)
        if hit2 != null:
            _update_draw_preview(hit2)
        return EditorPlugin.AFTER_GUI_INPUT_STOP
    return EditorPlugin.AFTER_GUI_INPUT_PASS

func _handles(object: Object) -> bool:
    return object is SmeshMesh or object is SmeshLevel

func _forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
    if _draw_mode == "block":
        return _draw_block_input(camera, event)
    if _editing_mesh == null:
        return EditorPlugin.AFTER_GUI_INPUT_PASS
    _last_camera = camera
    var gizmo := _active_gizmo()

    if gizmo == "scale":
        return _scale_input(camera, event)

    # Sub-object modes: move gizmo (if active) + picking.
    if _selection.mode == SmeshSelection.OBJECT:
        return EditorPlugin.AFTER_GUI_INPUT_PASS

    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        var mb := event as InputEventMouseButton
        if mb.pressed:
            if gizmo == "move":
                var axis := _hit_test_gizmo(camera, mb.position)
                if axis != -1:
                    _begin_drag(camera, mb.position, axis)
                    return EditorPlugin.AFTER_GUI_INPUT_STOP
            elif gizmo == "rotate":
                var raxis := _hit_test_rotate(camera, mb.position)
                if raxis != -1:
                    _begin_rotate(camera, mb.position, raxis)
                    return EditorPlugin.AFTER_GUI_INPUT_STOP
            # Begin a pending click/box: a small move turns it into a marquee.
            _box_active = true
            _box_dragging = false
            _box_start = mb.position
            _box_end = mb.position
            _box_additive = mb.shift_pressed
            _box_toggle = mb.ctrl_pressed
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        elif _drag_axis != -1:
            _end_drag()
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        elif _rot_axis != -1:
            _end_rotate()
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        elif _box_active:
            _finish_box(camera)
            return EditorPlugin.AFTER_GUI_INPUT_STOP

    if event is InputEventMouseMotion:
        if _drag_axis != -1:
            _update_drag(camera, (event as InputEventMouseMotion).position)
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        elif _rot_axis != -1:
            _update_rotate(camera, (event as InputEventMouseMotion).position)
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        elif _box_active:
            _update_box((event as InputEventMouseMotion).position)
            return EditorPlugin.AFTER_GUI_INPUT_STOP
        else:
            _update_hover(camera, (event as InputEventMouseMotion).position)
    elif event is InputEventMouseButton:
        var wheel := event as InputEventMouseButton
        if wheel.button_index == MOUSE_BUTTON_WHEEL_UP or wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            _update_hover(camera, wheel.position)   # zoom changes the gizmo's screen size

    return EditorPlugin.AFTER_GUI_INPUT_PASS

## On plain mouse-move/zoom: track the hovered axis and keep the gizmo a constant
## screen size, refreshing the overlay only when something visibly changed.
func _update_hover(camera: Camera3D, screen_pos: Vector2) -> void:
    var g := _active_gizmo()
    if g != "move" and g != "rotate":
        return
    var affected := SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
    if affected.is_empty():
        return
    var h := _hit_test_gizmo(camera, screen_pos) if g == "move" else _hit_test_rotate(camera, screen_pos)
    var cw: Vector3 = _editing_mesh.global_transform * SmeshTransform.centroid_local(_editing_mesh.data, affected)
    var dist := camera.global_position.distance_to(cw)
    if h != _hover_axis or absf(dist - _gizmo_draw_dist) > _gizmo_draw_dist * 0.03:
        _hover_axis = h
        _gizmo_draw_dist = dist
        _refresh_overlay()

func _pick_at(camera: Camera3D, screen_pos: Vector2, additive: bool, toggle: bool) -> void:
    var world_o := camera.project_ray_origin(screen_pos)
    var world_d := camera.project_ray_normal(screen_pos)
    # Raycast EVERY mesh so a sub-object click can retarget to whatever we hit,
    # without leaving Face/Edge/Vertex mode. Nearest hit wins (world distance).
    var hit_mesh: SmeshMesh = null
    var hit_face := -1
    var hit_point := Vector3.ZERO
    var best_dist := INF
    for mesh in _candidate_meshes():
        if mesh.data == null:
            continue
        var local := SmeshPicker.ray_to_local(mesh.global_transform, world_o, world_d)
        var hit := SmeshPicker.raycast_face(mesh.data, local.origin, local.direction)
        if hit.face == -1:
            continue
        var world_pt: Vector3 = mesh.global_transform * (hit.point as Vector3)
        var d := world_o.distance_to(world_pt)
        if d < best_dist:
            best_dist = d
            hit_mesh = mesh
            hit_face = hit.face
            hit_point = hit.point
    if hit_mesh == null:
        _selection.apply_pick(-1, additive, toggle)   # empty click clears the selection
        _refresh_overlay()
        _update_uv_row()
        return
    if hit_mesh != _editing_mesh:
        _retarget_mesh(hit_mesh)
    var id := -1
    match _selection.mode:
        SmeshSelection.FACE: id = hit_face
        SmeshSelection.VERTEX: id = SmeshPicker.nearest_vertex_in_face(hit_mesh.data, hit_face, hit_point)
        SmeshSelection.EDGE: id = SmeshPicker.nearest_edge_in_face(hit_mesh.data, hit_face, hit_point)
    _selection.apply_pick(id, additive, toggle)
    _refresh_overlay()
    _update_uv_row()

# --- Box / marquee select ---

func _update_box(pos: Vector2) -> void:
    _box_end = pos
    if not _box_dragging and _box_start.distance_to(pos) > 5.0:
        _box_dragging = true
    if _box_dragging:
        update_overlays()

func _finish_box(camera: Camera3D) -> void:
    if _box_dragging:
        _box_select_in_rect(camera)
    else:
        _pick_at(camera, _box_start, _box_additive, _box_toggle)
    _box_active = false
    _box_dragging = false
    update_overlays()

## Select every sub-object of the current mesh whose screen point is in the box.
func _box_select_in_rect(camera: Camera3D) -> void:
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    var r := Rect2(_box_start, _box_end - _box_start).abs()
    if not _box_additive:
        _selection.clear()
    var m := _editing_mesh.data.to_half_edge()
    var gt := _editing_mesh.global_transform
    match _selection.mode:
        SmeshSelection.VERTEX:
            for v in range(m.vertex_count()):
                if _world_in_box(camera, gt * m.vertex_position[v], r):
                    _selection.apply_pick(v, true, false)
        SmeshSelection.EDGE:
            for h in range(m.half_edge_count()):
                var tw := m.he_twin[h]
                if tw != -1 and tw < h:
                    continue   # canonical half-edge only
                var mid: Vector3 = (m.vertex_position[m.he_from_vertex(h)] + m.vertex_position[m.he_vertex[h]]) * 0.5
                if _world_in_box(camera, gt * mid, r):
                    _selection.apply_pick(h, true, false)
        SmeshSelection.FACE:
            for f in range(m.face_count()):
                var c := Vector3.ZERO
                var vs := m.face_vertices(f)
                for v in vs:
                    c += m.vertex_position[v]
                if _world_in_box(camera, gt * (c / vs.size()), r):
                    _selection.apply_pick(f, true, false)
    _refresh_overlay()
    _update_uv_row()

func _world_in_box(camera: Camera3D, world_pos: Vector3, rect: Rect2) -> bool:
    if camera.is_position_behind(world_pos):
        return false
    return rect.has_point(camera.unproject_position(world_pos))

## Paint the marquee rectangle over the viewport while dragging.
func _forward_3d_draw_over_viewport(overlay: Control) -> void:
    if _box_dragging:
        var r := Rect2(_box_start, _box_end - _box_start).abs()
        overlay.draw_rect(r, Color(0.4, 0.7, 1.0, 0.18), true)
        overlay.draw_rect(r, Color(0.55, 0.8, 1.0, 0.9), false, 1.0)

## Every SmeshMesh in the edited scene (so any of them can be sub-object-picked).
func _candidate_meshes() -> Array:
    var out: Array = []
    var root := EditorInterface.get_edited_scene_root()
    if root != null:
        _gather_meshes(root, out)
    return out

func _gather_meshes(node: Node, out: Array) -> void:
    if node is SmeshMesh:
        out.append(node)
    for child in node.get_children():
        _gather_meshes(child, out)

## Switch the active mesh (from a sub-object click on a different mesh) while
## keeping the current mode. Sets _editing_mesh BEFORE syncing the editor
## selection so the deferred _on_selection_changed sees no change.
func _retarget_mesh(mesh: SmeshMesh) -> void:
    if _editing_mesh != null and _editing_mesh.mesh_changed.is_connected(_on_mesh_changed):
        _editing_mesh.mesh_changed.disconnect(_on_mesh_changed)
    _editing_mesh = mesh
    _editing_mesh.mesh_changed.connect(_on_mesh_changed)
    _selection.clear()
    _drag_axis = -1
    _scale_axis = -1
    _rot_axis = -1
    _hover_axis = -1
    _gizmo_draw_dist = 0.0
    var sel := EditorInterface.get_selection()
    sel.clear()
    sel.add_node(mesh)

# --- Gizmo ---

func _world_axis(axis: int) -> Vector3:
    return (_editing_mesh.global_transform.basis * GIZMO_AXES[axis]).normalized()

func _gizmo_center_world() -> Vector3:
    return _editing_mesh.global_transform * _gizmo_center_local

## Gizmo radius in mesh-local units. When a camera is known, size it to a
## constant number of screen pixels (so it never shrinks to a thread when zoomed
## out); otherwise fall back to the selection's span.
func _gizmo_axis_len(affected: PackedInt32Array) -> float:
    if _last_camera != null and is_instance_valid(_last_camera) and not affected.is_empty():
        var center_w: Vector3 = _editing_mesh.global_transform * SmeshTransform.centroid_local(_editing_mesh.data, affected)
        return _screen_world_size(_last_camera, center_w, GIZMO_PIXELS)
    var lo := Vector3.INF
    var hi := -Vector3.INF
    for v in affected:
        var p: Vector3 = _editing_mesh.data.vertex_position[v]
        lo = lo.min(p)
        hi = hi.max(p)
    var span := (hi - lo).length()
    return maxf(0.5, span * 0.6)

## Mesh-LOCAL length that projects to ~`pixels` on screen at `center_world`.
func _screen_world_size(camera: Camera3D, center_world: Vector3, pixels: float) -> float:
    var p0 := camera.unproject_position(center_world)
    var side: Vector3 = camera.global_transform.basis.x   # 1 world unit across the view
    var px_per_world := p0.distance_to(camera.unproject_position(center_world + side))
    var world := pixels / px_per_world if px_per_world > 0.0001 else 1.0
    # Convert world units to mesh-LOCAL (gizmo geometry is drawn in local space).
    return world / maxf(_editing_mesh.global_transform.basis.get_scale().x, 0.0001)

func _hit_test_gizmo(camera: Camera3D, screen_pos: Vector2) -> int:
    var affected := SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
    if affected.is_empty():
        return -1
    var center_w := _gizmo_center_world()
    var axis_len := _gizmo_axis_len(affected)
    var best := -1
    var best_d := HANDLE_PIXELS
    for a in range(3):
        var tip_w := center_w + _world_axis(a) * axis_len
        var p0 := camera.unproject_position(center_w)
        var p1 := camera.unproject_position(tip_w)
        var d := _point_seg_dist_2d(screen_pos, p0, p1)
        if d < best_d:
            best_d = d
            best = a
    return best

func _point_seg_dist_2d(p: Vector2, a: Vector2, b: Vector2) -> float:
    var ab := b - a
    var t := 0.0
    var l2 := ab.length_squared()
    if l2 > 0.0:
        t = clampf((p - a).dot(ab) / l2, 0.0, 1.0)
    return p.distance_to(a + ab * t)

func _begin_drag(camera: Camera3D, screen_pos: Vector2, axis: int) -> void:
    _drag_axis = axis
    _drag_affected = SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
    _drag_start_positions = PackedVector3Array(_editing_mesh.data.vertex_position)
    _drag_center_local = _gizmo_center_local
    _drag_center_world = _gizmo_center_world()
    _drag_axis_len = _gizmo_axis_len(_drag_affected)
    var o := camera.project_ray_origin(screen_pos)
    var d := camera.project_ray_normal(screen_pos)
    _drag_start_param = SmeshTransform.closest_axis_param(
        _drag_center_world, _world_axis(axis), o, d)

func _update_drag(camera: Camera3D, screen_pos: Vector2) -> void:
    var o := camera.project_ray_origin(screen_pos)
    var d := camera.project_ray_normal(screen_pos)
    # Use the FROZEN drag-start center so the move is absolute (no drift).
    var param := SmeshTransform.closest_axis_param(
        _drag_center_world, _world_axis(_drag_axis), o, d)
    var dist := _snap(param - _drag_start_param)
    var world_delta := _world_axis(_drag_axis) * dist
    var local_delta := SmeshTransform.world_delta_to_local(_editing_mesh.global_transform, world_delta)
    var moved := PackedVector3Array(_drag_start_positions)
    for v in _drag_affected:
        moved[v] = _drag_start_positions[v] + local_delta
    _editing_mesh.set_vertex_positions(moved)
    _refresh_overlay()

func _end_drag() -> void:
    _drag_axis = -1
    var final_positions := PackedVector3Array(_editing_mesh.data.vertex_position)
    if final_positions == _drag_start_positions:
        _refresh_overlay()
        return
    var label: String = ["Vertices", "Edges", "Faces"][maxi(0, _selection.mode - 1)]
    var ur := get_undo_redo()
    ur.create_action("Move Smesh %s" % label)
    ur.add_do_method(_editing_mesh, "set_vertex_positions", final_positions)
    ur.add_undo_method(_editing_mesh, "set_vertex_positions", _drag_start_positions)
    ur.commit_action(false)   # already applied live; don't re-run the do method
    _refresh_overlay()

func _grid_size() -> float:
    var level := _editing_mesh.get_parent()
    if level is SmeshLevel:
        return (level as SmeshLevel).default_grid_size
    return 0.25

## Whether transforms snap right now: the Snap toggle, inverted while Ctrl is
## held (matching the editor's "hold Ctrl to (un)snap" behaviour).
func _snap_active() -> bool:
    return _snap_enabled != Input.is_key_pressed(KEY_CTRL)

## Snap `value` to the grid when snapping is active; otherwise fluid.
func _snap(value: float) -> float:
    return SmeshTransform.snap(value, _grid_size()) if _snap_active() else value

# --- Rotate gizmo (sub-object) ---

func _rotate_radius(affected: PackedInt32Array) -> float:
    return _gizmo_axis_len(affected)   # reuse move's selection-span sizing

# Closest axis ring to `screen_pos`; -1 if none within HANDLE_PIXELS.
func _hit_test_rotate(camera: Camera3D, screen_pos: Vector2) -> int:
    var affected := SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
    if affected.is_empty():
        return -1
    var center_local := SmeshTransform.centroid_local(_editing_mesh.data, affected)
    var radius := _rotate_radius(affected)
    var best := -1
    var best_d := HANDLE_PIXELS
    var seg := 48
    for a in range(3):
        var axis_l: Vector3 = GIZMO_AXES[a]
        var pb := SmeshTransform.plane_basis(axis_l)
        var e1: Vector3 = pb[0]
        var e2: Vector3 = pb[1]
        var prev := Vector2.ZERO
        for i in range(seg + 1):
            var t := TAU * i / seg
            var p_local := center_local + (e1 * cos(t) + e2 * sin(t)) * radius
            var sp := camera.unproject_position(_editing_mesh.global_transform * p_local)
            if i > 0:
                var d := _point_seg_dist_2d(screen_pos, prev, sp)
                if d < best_d:
                    best_d = d
                    best = a
            prev = sp
    return best

func _begin_rotate(_camera: Camera3D, screen_pos: Vector2, axis: int) -> void:
    _rot_axis = axis
    _rot_affected = SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
    _rot_start_positions = PackedVector3Array(_editing_mesh.data.vertex_position)
    _rot_center_local = SmeshTransform.centroid_local(_editing_mesh.data, _rot_affected)
    _rot_radius = _rotate_radius(_rot_affected)
    _rot_start_x = screen_pos.x

func _update_rotate(_camera: Camera3D, screen_pos: Vector2) -> void:
    # Horizontal travel from the grab point drives the angle; 15° snap when on.
    var raw := deg_to_rad(ROTATE_DEG_PER_PX * (screen_pos.x - _rot_start_x))
    var step := deg_to_rad(ROTATE_SNAP_DEG)
    var angle := roundf(raw / step) * step if _snap_active() else raw
    var moved := SmeshTransform.rotated_positions(
        _editing_mesh.data, _rot_affected, _rot_center_local, GIZMO_AXES[_rot_axis], angle)
    _editing_mesh.set_vertex_positions(moved)
    _refresh_overlay()

func _end_rotate() -> void:
    _rot_axis = -1
    var final_positions := PackedVector3Array(_editing_mesh.data.vertex_position)
    if final_positions == _rot_start_positions:
        _refresh_overlay()
        return
    var label: String = ["Vertices", "Edges", "Faces"][maxi(0, _selection.mode - 1)]
    var ur := get_undo_redo()
    ur.create_action("Rotate Smesh %s" % label)
    ur.add_do_method(_editing_mesh, "set_vertex_positions", final_positions)
    ur.add_undo_method(_editing_mesh, "set_vertex_positions", _rot_start_positions)
    ur.commit_action(false)
    _refresh_overlay()

# --- Scale gizmo (object box-resize) ---

func _scale_input(camera: Camera3D, event: InputEvent) -> int:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        var mb := event as InputEventMouseButton
        if mb.pressed:
            if _begin_scale(camera, mb.position):
                return EditorPlugin.AFTER_GUI_INPUT_STOP
            return EditorPlugin.AFTER_GUI_INPUT_PASS   # not on a handle -> Godot
        elif _scale_axis != -1:
            _end_scale()
            return EditorPlugin.AFTER_GUI_INPUT_STOP
    if event is InputEventMouseMotion and _scale_axis != -1:
        _update_scale(camera, (event as InputEventMouseMotion).position)
        return EditorPlugin.AFTER_GUI_INPUT_STOP
    return EditorPlugin.AFTER_GUI_INPUT_PASS

# The face-center handle position (mesh-local) for an axis and side.
func _scale_handle_local(axis: int, positive: bool) -> Vector3:
    var c := _scale_box.position + _scale_box.size * 0.5
    var ext := _scale_box.size * 0.5
    var h := c
    h[axis] = (c[axis] + ext[axis]) if positive else (c[axis] - ext[axis])
    return h

func _begin_scale(camera: Camera3D, screen_pos: Vector2) -> bool:
    var best_axis := -1
    var best_pos := false
    var best_d := HANDLE_PIXELS
    for a in range(3):
        for positive in [false, true]:
            var hw: Vector3 = _editing_mesh.global_transform * _scale_handle_local(a, positive)
            var sp := camera.unproject_position(hw)
            var d := sp.distance_to(screen_pos)
            if d < best_d:
                best_d = d
                best_axis = a
                best_pos = positive
    if best_axis == -1:
        return false
    _scale_axis = best_axis
    _scale_positive = best_pos
    _scale_start_positions = PackedVector3Array(_editing_mesh.data.vertex_position)
    var c := _scale_box.position + _scale_box.size * 0.5
    var ext := _scale_box.size * 0.5
    _scale_start_plane = (c[best_axis] + ext[best_axis]) if best_pos else (c[best_axis] - ext[best_axis])
    _scale_anchor = (c[best_axis] - ext[best_axis]) if best_pos else (c[best_axis] + ext[best_axis])
    var o := camera.project_ray_origin(screen_pos)
    var d := camera.project_ray_normal(screen_pos)
    _scale_start_param = SmeshTransform.closest_axis_param(
        _editing_mesh.global_transform * _scale_handle_local(best_axis, best_pos),
        _world_axis(best_axis), o, d)
    return true

func _update_scale(camera: Camera3D, screen_pos: Vector2) -> void:
    var o := camera.project_ray_origin(screen_pos)
    var d := camera.project_ray_normal(screen_pos)
    var param := SmeshTransform.closest_axis_param(
        _editing_mesh.global_transform * _scale_handle_local(_scale_axis, _scale_positive),
        _world_axis(_scale_axis), o, d)
    var delta := _snap(param - _scale_start_param)
    # `delta` is signed movement along the world +axis; the moving face's plane
    # coordinate is on that same axis, so it adds directly for both faces.
    var new_plane := _scale_start_plane + delta
    # Don't let the moving face cross the anchor: keep at least one grid of span.
    var min_span := maxf(_grid_size(), 0.01)
    if _scale_positive:
        new_plane = maxf(new_plane, _scale_anchor + min_span)
    else:
        new_plane = minf(new_plane, _scale_anchor - min_span)
    var moved := SmeshTransform.resize_along_axis(
        _scale_start_positions, _scale_axis, _scale_anchor, _scale_start_plane, new_plane)
    _editing_mesh.set_vertex_positions(moved)
    _refresh_overlay()   # _scale_box stays frozen while _scale_axis != -1

func _end_scale() -> void:
    _scale_axis = -1
    var final_positions := PackedVector3Array(_editing_mesh.data.vertex_position)
    if final_positions == _scale_start_positions:
        _refresh_overlay()
        return
    var ur := get_undo_redo()
    ur.create_action("Resize Smesh Mesh")
    ur.add_do_method(_editing_mesh, "set_vertex_positions", final_positions)
    ur.add_undo_method(_editing_mesh, "set_vertex_positions", _scale_start_positions)
    ur.commit_action(false)
    _refresh_overlay()

# --- Overlay ---

func _refresh_overlay() -> void:
    _clear_overlay()
    if _editing_mesh == null or _editing_mesh.data == null:
        return
    _overlay = SmeshOverlay.new()
    _editing_mesh.add_child(_overlay)
    _overlay.render(_editing_mesh.data, _selection)
    match _active_gizmo():
        "move":
            var affected := SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
            if affected.is_empty():
                return
            if _drag_axis != -1:
                # Follow the selection live during the drag (the frozen center is
                # only the math reference, kept in _drag_center_world for no drift).
                var live_center := SmeshTransform.centroid_local(_editing_mesh.data, _drag_affected)
                _overlay.draw_move_gizmo(live_center, _drag_axis_len, _drag_axis)
            else:
                _gizmo_center_local = SmeshTransform.centroid_local(_editing_mesh.data, affected)
                _overlay.draw_move_gizmo(_gizmo_center_local, _gizmo_axis_len(affected), _hover_axis)
        "rotate":
            var raffected := SmeshTransform.affected_vertices(_editing_mesh.data, _selection)
            if raffected.is_empty():
                return
            if _rot_axis != -1:
                _overlay.draw_rotate_gizmo(_rot_center_local, _rot_radius, _rot_axis)
            else:
                _rot_center_local = SmeshTransform.centroid_local(_editing_mesh.data, raffected)
                _overlay.draw_rotate_gizmo(_rot_center_local, _rotate_radius(raffected), _hover_axis)
        "scale":
            if _scale_axis == -1:
                # Not dragging: the gizmo box and the math reference are the same.
                _scale_box = SmeshTransform.local_aabb(_editing_mesh.data)
                _overlay.draw_scale_gizmo(_scale_box)
            else:
                # Dragging: keep the frozen `_scale_box` for the cursor math (no
                # drift), but draw at the live resizing box so handles follow.
                _overlay.draw_scale_gizmo(SmeshTransform.local_aabb(_editing_mesh.data))

func _clear_overlay() -> void:
    if _overlay != null and is_instance_valid(_overlay):
        _overlay.get_parent().remove_child(_overlay)
        _overlay.free()
    _overlay = null
