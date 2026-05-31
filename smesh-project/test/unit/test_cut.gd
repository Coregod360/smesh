extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")
const SmeshCut = preload("res://addons/smesh/runtime/mesh/cut.gd")

func test_split_edge_adds_vertex_and_keeps_valid():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var he := m.face_half_edges(0)[0]
    var v0 := m.he_from_vertex(he)
    var v1 := m.he_vertex[he]
    var mid := SmeshCut.split_edge(m, he, 0.5)
    assert_eq(m.vertex_count(), 9, "one new vertex")
    assert_eq(m.half_edge_count(), 26, "two new half-edges")
    assert_eq(m.face_count(), 6, "no new faces")
    assert_almost_eq(m.vertex_position[mid],
        m.vertex_position[v0].lerp(m.vertex_position[v1], 0.5), Vector3(0.001, 0.001, 0.001))
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "stays closed")

func test_split_edge_both_adjacent_faces_gain_a_corner():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var he := m.face_half_edges(0)[0]
    var f := m.he_face[he]
    var g := m.he_face[m.he_twin[he]]
    var df := m.face_half_edges(f).size()
    var dg := m.face_half_edges(g).size()
    SmeshCut.split_edge(m, he, 0.5)
    assert_eq(m.face_half_edges(f).size(), df + 1)
    assert_eq(m.face_half_edges(g).size(), dg + 1)

func test_split_face_diagonal_makes_two_faces():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var verts := m.face_vertices(0)
    SmeshCut.split_face(m, 0, verts[0], verts[2])
    assert_eq(m.face_count(), 7, "one new face")
    assert_eq(m.half_edge_count(), 26, "two new half-edges")
    assert_eq(m.vertex_count(), 8, "no new vertices")
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "stays closed")

func test_split_face_both_halves_are_triangles():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var verts := m.face_vertices(0)
    var new_face := SmeshCut.split_face(m, 0, verts[0], verts[2])
    assert_eq(m.face_half_edges(0).size(), 3)
    assert_eq(m.face_half_edges(new_face).size(), 3)

func test_split_face_inherits_material_and_uv():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    m.face_material_slot[0] = 2
    m.face_uv_scale[0] = Vector2(3, 3)
    var verts := m.face_vertices(0)
    var nf := SmeshCut.split_face(m, 0, verts[0], verts[2])
    assert_eq(m.face_material_slot[nf], 2)
    assert_almost_eq(m.face_uv_scale[nf], Vector2(3, 3), Vector2(0.001, 0.001))

func test_cut_face_splits_quad_via_edge_midpoints():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var loop := m.face_half_edges(0)
    SmeshCut.cut_face(m, 0, loop[0], loop[2])
    assert_eq(m.vertex_count(), 10)
    assert_eq(m.face_count(), 7)
    assert_eq(m.half_edge_count(), 30)
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "cut block stays closed")

func test_cut_face_all_faces_have_outward_normals():
    # The new half must get a correct normal (not the alloc_face UP placeholder),
    # else its planar UV projects onto the wrong plane and the texture stretches.
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    # Cut a +X face (normal +X, not UP) so a wrong UP normal would be detectable.
    var px := -1
    for f in range(m.face_count()):
        if m.face_normal[f].dot(Vector3(1, 0, 0)) > 0.99:
            px = f
    var loop := m.face_half_edges(px)
    SmeshCut.cut_face(m, px, loop[0], loop[2])
    var center := Vector3.ZERO
    for p in m.vertex_position:
        center += p
    center /= m.vertex_count()
    for f in range(m.face_count()):
        var c := Vector3.ZERO
        var vs := m.face_vertices(f)
        for v in vs:
            c += m.vertex_position[v]
        c /= vs.size()
        assert_gt((c - center).dot(m.face_normal[f]), 0.0, "face %d normal points inward" % f)

func test_cut_face_new_vertices_are_on_the_edges():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var loop := m.face_half_edges(0)
    var a0 := m.vertex_position[m.he_from_vertex(loop[0])]
    var a1 := m.vertex_position[m.he_vertex[loop[0]]]
    var expected_mid := a0.lerp(a1, 0.5)
    SmeshCut.cut_face(m, 0, loop[0], loop[2])
    var found := false
    for i in range(m.vertex_count()):
        if m.vertex_position[i].distance_to(expected_mid) < 0.001:
            found = true
    assert_true(found, "a new vertex sits at the midpoint of edge 0")

func _face_with_normal(m: HalfEdgeMesh, target: Vector3) -> int:
    var best := -1
    var best_d := -2.0
    for f in range(m.face_count()):
        var d := m.face_normal[f].dot(target)
        if d > best_d:
            best_d = d
            best = f
    return best

func _centroid(m: HalfEdgeMesh, f: int) -> Vector3:
    var c := Vector3.ZERO
    var vs := m.face_vertices(f)
    for v in vs:
        c += m.vertex_position[v]
    return c / vs.size()

func test_slice_face_splits_quad_into_two():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var top := _face_with_normal(m, Vector3(0, 1, 0))
    var nf := SmeshCut.slice_face(m, top, _centroid(m, top), Vector3(1, 0, 0))
    assert_ne(nf, -1, "the plane cut the top face")
    assert_eq(m.face_count(), 7, "top quad split into two")
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))

func test_consecutive_aligned_cuts_share_one_vertex():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var top := _face_with_normal(m, Vector3(0, 1, 0))
    SmeshCut.slice_face(m, top, _centroid(m, top), Vector3(1, 0, 0))  # splits 2 edges -> +2 verts
    var vc1 := m.vertex_count()
    assert_eq(Validator.validate(m).size(), 0)
    # A vertical side face now carries one of those midpoints (5-sided).
    var side := -1
    for f in range(m.face_count()):
        if absf(m.face_normal[f].y) < 0.5 and m.face_vertices(f).size() == 5:
            side = f
            break
    assert_gt(side, -1, "a side face inherited the cut's midpoint")
    var nf := SmeshCut.slice_face(m, side, _centroid(m, side), Vector3(1, 0, 0))
    assert_ne(nf, -1)
    assert_eq(m.vertex_count() - vc1, 1, "second cut REUSES the shared vertex (only 1 new)")
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
