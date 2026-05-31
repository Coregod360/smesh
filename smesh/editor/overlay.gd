@tool
class_name SmeshOverlay
extends MeshInstance3D

const SmeshTriangulate = preload("res://addons/smesh/runtime/mesh/triangulate.gd")
const SmeshSelection = preload("res://addons/smesh/editor/selection.gd")

# Base mesh edges are blue; the active selection is highlighted in orange.
const WIRE_COLOR := Color(0.25, 0.55, 1.0, 0.9)   # all mesh edges (always drawn)
const FACE_COLOR := Color(1.0, 0.55, 0.1, 0.4)    # selected face fill (orange)
const EDGE_COLOR := Color(1.0, 0.55, 0.1, 1.0)    # selected edge (orange)
const VERT_COLOR := Color(1.0, 0.6, 0.15, 1.0)    # selected vertex (orange)
const AXIS_X := Color(0.9, 0.2, 0.2, 1.0)
const AXIS_Y := Color(0.2, 0.9, 0.2, 1.0)
const AXIS_Z := Color(0.3, 0.4, 1.0, 1.0)
# Vertex-mode handles: every vertex shown so it can be grabbed; selected brighter.
const HANDLE_COLOR := Color(0.6, 0.85, 1.0, 0.9)
const HANDLE_SIZE := 0.06
const GIZMO_HOVER := Color(1.0, 0.9, 0.35, 1.0)   # axis under the cursor

func _ready() -> void:
    # Overlay geometry must not be saved with the scene or picked again.
    set_meta("_edit_lock_", true)

## Rebuild the highlight ImmediateMesh from the current selection. The full
## blue wireframe is always drawn (so all geometry, incl. newly extruded edges,
## is visible in every mode); the active selection is highlighted on top.
func render(data: SmeshMeshData, selection: SmeshSelection) -> void:
    var im := ImmediateMesh.new()
    var m := data.to_half_edge()
    _draw_wireframe(im, m)
    match selection.mode:
        SmeshSelection.FACE:
            _draw_faces(im, m, selection.faces)
        SmeshSelection.EDGE:
            _draw_edges(im, m, selection.edges)
        SmeshSelection.VERTEX:
            _draw_vert_handles(im, m, selection.verts)
    mesh = im

func _unshaded_material(color: Color) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = color
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.cull_mode = BaseMaterial3D.CULL_DISABLED
    mat.no_depth_test = true
    mat.vertex_color_use_as_albedo = true
    return mat

## Draw every edge of the mesh once (object mode wireframe). An edge is drawn
## from its canonical half-edge (twin == -1 or h < twin) to avoid doubles.
func _draw_wireframe(im: ImmediateMesh, m: HalfEdgeMesh) -> void:
    if m.half_edge_count() == 0:
        return
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(WIRE_COLOR))
    for h in range(m.half_edge_count()):
        var twin := m.he_twin[h]
        if twin != -1 and twin < h:
            continue   # already drawn from the canonical side
        im.surface_set_color(WIRE_COLOR)
        im.surface_add_vertex(m.vertex_position[m.he_from_vertex(h)])
        im.surface_add_vertex(m.vertex_position[m.he_vertex[h]])
    im.surface_end()

func _draw_faces(im: ImmediateMesh, m: HalfEdgeMesh, faces: PackedInt32Array) -> void:
    if faces.is_empty():
        return
    im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _unshaded_material(FACE_COLOR))
    for f in faces:
        if f < 0 or f >= m.face_count():
            continue   # stale id after a topology undo/redo
        var poly := m.face_polygon(f)
        var tris := SmeshTriangulate.triangulate_face(poly, m.face_normal[f])
        var i := 0
        while i < tris.size():
            im.surface_set_color(FACE_COLOR)
            im.surface_add_vertex(poly[tris[i]])
            im.surface_add_vertex(poly[tris[i + 1]])
            im.surface_add_vertex(poly[tris[i + 2]])
            i += 3
    im.surface_end()

func _draw_edges(im: ImmediateMesh, m: HalfEdgeMesh, edges: PackedInt32Array) -> void:
    if edges.is_empty():
        return
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(EDGE_COLOR))
    for h in edges:
        if h < 0 or h >= m.half_edge_count():
            continue
        im.surface_set_color(EDGE_COLOR)
        im.surface_add_vertex(m.vertex_position[m.he_from_vertex(h)])
        im.surface_add_vertex(m.vertex_position[m.he_vertex[h]])
    im.surface_end()

## Vertex mode: draw EVERY vertex as a grabbable handle (so they can be targeted),
## with the selected ones highlighted larger/brighter. Only called in Vertex mode.
func _draw_vert_handles(im: ImmediateMesh, m: HalfEdgeMesh, selected: PackedInt32Array) -> void:
    var sel := {}
    for v in selected:
        sel[v] = true
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(HANDLE_COLOR))
    for v in range(m.vertex_count()):
        if sel.has(v):
            continue
        _cross(im, m.vertex_position[v], HANDLE_SIZE, HANDLE_COLOR)
    im.surface_end()
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(VERT_COLOR))
    for v in selected:
        if v < 0 or v >= m.vertex_count():
            continue
        _cross(im, m.vertex_position[v], HANDLE_SIZE * 1.7, VERT_COLOR)
    im.surface_end()

func _cross(im: ImmediateMesh, p: Vector3, r: float, color: Color) -> void:
    for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
        im.surface_set_color(color)
        im.surface_add_vertex(p - axis * r)
        im.surface_add_vertex(p + axis * r)

## Append a translate gizmo to the current ImmediateMesh: three world-axis arrows
## (shaft + solid cone head) of length `axis_len` (mesh-local) from `center_local`.
## `hover_axis` (0/1/2 or -1) is drawn highlighted.
func draw_move_gizmo(center_local: Vector3, axis_len: float, hover_axis: int) -> void:
    var im := mesh as ImmediateMesh
    if im == null:
        im = ImmediateMesh.new()
        mesh = im
    var cols := [AXIS_X, AXIS_Y, AXIS_Z]
    var dirs := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
    for a in range(3):
        var col: Color = GIZMO_HOVER if a == hover_axis else cols[a]
        _move_axis(im, center_local, dirs[a], axis_len, col)

func _move_axis(im: ImmediateMesh, c: Vector3, dir: Vector3, length: float, color: Color) -> void:
    var head := length * 0.26
    var tip := c + dir * length
    var shaft_end := tip - dir * head
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(color))
    im.surface_set_color(color)
    im.surface_add_vertex(c)
    im.surface_add_vertex(shaft_end)
    im.surface_end()
    _cone(im, shaft_end, tip, length * 0.075, color)

func _cone(im: ImmediateMesh, base: Vector3, apex: Vector3, radius: float, color: Color) -> void:
    var n := (apex - base).normalized()
    var ref := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
    var e1 := n.cross(ref).normalized()
    var e2 := n.cross(e1)
    var seg := 12
    im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _unshaded_material(color))
    for i in range(seg):
        var t0 := TAU * i / seg
        var t1 := TAU * (i + 1) / seg
        var p0 := base + (e1 * cos(t0) + e2 * sin(t0)) * radius
        var p1 := base + (e1 * cos(t1) + e2 * sin(t1)) * radius
        im.surface_set_color(color)
        im.surface_add_vertex(p0)
        im.surface_add_vertex(p1)
        im.surface_add_vertex(apex)
        im.surface_set_color(color)
        im.surface_add_vertex(base)
        im.surface_add_vertex(p1)
        im.surface_add_vertex(p0)
    im.surface_end()

## Draw the object scale gizmo for `box` (mesh-local AABB): three axis lines
## spanning face-to-face through the box center, with a small marker at each of
## the 6 face centers (the drag handles). Appended to the current ImmediateMesh.
func draw_scale_gizmo(box: AABB) -> void:
    var im := mesh as ImmediateMesh
    if im == null:
        im = ImmediateMesh.new()
        mesh = im
    var c := box.position + box.size * 0.5
    var ext := box.size * 0.5
    _scale_axis(im, c, Vector3(ext.x, 0, 0), AXIS_X)
    _scale_axis(im, c, Vector3(0, ext.y, 0), AXIS_Y)
    _scale_axis(im, c, Vector3(0, 0, ext.z), AXIS_Z)

func _scale_axis(im: ImmediateMesh, c: Vector3, half: Vector3, color: Color) -> void:
    var a := c - half   # negative face center
    var b := c + half   # positive face center
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(color))
    im.surface_set_color(color)
    im.surface_add_vertex(a)
    im.surface_add_vertex(b)
    im.surface_end()
    _handle_marker(im, a, color)
    _handle_marker(im, b, color)

func _handle_marker(im: ImmediateMesh, p: Vector3, color: Color) -> void:
    # A small 3-axis cross marks a draggable handle.
    var r := 0.06
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(color))
    for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
        im.surface_set_color(color)
        im.surface_add_vertex(p - axis * r)
        im.surface_add_vertex(p + axis * r)
    im.surface_end()

## Draw the rotate gizmo: three axis rings of radius `radius` (mesh-local)
## centred at `center_local`, one in each axis plane. Appended to the current
## ImmediateMesh.
func draw_rotate_gizmo(center_local: Vector3, radius: float, hover_axis: int) -> void:
    var im := mesh as ImmediateMesh
    if im == null:
        im = ImmediateMesh.new()
        mesh = im
    var cols := [AXIS_X, AXIS_Y, AXIS_Z]
    var dirs := [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]
    for a in range(3):
        var col: Color = GIZMO_HOVER if a == hover_axis else cols[a]
        _gizmo_ring(im, center_local, dirs[a], radius, col)

func _gizmo_ring(im: ImmediateMesh, c: Vector3, axis: Vector3, radius: float, color: Color) -> void:
    var a := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
    var e1 := axis.cross(a).normalized()
    var e2 := axis.cross(e1)
    var seg := 48
    im.surface_begin(Mesh.PRIMITIVE_LINES, _unshaded_material(color))
    for i in range(seg):
        var t0 := TAU * i / seg
        var t1 := TAU * (i + 1) / seg
        im.surface_set_color(color)
        im.surface_add_vertex(c + (e1 * cos(t0) + e2 * sin(t0)) * radius)
        im.surface_add_vertex(c + (e1 * cos(t1) + e2 * sin(t1)) * radius)
    im.surface_end()
