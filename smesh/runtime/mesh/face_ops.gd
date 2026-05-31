@tool
class_name SmeshFaceOps
extends RefCounted

## Build a fresh HalfEdgeMesh from `positions` and a list of face specs. Each
## spec is { verts: Array[int], material_slot: int, uv_scale: Vector2,
## uv_offset: Vector2, uv_rotation: float }. Vertices are copied as-is (ids
## preserved); unused ones simply linger. The shared core of delete/invert.
static func _rebuild_from_faces(positions: Array[Vector3], specs: Array) -> HalfEdgeMesh:
    var m := HalfEdgeMesh.new()
    m.vertex_position = positions.duplicate()
    m.vertex_out_he = []
    for i in range(positions.size()):
        m.vertex_out_he.append(-1)
    for spec in specs:
        var nf := m.add_face(spec.verts)
        m.face_material_slot[nf] = spec.material_slot
        m.face_uv_scale[nf] = spec.uv_scale
        m.face_uv_offset[nf] = spec.uv_offset
        m.face_uv_rotation[nf] = spec.uv_rotation
    m.build_twins()
    m.compute_normals()
    return m

static func _face_spec(m: HalfEdgeMesh, f: int, verts: Array[int]) -> Dictionary:
    return {
        "verts": verts,
        "material_slot": m.face_material_slot[f],
        "uv_scale": m.face_uv_scale[f],
        "uv_offset": m.face_uv_offset[f],
        "uv_rotation": m.face_uv_rotation[f],
    }

## Return a new mesh with `faces` removed, leaving a hole (their border edges
## become boundary). Ids are remapped.
static func delete_faces(m: HalfEdgeMesh, faces: PackedInt32Array) -> HalfEdgeMesh:
    var del := {}
    for f in faces:
        del[f] = true
    var specs: Array = []
    for f in range(m.face_count()):
        if del.has(f):
            continue
        specs.append(_face_spec(m, f, m.face_vertices(f)))
    return _rebuild_from_faces(m.vertex_position, specs)

## Return a new mesh with every face's winding reversed, so all normals flip to
## the opposite side (e.g. a box becomes a hollow interior). Topology and ids
## are otherwise preserved (face count, vertices). Material/UV per face kept.
static func invert_normals(m: HalfEdgeMesh) -> HalfEdgeMesh:
    var specs: Array = []
    for f in range(m.face_count()):
        var verts := m.face_vertices(f)
        verts.reverse()
        specs.append(_face_spec(m, f, verts))
    return _rebuild_from_faces(m.vertex_position, specs)

## Extrude the given boundary half-edges (twin == -1) outward into a ring of new
## quads. New vertices duplicate the boundary vertices, offset UNIFORMLY by
## `offset` along the opening's plane normal (perpendicular to the rim loop),
## oriented outward (away from the mesh centroid) so the loop moves straight out
## without distorting. Returns a new mesh whose new top edges form the new
## boundary loop. Material/UV of new quads default.
static func extrude_edges(m: HalfEdgeMesh, boundary_hes: PackedInt32Array, offset: float) -> HalfEdgeMesh:
    # Opening normal via Newell summed over the boundary edges (order-independent
    # since every boundary half-edge winds the same way around the hole).
    var loop_normal := Vector3.ZERO
    var bverts := {}
    for h in boundary_hes:
        var a: Vector3 = m.vertex_position[m.he_from_vertex(h)]
        var b: Vector3 = m.vertex_position[m.he_vertex[h]]
        loop_normal.x += (a.y - b.y) * (a.z + b.z)
        loop_normal.y += (a.z - b.z) * (a.x + b.x)
        loop_normal.z += (a.x - b.x) * (a.y + b.y)
        bverts[m.he_from_vertex(h)] = true
        bverts[m.he_vertex[h]] = true
    if loop_normal.length() < 0.00001:
        loop_normal = Vector3.UP
    else:
        loop_normal = loop_normal.normalized()

    # Orient the offset away from the mesh centroid (outward through the opening).
    var mesh_c := Vector3.ZERO
    for p in m.vertex_position:
        mesh_c += p
    mesh_c /= m.vertex_count()
    var rim_c := Vector3.ZERO
    for v in bverts:
        rim_c += m.vertex_position[v]
    rim_c /= bverts.size()
    if loop_normal.dot(rim_c - mesh_c) < 0.0:
        loop_normal = -loop_normal

    var positions: Array[Vector3] = m.vertex_position.duplicate()
    var new_of := {}
    for v in bverts:
        new_of[v] = positions.size()
        positions.append((positions[v] as Vector3) + loop_normal * offset)

    var specs: Array = []
    for f in range(m.face_count()):
        specs.append(_face_spec(m, f, m.face_vertices(f)))
    for h in boundary_hes:
        var v0: int = m.he_from_vertex(h)
        var v1: int = m.he_vertex[h]
        # [v1, v0, v0', v1'] is manifold-consistent: its v1->v0 edge pairs the
        # boundary edge v0->v1, so the new quad orients with the rest of the mesh.
        var quad: Array[int] = [v1, v0, new_of[v0], new_of[v1]]
        specs.append({
            "verts": quad,
            "material_slot": 0,
            "uv_scale": Vector2.ONE,
            "uv_offset": Vector2.ZERO,
            "uv_rotation": 0.0,
        })
    return _rebuild_from_faces(positions, specs)

## Dissolve the given interior edges (canonical half-edge ids), merging the
## faces they separated. Faces joined by dissolved edges become one merged face
## (its outer boundary). Boundary edges (twin == -1) are ignored. Returns a new
## mesh; the merged face inherits the material/UV of one of its members.
static func dissolve_edges(m: HalfEdgeMesh, edges: PackedInt32Array) -> HalfEdgeMesh:
    var parent := {}
    for f in range(m.face_count()):
        parent[f] = f
    for e in edges:
        var t := m.he_twin[e]
        if t == -1:
            continue
        var fa := m.he_face[e]
        var fb := m.he_face[t]
        if fa != fb:
            _union(parent, fa, fb)

    var groups := {}
    for f in range(m.face_count()):
        var r := _find(parent, f)
        if not groups.has(r):
            groups[r] = []
        groups[r].append(f)

    var specs: Array = []
    for r in groups:
        var faces: Array = groups[r]
        if faces.size() == 1:
            var f: int = faces[0]
            specs.append(_face_spec(m, f, m.face_vertices(f)))
        else:
            var fset := {}
            for f in faces:
                fset[f] = true
            var merged: Array[int] = _component_boundary(m, fset)
            var f0: int = faces[0]
            specs.append(_face_spec(m, f0, merged))
    # Drop now-redundant collinear valence-2 vertices (e.g. cut midpoints left
    # behind when the cut's dividing edge is dissolved).
    return _simplify_collinear(_rebuild_from_faces(m.vertex_position, specs))

## The distinct neighbour vertices of `v` (the other ends of its edges).
## Next boundary half-edge after `h` (twin == -1): fan around its to-vertex.
static func _next_boundary_he(m: HalfEdgeMesh, h: int) -> int:
    var e := m.he_next[h]
    var guard := 0
    while m.he_twin[e] != -1:
        e = m.he_next[m.he_twin[e]]
        guard += 1
        if guard > m.half_edge_count():
            return -1
    return e

## Separate the selected boundary half-edges into ordered vertex loops.
static func _boundary_loops(m: HalfEdgeMesh, selected: PackedInt32Array) -> Array:
    var visited := {}
    var loops: Array = []
    for h0 in selected:
        if visited.has(h0) or m.he_twin[h0] != -1:
            continue
        var verts: Array[int] = []
        var h := h0
        var guard := 0
        while true:
            visited[h] = true
            verts.append(m.he_from_vertex(h))
            h = _next_boundary_he(m, h)
            guard += 1
            if h == h0 or h == -1 or guard > m.half_edge_count():
                break
        if verts.size() >= 3:
            loops.append(verts)
    return loops

## Reorder/flip `l2` (vertex ids) to best match `l1` by minimising total pairing
## distance over all rotations and both directions. Returns the aligned list.
static func _align_loop(m: HalfEdgeMesh, l1: Array, l2: Array) -> Array:
    var n := l1.size()
    var best: Array = l2
    var best_cost := INF
    for rev in [false, true]:
        var base: Array = l2.duplicate()
        if rev:
            base.reverse()
        for off in range(n):
            var cost := 0.0
            for i in range(n):
                var a: Vector3 = m.vertex_position[l1[i]]
                var b: Vector3 = m.vertex_position[base[(i + off) % n]]
                cost += a.distance_squared_to(b)
            if cost < best_cost:
                best_cost = cost
                var rotated: Array = []
                for i in range(n):
                    rotated.append(base[(i + off) % n])
                best = rotated
    return best

## Bridge two boundary edges into one face spanning them, reusing the existing
## vertices so the new face's matching sides pair with the selected edges (no
## doubled/floating edges). Both must be boundary (twin == -1). If the edges
## share a vertex the face collapses to a triangle.
static func bridge_two_edges(m: HalfEdgeMesh, e1: int, e2: int) -> HalfEdgeMesh:
    var specs: Array = []
    for f in range(m.face_count()):
        specs.append(_face_spec(m, f, m.face_vertices(f)))
    if m.he_twin[e1] != -1 or m.he_twin[e2] != -1:
        return _rebuild_from_faces(m.vertex_position, specs)   # not open: would be non-manifold
    var a0 := m.he_from_vertex(e1)
    var a1 := m.he_vertex[e1]
    var b0 := m.he_from_vertex(e2)
    var b1 := m.he_vertex[e2]
    # Winds to pair each edge's reverse (a1->a0 pairs e1, b1->b0 pairs e2).
    var raw: Array[int] = [a1, a0, b1, b0]
    var verts: Array[int] = []
    for v in raw:
        if verts.is_empty() or verts[verts.size() - 1] != v:
            verts.append(v)
    if verts.size() > 1 and verts[0] == verts[verts.size() - 1]:
        verts.remove_at(verts.size() - 1)
    if verts.size() < 3:
        return _rebuild_from_faces(m.vertex_position, specs)   # degenerate
    specs.append({
        "verts": verts,
        "material_slot": 0,
        "uv_scale": Vector2.ONE,
        "uv_offset": Vector2.ZERO,
        "uv_rotation": 0.0,
    })
    return _rebuild_from_faces(m.vertex_position, specs)

## Bridge two equal-length boundary loops among the selected boundary edges with
## a ring of quads. No-op unless exactly two equal-length loops are found.
static func bridge(m: HalfEdgeMesh, selected: PackedInt32Array) -> HalfEdgeMesh:
    var loops := _boundary_loops(m, selected)
    var specs: Array = []
    for f in range(m.face_count()):
        specs.append(_face_spec(m, f, m.face_vertices(f)))
    if loops.size() != 2 or loops[0].size() != loops[1].size():
        return _rebuild_from_faces(m.vertex_position, specs)
    var l1: Array = loops[0]
    var l2: Array = _align_loop(m, l1, loops[1])
    var n := l1.size()
    for i in range(n):
        var a0: int = l1[i]
        var a1: int = l1[(i + 1) % n]
        var b0: int = l2[i]
        var b1: int = l2[(i + 1) % n]
        var quad: Array[int] = [a1, a0, b0, b1]
        specs.append({
            "verts": quad,
            "material_slot": 0,
            "uv_scale": Vector2.ONE,
            "uv_offset": Vector2.ZERO,
            "uv_rotation": 0.0,
        })
    return _rebuild_from_faces(m.vertex_position, specs)

## Unit in-plane direction perpendicular to edge a->b within face F, pointing
## toward F's interior (used to offset a beveled edge inward).
static func _inward_perp(m: HalfEdgeMesh, f: int, a: int, b: int) -> Vector3:
    var edir := (m.vertex_position[b] - m.vertex_position[a]).normalized()
    var perp := m.face_normal[f].cross(edir)
    if perp.length() < 0.00001:
        return Vector3.ZERO
    perp = perp.normalized()
    var c := Vector3.ZERO
    var vs := m.face_vertices(f)
    for v in vs:
        c += m.vertex_position[v]
    c /= vs.size()
    if perp.dot(c - m.vertex_position[a]) < 0.0:
        perp = -perp
    return perp

## Miter point for a corner whose two edges (p->v and v->w) are BOTH beveled:
## the intersection, in face `f`'s plane, of the two edges offset inward by
## `dist`. So the chamfers meet at one vertex instead of two + a cap.
static func _miter_point(m: HalfEdgeMesh, f: int, p: int, v: int, w: int, dist: float) -> Vector3:
    var pv := m.vertex_position[v]
    var n := m.face_normal[f]
    var p_in := pv + _inward_perp(m, f, p, v) * dist
    var p_out := pv + _inward_perp(m, f, v, w) * dist
    var d1 := (pv - m.vertex_position[p]).normalized()
    var d2 := (m.vertex_position[w] - pv).normalized()
    var denom := d1.cross(d2).dot(n)
    if absf(denom) < 0.00001:
        return p_out   # parallel edges: fall back to a perpendicular offset
    var s := (p_out - p_in).cross(d2).dot(n) / denom
    return p_in + d1 * s

## Reuse-or-create a vertex at position `p` (welds coincident offsets so corners
## on box-like geometry merge). `fresh` maps a quantised position to its id.
static func _fresh_vertex(positions: Array, fresh: Dictionary, p: Vector3) -> int:
    var key := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
    if fresh.has(key):
        return int(fresh[key])
    var id := positions.size()
    positions.append(p)
    fresh[key] = id
    return id

## Fill every boundary loop whose vertices are ALL new (id >= orig_count) with a
## cap face — the holes a bevel leaves where >=2 chamfers meet at a corner.
static func _cap_fresh_boundaries(m: HalfEdgeMesh, orig_count: int) -> HalfEdgeMesh:
    var specs: Array = []
    for f in range(m.face_count()):
        specs.append(_face_spec(m, f, m.face_vertices(f)))
    var visited := {}
    for h in range(m.half_edge_count()):
        if m.he_twin[h] != -1 or visited.has(h):
            continue
        var verts: Array[int] = []
        var all_fresh := true
        var cur := h
        var guard := 0
        while true:
            visited[cur] = true
            var vv := m.he_from_vertex(cur)
            verts.append(vv)
            if vv < orig_count:
                all_fresh = false
            cur = _next_boundary_he(m, cur)
            guard += 1
            if cur == h or cur == -1 or guard > m.half_edge_count():
                break
        if all_fresh and verts.size() >= 3:
            verts.reverse()   # cap winds opposite the hole boundary so edges pair
            specs.append({
                "verts": verts,
                "material_slot": 0,
                "uv_scale": Vector2.ONE,
                "uv_offset": Vector2.ZERO,
                "uv_rotation": 0.0,
            })
    return _rebuild_from_faces(m.vertex_position, specs)

## Chamfer the selected interior edges by `dist`: each edge is offset inward into
## its two faces, the gap is filled with a flat quad, and where chamfers meet at a
## corner the leftover hole is capped. Coincident offsets are welded by position,
## so box-like geometry (orthogonal corners) merges cleanly; anything that doesn't
## resolve to a valid mesh returns the original unchanged (never destructive).
static func bevel_edges(m: HalfEdgeMesh, edges: PackedInt32Array, dist: float) -> HalfEdgeMesh:
    var bev := {}            # half-edge id -> true (both halves of each beveled edge)
    var vcount := {}         # vertex -> count of incident beveled edges
    for e in edges:
        if e < 0 or e >= m.half_edge_count() or m.he_twin[e] == -1:
            continue         # interior edges only
        bev[e] = true
        bev[m.he_twin[e]] = true
        for v in [m.he_from_vertex(e), m.he_vertex[e]]:
            vcount[v] = int(vcount.get(v, 0)) + 1
    if bev.is_empty():
        return m

    var orig_count := m.vertex_count()
    var positions: Array[Vector3] = m.vertex_position.duplicate()
    var fresh := {}
    var invert := {}         # half-edge -> offset id of its END vertex on its side
    var outvert := {}        # half-edge -> offset id of its START vertex on its side
    var specs: Array = []
    for f in range(m.face_count()):
        var hes := m.face_half_edges(f)
        var n := hes.size()
        var loop: Array[int] = []
        for i in range(n):
            var h: int = hes[i]
            var hp: int = hes[(i - 1 + n) % n]
            var v: int = m.he_from_vertex(h)
            var p: int = m.he_from_vertex(hp)   # hp: p -> v
            var w: int = m.he_vertex[h]          # h:  v -> w
            var inv: int
            var outv: int
            if bev.has(hp) and bev.has(h):
                # Both edges of this corner are beveled: miter to one vertex.
                inv = _fresh_vertex(positions, fresh, _miter_point(m, f, p, v, w, dist))
                outv = inv
            else:
                if bev.has(hp):
                    inv = _fresh_vertex(positions, fresh,
                        m.vertex_position[v] + _inward_perp(m, f, p, v) * dist)
                elif vcount.has(v):
                    inv = _fresh_vertex(positions, fresh, m.vertex_position[v]
                        + (m.vertex_position[p] - m.vertex_position[v]).normalized() * dist)
                else:
                    inv = v
                if bev.has(h):
                    outv = _fresh_vertex(positions, fresh,
                        m.vertex_position[v] + _inward_perp(m, f, v, w) * dist)
                elif vcount.has(v):
                    outv = _fresh_vertex(positions, fresh, m.vertex_position[v]
                        + (m.vertex_position[w] - m.vertex_position[v]).normalized() * dist)
                else:
                    outv = v
            invert[hp] = inv
            outvert[h] = outv
            if inv == outv:
                loop.append(inv)
            else:
                loop.append(inv)
                loop.append(outv)
        specs.append(_face_spec(m, f, loop))

    for e in edges:
        if e < 0 or e >= m.half_edge_count() or m.he_twin[e] == -1:
            continue
        var t := m.he_twin[e]
        var quad: Array[int] = [int(invert[e]), int(outvert[e]), int(invert[t]), int(outvert[t])]
        specs.append({
            "verts": quad,
            "material_slot": 0,
            "uv_scale": Vector2.ONE,
            "uv_offset": Vector2.ZERO,
            "uv_rotation": 0.0,
        })

    var m1 := _rebuild_from_faces(positions, specs)
    var capped := _cap_fresh_boundaries(m1, orig_count)
    if SmeshMeshValidator.validate(capped).size() > 0:
        return m
    return _compact_unused(capped)

## True if any vertex id appears more than once in `loop`.
static func _has_repeat(loop: Array[int]) -> bool:
    var seen := {}
    for v in loop:
        if seen.has(v):
            return true
        seen[v] = true
    return false

## Compact away vertices referenced by no face, remapping the rest.
static func _compact_unused(m: HalfEdgeMesh) -> HalfEdgeMesh:
    var used := {}
    for f in range(m.face_count()):
        for v in m.face_vertices(f):
            used[v] = true
    if used.size() == m.vertex_count():
        return m
    var remap := {}
    var positions: Array[Vector3] = []
    for v in range(m.vertex_position.size()):
        if used.has(v):
            remap[v] = positions.size()
            positions.append(m.vertex_position[v])
    var specs: Array = []
    for f in range(m.face_count()):
        var nv: Array[int] = []
        for v in m.face_vertices(f):
            nv.append(remap[v])
        specs.append(_face_spec(m, f, nv))
    return _rebuild_from_faces(positions, specs)

## Chain a bag of directed edges (each [from, to]) into closed vertex loops.
## Returns [] if the edges fork (a vertex with two outgoing edges), so the caller
## falls through to the validator backstop rather than guessing.
static func _chain_loops(edges: Array) -> Array:
    var next_map := {}
    for e in edges:
        if next_map.has(e[0]):
            return []
        next_map[e[0]] = e[1]
    var visited := {}
    var loops: Array = []
    for e in edges:
        var start: int = e[0]
        if visited.has(start):
            continue
        var loop: Array[int] = []
        var cur: int = start
        var guard := 0
        while next_map.has(cur) and not visited.has(cur):
            visited[cur] = true
            loop.append(cur)
            cur = next_map[cur]
            guard += 1
            if guard > edges.size() + 1:
                break
        if cur == start and loop.size() >= 3:
            loops.append(loop)
    return loops

## Dissolve `vertices` by TRUNCATION: each face drops the dissolved vertices from
## its loop (quad corner -> triangle), collapsing entirely if fewer than 3 remain.
## The gap each removal leaves is capped with one new face (so a cube corner is
## sliced off into 3 triangles + a cap, not folded into one non-planar n-gon). If
## the result fails validation the original mesh is returned unchanged (a dissolve
## can never emit an invalid mesh). Removed vertices are compacted away.
static func dissolve_vertices(m: HalfEdgeMesh, vertices: PackedInt32Array) -> HalfEdgeMesh:
    var dset := {}
    for v in vertices:
        dset[v] = true
    var touched := false
    for f in range(m.face_count()):
        for v in m.face_vertices(f):
            if dset.has(v):
                touched = true
                break
        if touched:
            break
    if not touched:
        return m

    var specs: Array = []
    var shortcuts: Array = []
    for f in range(m.face_count()):
        var loop := m.face_vertices(f)
        var kept: Array[int] = []
        for v in loop:
            if not dset.has(v):
                kept.append(v)
        if kept.size() >= 3:
            specs.append(_face_spec(m, f, kept))
        # Record the edge that closes each run of removed vertices: these chain
        # into the rim of the hole left behind, which we then cap.
        var n := loop.size()
        for i in range(n):
            if dset.has(loop[i]):
                continue
            var j := (i + 1) % n
            var skipped := false
            var guard := 0
            while dset.has(loop[j]):
                skipped = true
                j = (j + 1) % n
                guard += 1
                if guard > n:
                    break
            if skipped and loop[j] != loop[i]:
                shortcuts.append([loop[i], loop[j]])

    for link in _chain_loops(shortcuts):
        var cap: Array[int] = link.duplicate()
        cap.reverse()   # reverse the rim winding so the cap pairs the truncated edges
        if cap.size() >= 3 and not _has_repeat(cap):
            specs.append({
                "verts": cap,
                "material_slot": 0,
                "uv_scale": Vector2.ONE,
                "uv_offset": Vector2.ZERO,
                "uv_rotation": 0.0,
            })

    var result := _rebuild_from_faces(m.vertex_position, specs)
    if SmeshMeshValidator.validate(result).size() > 0:
        return m   # safety net: never emit an invalid mesh
    return _compact_unused(result)

static func _vertex_neighbors(m: HalfEdgeMesh, v: int) -> Array:
    var ns := []
    for h in range(m.half_edge_count()):
        if m.he_vertex[h] == v:
            var nb := m.he_from_vertex(h)
            if not ns.has(nb):
                ns.append(nb)
    return ns

## Remove valence-2 vertices whose two edges are collinear (a redundant point on
## a straight edge), merging those edges, and compact the vertex array. Real
## corners (valence-2 but bent) are kept.
static func _simplify_collinear(m: HalfEdgeMesh) -> HalfEdgeMesh:
    var remove := {}
    for v in range(m.vertex_count()):
        var ns := _vertex_neighbors(m, v)
        if ns.size() == 2:
            var a: Vector3 = m.vertex_position[ns[0]]
            var b: Vector3 = m.vertex_position[ns[1]]
            var p: Vector3 = m.vertex_position[v]
            if (p - a).cross(b - p).length() < 0.0001:
                remove[v] = true
    if remove.is_empty():
        return m

    # Build face loops without the removed vertices.
    var raw: Array = []
    for f in range(m.face_count()):
        var loop := m.face_vertices(f)
        var newloop: Array[int] = []
        for v in loop:
            if not remove.has(v):
                newloop.append(v)
        if newloop.size() >= 3:
            raw.append({"f": f, "verts": newloop})

    # Compact: keep only vertices still used, remap indices.
    var used := {}
    for s in raw:
        for v in s.verts:
            used[v] = true
    var remap := {}
    var positions: Array[Vector3] = []
    for v in range(m.vertex_position.size()):
        if used.has(v):
            remap[v] = positions.size()
            positions.append(m.vertex_position[v])

    var specs: Array = []
    for s in raw:
        var nv: Array[int] = []
        for v in s.verts:
            nv.append(remap[v])
        specs.append(_face_spec(m, s.f, nv))
    return _rebuild_from_faces(positions, specs)

static func _find(parent: Dictionary, x: int) -> int:
    var root: int = x
    while parent[root] != root:
        root = parent[root]
    var cur: int = x
    while parent[cur] != root:
        var nxt: int = parent[cur]
        parent[cur] = root
        cur = nxt
    return root

static func _union(parent: Dictionary, a: int, b: int) -> void:
    var ra := _find(parent, a)
    var rb := _find(parent, b)
    if ra != rb:
        parent[ra] = rb

## A half-edge of the component is on the merged boundary if its twin is outside
## the component (or doesn't exist).
static func _is_comp_boundary(m: HalfEdgeMesh, fset: Dictionary, h: int) -> bool:
    var t := m.he_twin[h]
    return t == -1 or not fset.has(m.he_face[t])

## Next merged-boundary half-edge after `h`: fan around h's to-vertex through
## edges internal to the component until the next boundary half-edge.
static func _next_comp_boundary(m: HalfEdgeMesh, fset: Dictionary, h: int) -> int:
    var e := m.he_next[h]
    var guard := 0
    while not _is_comp_boundary(m, fset, e):
        e = m.he_next[m.he_twin[e]]
        guard += 1
        if guard > m.half_edge_count():
            return -1
    return e

## The ordered vertex loop of a component's outer boundary (the merged face).
static func _component_boundary(m: HalfEdgeMesh, fset: Dictionary) -> Array[int]:
    var start := -1
    for h in range(m.half_edge_count()):
        if fset.has(m.he_face[h]) and _is_comp_boundary(m, fset, h):
            start = h
            break
    var verts: Array[int] = []
    if start == -1:
        return verts
    var h := start
    var guard := 0
    while true:
        verts.append(m.he_from_vertex(h))
        h = _next_comp_boundary(m, fset, h)
        guard += 1
        if h == start or h == -1 or guard > m.half_edge_count():
            break
    return verts
