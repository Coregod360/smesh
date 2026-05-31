@tool
class_name SmeshExtrude
extends RefCounted

## Extrude `face` along its normal by `offset`, building side walls. Reuses the
## face's half-edges as the new top ring so nothing is orphaned (no free-list
## needed). Returns the (reused) face id. Requires face normals computed.
static func extrude_face(m: HalfEdgeMesh, face: int, offset: float) -> int:
    var loop := m.face_half_edges(face)
    var n := loop.size()

    var from_v: Array[int] = []
    var to_v: Array[int] = []
    var old_twin: Array[int] = []
    for i in range(n):
        from_v.append(m.he_from_vertex(loop[i]))
        to_v.append(m.he_vertex[loop[i]])
        old_twin.append(m.he_twin[loop[i]])

    var normal := m.face_normal[face]

    # 1. Duplicate the ring, offset along the normal.
    var nv: Array[int] = []
    for i in range(n):
        nv.append(m.add_vertex(m.vertex_position[from_v[i]] + normal * offset))

    # 2. Re-point the face's own half-edges to the new top ring (reuse them).
    for i in range(n):
        m.he_vertex[loop[i]] = nv[(i + 1) % n]
        m.vertex_out_he[nv[i]] = loop[i]
    # face_he[face] and the loop's next-chain are unchanged.

    # 3. Build the wall quads.
    var slot := m.face_material_slot[face]
    var wb: Array[int] = []   # bottom: from_v[i] -> to_v[i]
    var wr: Array[int] = []   # right:  to_v[i]   -> nv[i+1]
    var wt: Array[int] = []   # top:    nv[i+1]   -> nv[i]
    var wl: Array[int] = []   # left:   nv[i]     -> from_v[i]
    for i in range(n):
        var w := m.alloc_face(slot)
        var b := m.alloc_half_edge(to_v[i], w)
        var r := m.alloc_half_edge(nv[(i + 1) % n], w)
        var t := m.alloc_half_edge(nv[i], w)
        var l := m.alloc_half_edge(from_v[i], w)
        m.he_next[b] = r
        m.he_next[r] = t
        m.he_next[t] = l
        m.he_next[l] = b
        m.face_he[w] = b
        m.vertex_out_he[from_v[i]] = b
        wb.append(b); wr.append(r); wt.append(t); wl.append(l)

    # 4. Wire twins.
    for i in range(n):
        # wall bottom takes over the face's old neighbour
        m.he_twin[wb[i]] = old_twin[i]
        if old_twin[i] != -1:
            m.he_twin[old_twin[i]] = wb[i]
        # the reused top edge twins the wall top (opposite directions)
        m.he_twin[loop[i]] = wt[i]
        m.he_twin[wt[i]] = loop[i]
        # wall sides twin the neighbouring wall
        var j := (i + 1) % n
        m.he_twin[wr[i]] = wl[j]
        m.he_twin[wl[j]] = wr[i]

    m.compute_normals()
    return face
