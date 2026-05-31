@tool
class_name SmeshMeshData
extends Resource

## Serializable storage for a half-edge mesh. Lives inline in the host
## .tscn. Convert to/from the in-memory HalfEdgeMesh with to_half_edge()
## and from_half_edge().

const CURRENT_FORMAT := 1

@export var format_version: int = CURRENT_FORMAT

@export var vertex_position: PackedVector3Array = PackedVector3Array()
@export var vertex_out_he: PackedInt32Array = PackedInt32Array()

@export var he_vertex: PackedInt32Array = PackedInt32Array()
@export var he_twin: PackedInt32Array = PackedInt32Array()
@export var he_next: PackedInt32Array = PackedInt32Array()
@export var he_face: PackedInt32Array = PackedInt32Array()

@export var face_he: PackedInt32Array = PackedInt32Array()
@export var face_material_slot: PackedInt32Array = PackedInt32Array()
@export var face_normal: PackedVector3Array = PackedVector3Array()

## Material palette; faces index into this via face_material_slot.
@export var materials: Array[Material] = []

## Per-face UV transform (parallel to faces).
@export var face_uv_scale: PackedVector2Array = PackedVector2Array()
@export var face_uv_offset: PackedVector2Array = PackedVector2Array()
@export var face_uv_rotation: PackedFloat32Array = PackedFloat32Array()

## Opt OUT of collision. Default false: the collision baker gives this mesh a
## trimesh collider. Set true for special meshes that shouldn't collide
## (triggers, decoration, clip-through shells).
@export var no_collision: bool = false

## Original primitive parameters (e.g. {"type": "block", "size": Vector3}).
@export var params: Dictionary = {}
## Once any topology op runs, params become advisory and are not re-applied.
@export var topology_dirty: bool = false

func from_half_edge(m: HalfEdgeMesh) -> void:
    vertex_position = PackedVector3Array(m.vertex_position)
    vertex_out_he = PackedInt32Array(m.vertex_out_he)
    he_vertex = PackedInt32Array(m.he_vertex)
    he_twin = PackedInt32Array(m.he_twin)
    he_next = PackedInt32Array(m.he_next)
    he_face = PackedInt32Array(m.he_face)
    face_he = PackedInt32Array(m.face_he)
    face_material_slot = PackedInt32Array(m.face_material_slot)
    face_normal = PackedVector3Array(m.face_normal)
    face_uv_scale = PackedVector2Array(m.face_uv_scale)
    face_uv_offset = PackedVector2Array(m.face_uv_offset)
    face_uv_rotation = PackedFloat32Array(m.face_uv_rotation)
    format_version = CURRENT_FORMAT

func to_half_edge() -> HalfEdgeMesh:
    var m := HalfEdgeMesh.new()
    m.vertex_position = _to_vec3_array(vertex_position)
    m.vertex_out_he = _to_int_array(vertex_out_he)
    m.he_vertex = _to_int_array(he_vertex)
    m.he_twin = _to_int_array(he_twin)
    m.he_next = _to_int_array(he_next)
    m.he_face = _to_int_array(he_face)
    m.face_he = _to_int_array(face_he)
    m.face_material_slot = _to_int_array(face_material_slot)
    m.face_normal = _to_vec3_array(face_normal)
    var fcount := m.face_he.size()
    if face_uv_scale.size() == fcount:
        m.face_uv_scale = _to_vec2_array(face_uv_scale)
        m.face_uv_offset = _to_vec2_array(face_uv_offset)
        m.face_uv_rotation = _to_float_array(face_uv_rotation)
    else:
        m.face_uv_scale = []
        m.face_uv_offset = []
        m.face_uv_rotation = []
        for i in range(fcount):
            m.face_uv_scale.append(Vector2.ONE)
            m.face_uv_offset.append(Vector2.ZERO)
            m.face_uv_rotation.append(0.0)
    return m

static func _to_int_array(p: PackedInt32Array) -> Array[int]:
    var a: Array[int] = []
    a.resize(p.size())
    for i in range(p.size()):
        a[i] = p[i]
    return a

static func _to_vec3_array(p: PackedVector3Array) -> Array[Vector3]:
    var a: Array[Vector3] = []
    a.resize(p.size())
    for i in range(p.size()):
        a[i] = p[i]
    return a

static func _to_vec2_array(p: PackedVector2Array) -> Array[Vector2]:
    var a: Array[Vector2] = []
    a.resize(p.size())
    for i in range(p.size()):
        a[i] = p[i]
    return a

static func _to_float_array(p: PackedFloat32Array) -> Array[float]:
    var a: Array[float] = []
    a.resize(p.size())
    for i in range(p.size()):
        a[i] = p[i]
    return a
