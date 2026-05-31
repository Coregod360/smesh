class_name HalfEdgeMesh
extends RefCounted

## In-memory half-edge mesh. The working representation for all Smesh
## geometry. Build with add_vertex/add_face, then call build_twins() once
## all faces are added.

# --- Vertices ---
var vertex_position: Array[Vector3] = []
var vertex_out_he: Array[int] = []        # one outgoing half-edge, or -1

# --- Half-edges ---
var he_vertex: Array[int] = []            # vertex this half-edge points TO
var he_twin: Array[int] = []              # opposite half-edge, or -1 if boundary
var he_next: Array[int] = []              # next half-edge around the face (CCW)
var he_face: Array[int] = []              # face on the left, or -1 if boundary

# --- Faces ---
var face_he: Array[int] = []              # one bordering half-edge
var face_material_slot: Array[int] = []
var face_normal: Array[Vector3] = []
var face_uv_scale: Array[Vector2] = []     # default (1, 1)
var face_uv_offset: Array[Vector2] = []    # default (0, 0)
var face_uv_rotation: Array[float] = []    # default 0

## Construction parameters from a primitive builder (e.g.
## {"type": "block", "size": Vector3}). Advisory; carried onto SmeshMeshData.
var params: Dictionary = {}

# Internal: maps Vector2i(from_vertex, to_vertex) -> half-edge id, used by
# build_twins(). Cleared after pairing.
var _edge_map: Dictionary = {}

func vertex_count() -> int: return vertex_position.size()
func half_edge_count() -> int: return he_vertex.size()
func face_count() -> int: return face_he.size()

func add_vertex(pos: Vector3) -> int:
    vertex_position.append(pos)
    vertex_out_he.append(-1)
    return vertex_position.size() - 1

## Add a polygon face from an ordered, CCW list of vertex indices.
## Creates one half-edge per corner and links the next-cycle. Twins are
## resolved later by build_twins().
func add_face(verts: Array) -> int:
    assert(verts.size() >= 3, "a face needs at least 3 vertices")
    var face_id := face_he.size()
    var n := verts.size()
    var first_he := he_vertex.size()
    for i in range(n):
        var from_v: int = verts[i]
        var to_v: int = verts[(i + 1) % n]
        var h := he_vertex.size()
        he_vertex.append(to_v)
        he_twin.append(-1)
        he_next.append(first_he + (i + 1) % n)
        he_face.append(face_id)
        vertex_out_he[from_v] = h
        _edge_map[Vector2i(from_v, to_v)] = h
    face_he.append(first_he)
    face_material_slot.append(0)
    face_normal.append(Vector3.UP)
    face_uv_scale.append(Vector2.ONE)
    face_uv_offset.append(Vector2.ZERO)
    face_uv_rotation.append(0.0)
    return face_id

## Append a raw half-edge pointing to `to_vertex` on `face`. twin and next
## default to -1; the caller wires them. Returns the new half-edge id. For use
## by topology operations that build connectivity manually.
func alloc_half_edge(to_vertex: int, face: int) -> int:
    he_vertex.append(to_vertex)
    he_twin.append(-1)
    he_next.append(-1)
    he_face.append(face)
    return he_vertex.size() - 1

## Append a raw face with the given material slot (no bordering half-edge yet).
## Returns the new face id.
func alloc_face(material_slot: int) -> int:
    face_he.append(-1)
    face_material_slot.append(material_slot)
    face_normal.append(Vector3.UP)
    face_uv_scale.append(Vector2.ONE)
    face_uv_offset.append(Vector2.ZERO)
    face_uv_rotation.append(0.0)
    return face_he.size() - 1

## Pair up half-edges that traverse the same edge in opposite directions.
## Call once after all faces are added. Unpaired half-edges stay boundary
## (twin == -1).
func build_twins() -> void:
    for from_to in _edge_map.keys():
        var h: int = _edge_map[from_to]
        if he_twin[h] != -1:
            continue
        var rev := Vector2i(from_to.y, from_to.x)
        if _edge_map.has(rev):
            var t: int = _edge_map[rev]
            he_twin[h] = t
            he_twin[t] = h
    _edge_map.clear()

## The vertex a half-edge originates FROM. Prefers the O(1) twin lookup;
## falls back to walking the face cycle for boundary half-edges. The walk
## is bounded so corrupt (non-closing) topology cannot hang callers such as
## the validator.
func he_from_vertex(h: int) -> int:
    var t := he_twin[h]
    if t != -1:
        return he_vertex[t]
    var cur := h
    var guard := 0
    var limit := he_vertex.size() + 1
    while he_next[cur] != h:
        cur = he_next[cur]
        guard += 1
        if guard > limit:
            return he_vertex[h]   # corrupt cycle; best-effort, do not hang
    return he_vertex[cur]

## The half-edges bordering a face, in next-cycle order starting at face_he.
func face_half_edges(face_id: int) -> Array[int]:
    var out: Array[int] = []
    var start := face_he[face_id]
    var h := start
    while true:
        out.append(h)
        h = he_next[h]
        if h == start:
            break
    return out

## The vertices of a face in order (the FROM vertex of each bordering
## half-edge), i.e. a proper CCW ring of the face's corners.
func face_vertices(face_id: int) -> Array[int]:
    var out: Array[int] = []
    for h in face_half_edges(face_id):
        out.append(he_from_vertex(h))
    return out

## The face's corner positions in order, ready for triangulation/picking.
func face_polygon(face_id: int) -> PackedVector3Array:
    var poly := PackedVector3Array()
    for v in face_vertices(face_id):
        poly.append(vertex_position[v])
    return poly

## Recompute every face normal via Newell's method (robust for non-planar
## and concave polygons; gives a sensible area-weighted average normal).
func compute_normals() -> void:
    for f in range(face_he.size()):
        face_normal[f] = _newell_normal(f)

func _newell_normal(face_id: int) -> Vector3:
    var n := Vector3.ZERO
    var start := face_he[face_id]
    var h := start
    while true:
        var cur := vertex_position[he_vertex[h]]
        var nxt := vertex_position[he_vertex[he_next[h]]]
        n.x += (cur.y - nxt.y) * (cur.z + nxt.z)
        n.y += (cur.z - nxt.z) * (cur.x + nxt.x)
        n.z += (cur.x - nxt.x) * (cur.y + nxt.y)
        h = he_next[h]
        if h == start:
            break
    if n.length() < 0.0000001:
        return Vector3.UP
    return n.normalized()
