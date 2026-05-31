@tool
class_name SmeshDisplace
extends RefCounted

## Displacement: subdivide a quad face into a grid and push the interior grid
## vertices into terrain/rock. The kind of organic, non-planar surface that
## boolean CSG and flat primitives fundamentally cannot produce.

## Bilinear point on a quad with corners a=(0,0) b=(1,0) c=(1,1) d=(0,1).
static func _bilerp(a: Vector3, b: Vector3, c: Vector3, d: Vector3, u: float, v: float) -> Vector3:
    return a.lerp(b, u).lerp(d.lerp(c, u), v)

static func _add_edge(sub: Dictionary, a: int, b: int, mids: Array) -> void:
    sub["%d:%d" % [a, b]] = mids
    var rev: Array = mids.duplicate()
    rev.reverse()
    sub["%d:%d" % [b, a]] = rev

## Subdivide quad `face` into an n×n grid of quads. Shared boundary edges are
## split in the neighbouring faces too (so the mesh stays manifold). Returns
## { mesh: HalfEdgeMesh, interior: PackedInt32Array } (interior = grid verts not
## on the boundary ring) or null if `face` isn't a quad.
static func subdivide_quad(m: HalfEdgeMesh, face: int, n: int) -> Variant:
    var loop := m.face_vertices(face)
    if loop.size() != 4 or n < 1:
        return null
    var corners := [loop[0], loop[1], loop[2], loop[3]]
    var pa: Vector3 = m.vertex_position[corners[0]]
    var pb: Vector3 = m.vertex_position[corners[1]]
    var pc: Vector3 = m.vertex_position[corners[2]]
    var pd: Vector3 = m.vertex_position[corners[3]]
    var positions: Array[Vector3] = m.vertex_position.duplicate()

    var grid: Array = []
    for i in range(n + 1):
        var row: Array = []
        for j in range(n + 1):
            var corner := -1
            if i == 0 and j == 0: corner = corners[0]
            elif i == n and j == 0: corner = corners[1]
            elif i == n and j == n: corner = corners[2]
            elif i == 0 and j == n: corner = corners[3]
            if corner != -1:
                row.append(corner)
            else:
                row.append(positions.size())
                positions.append(_bilerp(pa, pb, pc, pd, float(i) / n, float(j) / n))
        grid.append(row)

    var sub := {}
    var ab: Array = []
    var bc: Array = []
    var cd: Array = []
    var da: Array = []
    for i in range(1, n): ab.append(grid[i][0])
    for j in range(1, n): bc.append(grid[n][j])
    for i in range(n - 1, 0, -1): cd.append(grid[i][n])
    for j in range(n - 1, 0, -1): da.append(grid[0][j])
    _add_edge(sub, corners[0], corners[1], ab)
    _add_edge(sub, corners[1], corners[2], bc)
    _add_edge(sub, corners[2], corners[3], cd)
    _add_edge(sub, corners[3], corners[0], da)

    var specs: Array = []
    for f in range(m.face_count()):
        if f == face:
            for i in range(n):
                for j in range(n):
                    var q: Array[int] = [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]
                    specs.append(SmeshFaceOps._face_spec(m, face, q))
        else:
            var fl := m.face_vertices(f)
            var newloop: Array[int] = []
            for k in range(fl.size()):
                var u: int = fl[k]
                var w: int = fl[(k + 1) % fl.size()]
                newloop.append(u)
                var key := "%d:%d" % [u, w]
                if sub.has(key):
                    for s in sub[key]:
                        newloop.append(int(s))
            specs.append(SmeshFaceOps._face_spec(m, f, newloop))

    var interior := PackedInt32Array()
    for i in range(1, n):
        for j in range(1, n):
            interior.append(grid[i][j])
    return {"mesh": SmeshFaceOps._rebuild_from_faces(positions, specs), "interior": interior}

## Average incident face normal per vertex (unit), for offsetting along.
static func _vertex_normals(m: HalfEdgeMesh) -> Array:
    var acc: Array = []
    for v in range(m.vertex_count()):
        acc.append(Vector3.ZERO)
    for f in range(m.face_count()):
        for v in m.face_vertices(f):
            acc[v] += m.face_normal[f]
    for v in range(acc.size()):
        var nv: Vector3 = acc[v]
        acc[v] = nv.normalized() if nv.length() > 0.0001 else Vector3.UP
    return acc

## Offset `vert_ids` along their vertex normals by 3D noise. Returns a new
## position array (position-only change; topology untouched).
static func noise_displace(m: HalfEdgeMesh, vert_ids: PackedInt32Array, amplitude: float, frequency: float, seed: int) -> Array[Vector3]:
    m.compute_normals()
    var vn := _vertex_normals(m)
    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.frequency = frequency
    noise.seed = seed
    var positions: Array[Vector3] = m.vertex_position.duplicate()
    for v in vert_ids:
        var p: Vector3 = positions[v]
        positions[v] = p + (vn[v] as Vector3) * (noise.get_noise_3d(p.x, p.y, p.z) * amplitude)
    return positions

## One-shot: subdivide `face` into an n×n grid and noise-displace its interior
## into terrain. Returns the new mesh (or the original if `face` isn't a quad).
static func displace_face(m: HalfEdgeMesh, face: int, n: int, amplitude: float, frequency: float, seed: int) -> HalfEdgeMesh:
    var res = subdivide_quad(m, face, n)
    if res == null:
        return m
    var dm: HalfEdgeMesh = res.mesh
    dm.vertex_position = noise_displace(dm, res.interior, amplitude, frequency, seed)
    dm.compute_normals()
    return dm
