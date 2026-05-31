@tool
class_name SmeshTransform
extends RefCounted

const SmeshSelection = preload("res://addons/smesh/editor/selection.gd")

## The unique set of vertex ids a transform should move, given the selection:
## vertex mode -> the selected verts; edge mode -> both endpoints of each edge;
## face mode -> all corners of each face. OBJECT mode -> empty.
static func affected_vertices(data: SmeshMeshData, selection: SmeshSelection) -> PackedInt32Array:
    var m := data.to_half_edge()
    var seen := {}
    var out := PackedInt32Array()
    var add := func(v: int) -> void:
        if not seen.has(v):
            seen[v] = true
            out.append(v)
    match selection.mode:
        SmeshSelection.VERTEX:
            for v in selection.verts:
                add.call(v)
        SmeshSelection.EDGE:
            for h in selection.edges:
                add.call(m.he_from_vertex(h))
                add.call(m.he_vertex[h])
        SmeshSelection.FACE:
            for f in selection.faces:
                for v in m.face_vertices(f):
                    add.call(v)
    return out

## Average position (mesh-local) of the given vertices.
static func centroid_local(data: SmeshMeshData, verts: PackedInt32Array) -> Vector3:
    if verts.is_empty():
        return Vector3.ZERO
    var s := Vector3.ZERO
    for v in verts:
        s += data.vertex_position[v]
    return s / verts.size()

## Parameter t along the axis line (origin c, unit dir u) of the point of
## closest approach to the ray (origin o, unit dir d). Used to convert mouse
## movement into a signed distance along a gizmo axis. Falls back to projecting
## the ray origin when ray and axis are near-parallel.
static func closest_axis_param(c: Vector3, u: Vector3, o: Vector3, d: Vector3) -> float:
    var w0 := c - o
    var b := u.dot(d)
    var denom := 1.0 - b * b
    if absf(denom) < 0.00001:
        return (o - c).dot(u)   # parallel: project ray origin onto axis
    var dd := u.dot(w0)
    var ee := d.dot(w0)
    return (b * ee - dd) / denom

## Round `value` to the nearest multiple of `grid`. grid <= 0 means no snap.
static func snap(value: float, grid: float) -> float:
    if grid <= 0.0:
        return value
    return roundf(value / grid) * grid

## Convert a world-space delta into the mesh's local space (direction only).
static func world_delta_to_local(mesh_xform: Transform3D, world_delta: Vector3) -> Vector3:
    return mesh_xform.affine_inverse().basis * world_delta

## Return a full copy of the mesh's vertex positions with `verts` offset by
## `local_delta`. Does not mutate `data`.
static func translated_positions(data: SmeshMeshData, verts: PackedInt32Array, local_delta: Vector3) -> PackedVector3Array:
    var out := PackedVector3Array(data.vertex_position)
    for v in verts:
        out[v] = out[v] + local_delta
    return out

## Axis-aligned bounding box over the mesh's local vertex positions.
static func local_aabb(data: SmeshMeshData) -> AABB:
    if data.vertex_position.is_empty():
        return AABB()
    var lo := data.vertex_position[0]
    var hi := lo
    for p in data.vertex_position:
        lo = lo.min(p)
        hi = hi.max(p)
    return AABB(lo, hi - lo)

## Right-handed orthonormal basis (e1, e2) of the plane perpendicular to unit
## axis `u`, chosen so that e1 x e2 == u. Returns [e1, e2].
static func plane_basis(u: Vector3) -> Array:
    var a := Vector3.UP if absf(u.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
    var e1 := u.cross(a).normalized()
    var e2 := u.cross(e1)
    return [e1, e2]

## A full copy of the position array with `verts` rotated by `angle` radians about
## local axis `axis_local` through `center_local`. Does not mutate `data`.
static func rotated_positions(data: SmeshMeshData, verts: PackedInt32Array, center_local: Vector3, axis_local: Vector3, angle: float) -> PackedVector3Array:
    var basis := Basis(axis_local.normalized(), angle)
    var out := PackedVector3Array(data.vertex_position)
    for v in verts:
        out[v] = center_local + basis * (Vector3(out[v]) - center_local)
    return out

## One-sided scale of a position array along `axis` (0=X,1=Y,2=Z): the plane at
## `old_plane` maps to `new_plane`, while `anchor` (the opposite face plane)
## stays fixed. Returns a new array; does not mutate the input. If the span
## (old_plane - anchor) is ~0, returns an unchanged copy.
static func resize_along_axis(positions: PackedVector3Array, axis: int, anchor: float, old_plane: float, new_plane: float) -> PackedVector3Array:
    var out := PackedVector3Array(positions)
    var span := old_plane - anchor
    if absf(span) < 0.00001:
        return out
    var s := (new_plane - anchor) / span
    for i in range(out.size()):
        var p := out[i]
        p[axis] = anchor + (p[axis] - anchor) * s
        out[i] = p
    return out
