@tool
class_name SmeshCut
extends RefCounted

## Insert a vertex at parameter `t` along half-edge `he` (and its twin), so both
## adjacent faces gain a corner. Returns the new vertex id. Requires `he` to be
## interior (has a twin). Topology only changes locally; no new faces.
static func split_edge(m: HalfEdgeMesh, he: int, t: float) -> int:
    var v0 := m.he_from_vertex(he)
    var v1 := m.he_vertex[he]
    var twin := m.he_twin[he]
    var mid := m.add_vertex(m.vertex_position[v0].lerp(m.vertex_position[v1], t))

    # Split `he` in its face F:  he: v0->mid ;  he2: mid->v1
    var f := m.he_face[he]
    var he2 := m.alloc_half_edge(v1, f)
    m.he_vertex[he] = mid
    m.he_next[he2] = m.he_next[he]
    m.he_next[he] = he2

    # Split `twin` in its face G:  twin: v1->mid ;  tw2: mid->v0
    var g := m.he_face[twin]
    var tw2 := m.alloc_half_edge(v0, g)
    m.he_vertex[twin] = mid
    m.he_next[tw2] = m.he_next[twin]
    m.he_next[twin] = tw2

    # Re-pair twins across the two new sub-edges.
    m.he_twin[he] = tw2
    m.he_twin[tw2] = he
    m.he_twin[he2] = twin
    m.he_twin[twin] = he2

    m.vertex_out_he[mid] = he2
    return mid

## Split `face` by inserting an edge between two of its (non-adjacent) vertices
## `v_a` and `v_b`. Returns the new face id. The new face inherits the original
## material slot and UV transform.
static func split_face(m: HalfEdgeMesh, face: int, v_a: int, v_b: int) -> int:
    var ha := -1
    var hb := -1
    for h in m.face_half_edges(face):
        if m.he_vertex[h] == v_a:
            ha = h
        if m.he_vertex[h] == v_b:
            hb = h

    var new_face := m.alloc_face(m.face_material_slot[face])
    m.face_uv_scale[new_face] = m.face_uv_scale[face]
    m.face_uv_offset[new_face] = m.face_uv_offset[face]
    m.face_uv_rotation[new_face] = m.face_uv_rotation[face]

    var e_fwd := m.alloc_half_edge(v_b, face)        # v_a -> v_b, stays in `face`
    var e_back := m.alloc_half_edge(v_a, new_face)   # v_b -> v_a, in new_face
    m.he_twin[e_fwd] = e_back
    m.he_twin[e_back] = e_fwd

    var after_ha := m.he_next[ha]
    var after_hb := m.he_next[hb]

    # new_face loop: after_ha .. hb, then e_back -> after_ha
    m.he_next[hb] = e_back
    m.he_next[e_back] = after_ha
    var h := after_ha
    while true:
        m.he_face[h] = new_face
        if h == hb:
            break
        h = m.he_next[h]
    m.face_he[new_face] = e_back

    # `face` loop: after_hb .. ha, then e_fwd -> after_hb
    m.he_next[ha] = e_fwd
    m.he_next[e_fwd] = after_hb
    m.face_he[face] = e_fwd

    m.vertex_out_he[v_a] = e_fwd
    m.vertex_out_he[v_b] = e_back
    return new_face

## Cut `face` by splitting half-edges `he_a` and `he_b` (both bordering `face`)
## at their midpoints and connecting the two new vertices. `he_a`/`he_b` should
## be non-adjacent edges of the face. Returns the new face id.
static func cut_face(m: HalfEdgeMesh, face: int, he_a: int, he_b: int) -> int:
    var mid_a := split_edge(m, he_a, 0.5)
    var mid_b := split_edge(m, he_b, 0.5)
    var new_face := split_face(m, face, mid_a, mid_b)
    m.compute_normals()   # new face had a placeholder normal from alloc_face
    return new_face

## Slice `face` along the plane (point `p`, normal `pn`): connect the two points
## where the plane crosses the face boundary. A boundary vertex already ON the
## plane is REUSED (so a cut lines up and merges with an earlier cut's vertex);
## a straddling interior edge is split at the crossing. Returns the new face id,
## or -1 if the plane doesn't cleanly cross the boundary at two points (or a
## straddling edge is on the mesh boundary and can't be split).
static func slice_face(m: HalfEdgeMesh, face: int, p: Vector3, pn: Vector3) -> int:
    const EPS := 0.0001
    var descs: Array = []   # {"v": int} reuse, or {"he": int, "t": float} split
    for h in m.face_half_edges(face):
        var a := m.he_from_vertex(h)
        var b := m.he_vertex[h]
        var sa := (m.vertex_position[a] - p).dot(pn)
        var sb := (m.vertex_position[b] - p).dot(pn)
        if absf(sa) < EPS:
            descs.append({"v": a})
        elif sa * sb < 0.0 and absf(sb) >= EPS:
            if m.he_twin[h] == -1:
                return -1   # would need to split a boundary edge
            descs.append({"he": h, "t": sa / (sa - sb)})
    if descs.size() != 2:
        return -1
    var verts: Array[int] = []
    for d in descs:
        if d.has("v"):
            verts.append(int(d["v"]))
        else:
            verts.append(split_edge(m, int(d["he"]), float(d["t"])))
    if verts[0] == verts[1]:
        return -1
    var new_face := split_face(m, face, verts[0], verts[1])
    m.compute_normals()
    return new_face
