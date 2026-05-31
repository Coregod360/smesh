@tool
class_name SmeshPicker
extends RefCounted

const SmeshTriangulate = preload("res://addons/smesh/runtime/mesh/triangulate.gd")

## Transform a world-space ray into a mesh's local space. Returns a small
## struct {origin, direction} (direction renormalized).
static func ray_to_local(mesh_global_xform: Transform3D, world_origin: Vector3, world_dir: Vector3) -> Dictionary:
    var inv := mesh_global_xform.affine_inverse()
    var o := inv * world_origin
    var d := (inv.basis * world_dir).normalized()
    return {"origin": o, "direction": d}

## Raycast a ray (in mesh-local space) against every triangulated face.
## Returns {face: int, point: Vector3, distance: float}; face == -1 on miss.
static func raycast_face(data: SmeshMeshData, origin: Vector3, dir: Vector3) -> Dictionary:
    var m := data.to_half_edge()
    var best_face := -1
    var best_dist := INF
    var best_point := Vector3.ZERO
    for f in range(m.face_count()):
        var poly := m.face_polygon(f)
        var tris := SmeshTriangulate.triangulate_face(poly, m.face_normal[f])
        var i := 0
        while i < tris.size():
            var a: Vector3 = poly[tris[i]]
            var b: Vector3 = poly[tris[i + 1]]
            var c: Vector3 = poly[tris[i + 2]]
            var hit = Geometry3D.ray_intersects_triangle(origin, dir, a, b, c)
            if hit != null:
                var d := origin.distance_to(hit)
                if d < best_dist:
                    best_dist = d
                    best_face = f
                    best_point = hit
            i += 3
    return {"face": best_face, "point": best_point, "distance": best_dist}

## The vertex id of `face` nearest to `point` (in mesh-local space).
static func nearest_vertex_in_face(data: SmeshMeshData, face: int, point: Vector3) -> int:
    var m := data.to_half_edge()
    var best := -1
    var best_d := INF
    for v in m.face_vertices(face):
        var d := m.vertex_position[v].distance_to(point)
        if d < best_d:
            best_d = d
            best = v
    return best

## The canonical half-edge id (min(h, twin)) of the edge of `face` nearest to
## `point` (in mesh-local space).
static func nearest_edge_in_face(data: SmeshMeshData, face: int, point: Vector3) -> int:
    var m := data.to_half_edge()
    var best := -1
    var best_d := INF
    for h in m.face_half_edges(face):
        var a := m.vertex_position[m.he_from_vertex(h)]
        var b := m.vertex_position[m.he_vertex[h]]
        var d := _point_segment_distance(point, a, b)
        if d < best_d:
            best_d = d
            var twin := m.he_twin[h]
            best = h if (twin == -1 or h < twin) else twin
    return best

static func _point_segment_distance(p: Vector3, a: Vector3, b: Vector3) -> float:
    var ab := b - a
    var t := 0.0
    var len_sq := ab.length_squared()
    if len_sq > 0.0:
        t = clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
    return p.distance_to(a + ab * t)
