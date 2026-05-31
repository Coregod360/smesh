extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")
const SmeshFaceOps = preload("res://addons/smesh/runtime/mesh/face_ops.gd")
const SmeshCut = preload("res://addons/smesh/runtime/mesh/cut.gd")

func _boundary_count(m: HalfEdgeMesh) -> int:
    var n := 0
    for h in range(m.half_edge_count()):
        if m.he_twin[h] == -1:
            n += 1
    return n

func test_delete_one_face_leaves_a_hole():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var result := SmeshFaceOps.delete_faces(m, PackedInt32Array([0]))
    assert_eq(result.face_count(), 5, "6 - 1")
    assert_eq(result.half_edge_count(), 20, "5 quads * 4")
    assert_eq(_boundary_count(result), 4, "the hole's 4 border edges are boundary")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))

func test_delete_preserves_other_faces_material_and_uv():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    m.face_material_slot[1] = 3
    m.face_uv_scale[1] = Vector2(2, 5)
    var result := SmeshFaceOps.delete_faces(m, PackedInt32Array([0]))
    assert_eq(result.face_material_slot[0], 3)
    assert_almost_eq(result.face_uv_scale[0], Vector2(2, 5), Vector2(0.001, 0.001))

func test_delete_keeps_interior_edges_paired():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var result := SmeshFaceOps.delete_faces(m, PackedInt32Array([0]))
    for h in range(result.half_edge_count()):
        var t := result.he_twin[h]
        if t != -1:
            assert_eq(result.he_twin[t], h, "twin symmetry at %d" % h)

func _mesh_center(m: HalfEdgeMesh) -> Vector3:
    var s := Vector3.ZERO
    for p in m.vertex_position:
        s += p
    return s / m.vertex_count()

func _face_centroid(m: HalfEdgeMesh, f: int) -> Vector3:
    var s := Vector3.ZERO
    var vs := m.face_vertices(f)
    for v in vs:
        s += m.vertex_position[v]
    return s / vs.size()

func test_invert_keeps_topology_but_flips_normals_inward():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var result := SmeshFaceOps.invert_normals(m)
    assert_eq(result.vertex_count(), 8)
    assert_eq(result.face_count(), 6)
    assert_eq(result.half_edge_count(), 24)
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    var center := _mesh_center(result)
    for f in range(result.face_count()):
        var c := _face_centroid(result, f)
        assert_lt((c - center).dot(result.face_normal[f]), 0.0,
            "face %d normal points outward (should be inward)" % f)

func test_invert_stays_closed():
    var m := Primitives.build_block(Vector3(1, 1, 1))
    m.compute_normals()
    var result := SmeshFaceOps.invert_normals(m)
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "inverted box is still closed")

func test_invert_preserves_material_and_uv():
    var m := Primitives.build_block(Vector3(1, 1, 1))
    m.compute_normals()
    m.face_material_slot[0] = 4
    m.face_uv_scale[0] = Vector2(3, 1)
    var result := SmeshFaceOps.invert_normals(m)
    assert_eq(result.face_material_slot[0], 4)
    assert_almost_eq(result.face_uv_scale[0], Vector2(3, 1), Vector2(0.001, 0.001))

func _boundary_hes(m: HalfEdgeMesh) -> PackedInt32Array:
    var out := PackedInt32Array()
    for h in range(m.half_edge_count()):
        if m.he_twin[h] == -1:
            out.append(h)
    return out

func test_extrude_edges_builds_a_ring_of_quads():
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var holed := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))
    var bhes := _boundary_hes(holed)
    assert_eq(bhes.size(), 4)
    var result := SmeshFaceOps.extrude_edges(holed, bhes, 0.5)
    assert_eq(result.vertex_count(), 12, "8 + 4 new rim verts")
    assert_eq(result.face_count(), 9, "5 + 4 new quads")
    assert_eq(result.half_edge_count(), 36, "9 quads * 4")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))

func test_extrude_edges_preserves_boundary_count():
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var holed := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))
    var result := SmeshFaceOps.extrude_edges(holed, _boundary_hes(holed), 0.5)
    assert_eq(_boundary_hes(result).size(), 4, "the new rim is a 4-edge boundary loop")

func test_extrude_edges_offsets_uniformly():
    # Extruding a planar opening must push every new vertex the SAME direction
    # (perpendicular to the opening), not per-vertex diagonals that distort it.
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var holed := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))
    var result := SmeshFaceOps.extrude_edges(holed, _boundary_hes(holed), 0.5)
    var dirs: Array[Vector3] = []
    for i in range(holed.vertex_count(), result.vertex_count()):
        for j in range(holed.vertex_count()):
            var d := result.vertex_position[i] - holed.vertex_position[j]
            if absf(d.length() - 0.5) < 0.001:
                dirs.append(d / 0.5)   # unit displacement direction
                break
    assert_eq(dirs.size(), result.vertex_count() - holed.vertex_count(),
        "each new vert is offset 0.5 from a rim vert")
    for dv in dirs:
        assert_almost_eq(dv, dirs[0], Vector3(0.001, 0.001, 0.001))   # uniform direction

func test_dissolve_one_edge_merges_two_faces():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var e := m.face_half_edges(0)[0]
    var result := SmeshFaceOps.dissolve_edges(m, PackedInt32Array([e]))
    assert_eq(result.face_count(), 5, "6 - 1 (two faces merged into one)")
    assert_eq(result.vertex_count(), 8, "no vertices removed")
    assert_eq(result.half_edge_count(), 22, "24 - 2 (the dissolved edge)")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "still closed")

func test_dissolve_makes_a_hexagon():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var e := m.face_half_edges(0)[0]
    var result := SmeshFaceOps.dissolve_edges(m, PackedInt32Array([e]))
    var sixes := 0
    for f in range(result.face_count()):
        if result.face_half_edges(f).size() == 6:
            sixes += 1
    assert_eq(sixes, 1, "exactly one merged hexagon")

func test_dissolve_two_edges_sharing_a_face_merges_three():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var loop := m.face_half_edges(0)
    var result := SmeshFaceOps.dissolve_edges(m, PackedInt32Array([loop[0], loop[1]]))
    assert_eq(result.face_count(), 4, "6 - 2 (three faces merged into one)")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))

func test_dissolve_ignores_boundary_edges():
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var holed := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))
    var b := -1
    for h in range(holed.half_edge_count()):
        if holed.he_twin[h] == -1:
            b = h
            break
    var result := SmeshFaceOps.dissolve_edges(holed, PackedInt32Array([b]))
    assert_eq(result.face_count(), holed.face_count(), "boundary edge can't be dissolved: no-op")

func test_cut_then_dissolve_removes_redundant_verts():
    # Cut a face (adds 2 midpoint verts + a dividing edge), then dissolve that
    # edge -> the midpoints are redundant and should be removed, returning the
    # mesh to its original clean state.
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var loop := m.face_half_edges(0)
    SmeshCut.cut_face(m, 0, loop[0], loop[2])   # midpoints become verts 8 and 9
    var cut_he := -1
    for h in range(m.half_edge_count()):
        var a := m.he_from_vertex(h)
        var b := m.he_vertex[h]
        if (a == 8 and b == 9) or (a == 9 and b == 8):
            cut_he = h
            break
    assert_gt(cut_he, -1, "found the cut's dividing edge")
    var result := SmeshFaceOps.dissolve_edges(m, PackedInt32Array([cut_he]))
    assert_eq(result.vertex_count(), 8, "the 2 cut midpoints are removed")
    assert_eq(result.face_count(), 6, "back to a plain block's face count")
    assert_eq(result.half_edge_count(), 24)
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))

func _two_caps() -> HalfEdgeMesh:
    var m := HalfEdgeMesh.new()
    var b0 := m.add_vertex(Vector3(0, 0, 0))
    var b1 := m.add_vertex(Vector3(1, 0, 0))
    var b2 := m.add_vertex(Vector3(1, 1, 0))
    var b3 := m.add_vertex(Vector3(0, 1, 0))
    var t0 := m.add_vertex(Vector3(0, 0, 1))
    var t1 := m.add_vertex(Vector3(1, 0, 1))
    var t2 := m.add_vertex(Vector3(1, 1, 1))
    var t3 := m.add_vertex(Vector3(0, 1, 1))
    m.add_face([b0, b3, b2, b1])   # bottom, normal -Z
    m.add_face([t0, t1, t2, t3])   # top, normal +Z
    m.build_twins()
    m.compute_normals()
    return m

func _all_boundary(m: HalfEdgeMesh) -> PackedInt32Array:
    var out := PackedInt32Array()
    for h in range(m.half_edge_count()):
        if m.he_twin[h] == -1:
            out.append(h)
    return out

func test_bridge_two_caps_closes_a_box():
    var m := _two_caps()
    assert_eq(_all_boundary(m).size(), 8, "two open quads -> 8 boundary edges")
    var result := SmeshFaceOps.bridge(m, _all_boundary(m))
    assert_eq(result.face_count(), 6, "2 caps + 4 bridged sides")
    assert_eq(result.vertex_count(), 8)
    assert_eq(result.half_edge_count(), 24)
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "bridged mesh is closed")

func test_bridge_result_faces_point_outward():
    var m := _two_caps()
    var result := SmeshFaceOps.bridge(m, _all_boundary(m))
    result.compute_normals()
    var center := Vector3(0.5, 0.5, 0.5)
    for f in range(result.face_count()):
        var c := Vector3.ZERO
        var vs := result.face_vertices(f)
        for v in vs:
            c += result.vertex_position[v]
        c /= vs.size()
        assert_gt((c - center).dot(result.face_normal[f]), 0.0, "face %d inward" % f)

func test_bridge_needs_two_loops():
    var m := Primitives.build_block(Vector3.ONE)
    m.compute_normals()
    var result := SmeshFaceOps.bridge(m, PackedInt32Array())
    assert_eq(result.face_count(), m.face_count(), "no boundary -> unchanged")

func _shares_vertex(m: HalfEdgeMesh, h1: int, h2: int) -> bool:
    var a := [m.he_from_vertex(h1), m.he_vertex[h1]]
    return a.has(m.he_from_vertex(h2)) or a.has(m.he_vertex[h2])

func test_bridge_two_opposite_edges_caps_a_quad_hole():
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var holed := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))   # 4-edge hole
    var bs := _boundary_hes(holed)
    var e1: int = bs[0]
    var e2 := -1
    for h in bs:
        if h != e1 and not _shares_vertex(holed, e1, h):
            e2 = h
            break
    assert_gt(e2, -1, "found an opposite boundary edge")
    var result := SmeshFaceOps.bridge_two_edges(holed, e1, e2)
    assert_eq(result.face_count(), 6, "one bridging quad caps the hole")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "the quad paired all rim edges -> closed")

func test_bridge_interior_edge_is_noop():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var e := m.face_half_edges(0)[0]   # interior edge
    var result := SmeshFaceOps.bridge_two_edges(m, e, m.face_half_edges(1)[0])
    assert_eq(result.face_count(), m.face_count(), "interior edges -> no-op (would be non-manifold)")

# Square pyramid: apex + 4 base verts, 4 side triangles + base quad (closed).
func _pyramid() -> HalfEdgeMesh:
    var m := HalfEdgeMesh.new()
    var c := m.add_vertex(Vector3(0, 1, 0))
    var r0 := m.add_vertex(Vector3(-1, 0, -1))
    var r1 := m.add_vertex(Vector3(1, 0, -1))
    var r2 := m.add_vertex(Vector3(1, 0, 1))
    var r3 := m.add_vertex(Vector3(-1, 0, 1))
    m.add_face([c, r0, r1])
    m.add_face([c, r1, r2])
    m.add_face([c, r2, r3])
    m.add_face([c, r3, r0])
    m.add_face([r0, r3, r2, r1])
    m.build_twins()
    m.compute_normals()
    return m

func test_dissolve_interior_vertex_merges_fan():
    var m := _pyramid()
    assert_eq(Validator.validate(m).size(), 0, "pyramid is valid to start")
    var result := SmeshFaceOps.dissolve_vertices(m, PackedInt32Array([0]))  # apex
    assert_eq(result.face_count(), 2, "4 side tris merge into one base ring")
    assert_eq(result.vertex_count(), 4, "apex compacted away")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "still closed")

func test_dissolve_cube_corner_truncates():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var result := SmeshFaceOps.dissolve_vertices(m, PackedInt32Array([0]))
    assert_eq(result.vertex_count(), 7, "corner vertex compacted away")
    assert_eq(result.face_count(), 7, "3 quads -> 3 tris + cap tri + 3 untouched")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "truncated corner is still closed")

func test_dissolve_any_cube_vertex_stays_valid():
    for v in range(8):
        var m := Primitives.build_block(Vector3(2, 2, 2))
        m.compute_normals()
        var result := SmeshFaceOps.dissolve_vertices(m, PackedInt32Array([v]))
        assert_eq(Validator.validate(result).size(), 0,
            "dissolving cube vertex %d must stay valid" % v)

func test_dissolve_empty_is_noop():
    var m := Primitives.build_block(Vector3.ONE)
    m.compute_normals()
    var result := SmeshFaceOps.dissolve_vertices(m, PackedInt32Array())
    assert_eq(result.vertex_count(), m.vertex_count())
    assert_eq(result.face_count(), m.face_count())

func test_bevel_one_cube_edge_chamfers():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var e: int = m.face_half_edges(0)[0]   # an interior edge of face 0
    var result := SmeshFaceOps.bevel_edges(m, PackedInt32Array([e]), 0.3)
    assert_eq(result.face_count(), 7, "6 faces + 1 chamfer quad")
    assert_eq(result.vertex_count(), 10, "2 corners split into 4 offsets")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "beveled cube stays closed")

func test_bevel_adjacent_edges_caps_the_corner():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var hes := m.face_half_edges(0)
    # Two edges of face 0 share a corner -> chamfers + one corner cap.
    var result := SmeshFaceOps.bevel_edges(m, PackedInt32Array([hes[0], hes[1]]), 0.3)
    assert_gt(result.face_count(), m.face_count(), "added chamfers + cap")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "still closed")

func test_bevel_face_loop_miters_the_rim():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    # All four edges of the top face: each corner has two beveled edges -> miter.
    var rim := PackedInt32Array(m.face_half_edges(0))
    var result := SmeshFaceOps.bevel_edges(m, rim, 0.3)
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "beveled rim stays closed")
    assert_eq(result.face_count(), 10, "6 faces + 4 chamfers, corners mitered (no caps)")
    assert_eq(result.vertex_count(), 12, "4 top corners each split into 2 (top inset + side)")

func test_bevel_inverted_cube_rim():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    m = SmeshFaceOps.invert_normals(m)
    var rim := PackedInt32Array(m.face_half_edges(0))
    var result := SmeshFaceOps.bevel_edges(m, rim, 0.3)
    assert_gt(result.face_count(), m.face_count(), "actually beveled, not backstopped")
    assert_eq(Validator.validate(result).size(), 0, str(Validator.validate(result)))
    for h in range(result.half_edge_count()):
        assert_ne(result.he_twin[h], -1, "inverted bevel stays closed")

func test_bevel_empty_is_noop():
    var m := Primitives.build_block(Vector3.ONE)
    m.compute_normals()
    var result := SmeshFaceOps.bevel_edges(m, PackedInt32Array(), 0.2)
    assert_eq(result.face_count(), m.face_count())
