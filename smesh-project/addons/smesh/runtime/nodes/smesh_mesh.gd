@tool
@icon("res://addons/smesh/icons/smesh_mesh.svg")
class_name SmeshMesh
extends MeshInstance3D

## One editable Smesh mesh. Owns a SmeshMeshData (source of truth) and
## regenerates a renderable ArrayMesh from it. The ArrayMesh is NOT
## serialized; it is rebuilt from `data` on _ready.

const SmeshTriangulate = preload("res://addons/smesh/runtime/mesh/triangulate.gd")
const SmeshPrimitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshUV = preload("res://addons/smesh/runtime/mesh/uv.gd")

## Emitted after the geometry is replaced (incl. via undo/redo of set_data /
## set_vertex_positions). The editor uses this to refresh its overlay.
signal mesh_changed()

@export var data: SmeshMeshData:
	set(value):
		data = value
		if is_inside_tree():
			rebuild()

## Build the default 1 m block data used when a SmeshMesh is added in-editor
## with no data assigned (mirrors CSGBox3D's default box).
static func default_block_data() -> SmeshMeshData:
	var he := SmeshPrimitives.build_block(Vector3.ONE)
	he.params = {"type": "block", "size": Vector3.ONE}
	var d := SmeshMeshData.new()
	d.from_half_edge(he)
	d.params = he.params
	return d

func _enter_tree() -> void:
	# Only fabricate data while authoring. A shipped level always supplies its
	# own data from the .tscn, so never invent geometry at game runtime.
	if data == null and Engine.is_editor_hint():
		data = default_block_data()

func _ready() -> void:
	rebuild()

## Replace the whole mesh data (topology + positions) and rebuild. The do/undo
## funnel for topology-changing operations like extrude.
func set_data(new_data: SmeshMeshData) -> void:
	data = new_data
	rebuild()
	mesh_changed.emit()

## Replace all vertex positions (same count/order) and rebuild. Used by the
## editor's move gizmo for live preview and by undo/redo. Only positions
## change, not connectivity, so topology is untouched.
func set_vertex_positions(positions: PackedVector3Array) -> void:
	if data == null:
		return
	data.vertex_position = positions
	rebuild()
	mesh_changed.emit()

## Regenerate the ArrayMesh from `data`, one surface per material slot.
func rebuild() -> void:
	if data == null:
		mesh = null
		return
	var m := data.to_half_edge()
	m.compute_normals()   # geometry is the source of truth; heals stale/placeholder normals

	# Accumulate per-material-slot surface arrays.
	var slot_positions: Dictionary = {}   # slot -> PackedVector3Array
	var slot_normals: Dictionary = {}     # slot -> PackedVector3Array
	var slot_uvs: Dictionary = {}         # slot -> PackedVector2Array
	var slot_indices: Dictionary = {}     # slot -> PackedInt32Array

	for f in range(m.face_count()):
		var slot := m.face_material_slot[f]
		if not slot_positions.has(slot):
			slot_positions[slot] = PackedVector3Array()
			slot_normals[slot] = PackedVector3Array()
			slot_uvs[slot] = PackedVector2Array()
			slot_indices[slot] = PackedInt32Array()
		var face_poly := m.face_polygon(f)
		var normal := m.face_normal[f]
		var tris := SmeshTriangulate.triangulate_face(face_poly, normal)
		var base: int = slot_positions[slot].size()
		for i in range(face_poly.size()):
			slot_positions[slot].append(face_poly[i])
			slot_normals[slot].append(normal)
			var uv_base := SmeshUV.planar_uv(face_poly[i], normal, 1.0)
			slot_uvs[slot].append(SmeshUV.transform_uv(
				uv_base, m.face_uv_scale[f], m.face_uv_rotation[f], m.face_uv_offset[f]))
		# The triangulator winds CCW relative to the outward normal, but Godot
		# treats clockwise-from-outside as the front face. Reverse each triangle
		# so faces render front-side-out (and back-cull from inside).
		var ti := 0
		while ti < tris.size():
			slot_indices[slot].append(base + tris[ti])
			slot_indices[slot].append(base + tris[ti + 2])
			slot_indices[slot].append(base + tris[ti + 1])
			ti += 3

	var am := ArrayMesh.new()
	var slots := slot_positions.keys()
	slots.sort()
	var surf := 0
	for slot in slots:
		if slot_indices[slot].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = slot_positions[slot]
		arrays[Mesh.ARRAY_NORMAL] = slot_normals[slot]
		arrays[Mesh.ARRAY_TEX_UV] = slot_uvs[slot]
		arrays[Mesh.ARRAY_INDEX] = slot_indices[slot]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if slot < data.materials.size() and data.materials[slot] != null:
			am.surface_set_material(surf, data.materials[slot])
		surf += 1
	mesh = am
