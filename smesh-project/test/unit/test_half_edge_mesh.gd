extends GutTest

const HalfEdgeMesh = preload("res://addons/smesh/runtime/mesh/half_edge_mesh.gd")

func _make_single_quad() -> HalfEdgeMesh:
    # A unit quad in the X+ plane, CCW when viewed from +Z.
    var m := HalfEdgeMesh.new()
    var v0 := m.add_vertex(Vector3(0, 0, 0))
    var v1 := m.add_vertex(Vector3(1, 0, 0))
    var v2 := m.add_vertex(Vector3(1, 1, 0))
    var v3 := m.add_vertex(Vector3(0, 1, 0))
    m.add_face([v0, v1, v2, v3])
    m.build_twins()
    return m

func test_add_vertex_returns_sequential_indices():
    var m := HalfEdgeMesh.new()
    assert_eq(m.add_vertex(Vector3.ZERO), 0)
    assert_eq(m.add_vertex(Vector3.ONE), 1)
    assert_eq(m.vertex_count(), 2)

func test_add_face_creates_one_half_edge_per_corner():
    var m := _make_single_quad()
    assert_eq(m.face_count(), 1)
    assert_eq(m.half_edge_count(), 4)

func test_face_half_edges_form_a_cycle():
    var m := _make_single_quad()
    var start := m.face_he[0]
    var h := start
    var walked := 0
    while true:
        h = m.he_next[h]
        walked += 1
        if h == start:
            break
        assert_lt(walked, 10, "next-cycle did not close")
    assert_eq(walked, 4, "quad face cycle length")

func test_single_quad_edges_are_all_boundary():
    var m := _make_single_quad()
    for h in range(m.half_edge_count()):
        assert_eq(m.he_twin[h], -1, "lone quad has no interior twins")

func test_shared_edge_gets_paired_twins():
    # Two quads sharing edge v1->v2 (and its reverse v2->v1).
    var m := HalfEdgeMesh.new()
    var v0 := m.add_vertex(Vector3(0, 0, 0))
    var v1 := m.add_vertex(Vector3(1, 0, 0))
    var v2 := m.add_vertex(Vector3(1, 1, 0))
    var v3 := m.add_vertex(Vector3(0, 1, 0))
    var v4 := m.add_vertex(Vector3(2, 0, 0))
    var v5 := m.add_vertex(Vector3(2, 1, 0))
    m.add_face([v0, v1, v2, v3])
    m.add_face([v1, v4, v5, v2])
    m.build_twins()
    # Exactly two half-edges should now have a twin (the shared edge, both directions).
    var paired := 0
    for h in range(m.half_edge_count()):
        if m.he_twin[h] != -1:
            paired += 1
            assert_eq(m.he_twin[m.he_twin[h]], h, "twin symmetry")
    assert_eq(paired, 2, "only the shared edge is interior")

func test_compute_normals_quad_faces_plus_z():
    var m := _make_single_quad()
    m.compute_normals()
    assert_almost_eq(m.face_normal[0], Vector3(0, 0, 1), Vector3(0.0001, 0.0001, 0.0001))

func test_compute_normals_handles_winding_direction():
    # Reverse winding -> normal flips to -Z.
    var m := HalfEdgeMesh.new()
    var v0 := m.add_vertex(Vector3(0, 0, 0))
    var v1 := m.add_vertex(Vector3(0, 1, 0))
    var v2 := m.add_vertex(Vector3(1, 1, 0))
    var v3 := m.add_vertex(Vector3(1, 0, 0))
    m.add_face([v0, v1, v2, v3])
    m.build_twins()
    m.compute_normals()
    assert_almost_eq(m.face_normal[0], Vector3(0, 0, -1), Vector3(0.0001, 0.0001, 0.0001))
