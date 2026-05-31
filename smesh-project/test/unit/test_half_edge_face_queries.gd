extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")

func test_face_vertices_walks_the_ring():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    var vs := m.face_vertices(0)
    assert_eq(vs.size(), 4, "block face is a quad")
    # No repeats, all valid indices.
    var seen := {}
    for v in vs:
        assert_false(seen.has(v), "vertex repeated in face ring")
        seen[v] = true
        assert_true(v >= 0 and v < m.vertex_count())

func test_face_half_edges_walks_the_ring():
    var m := Primitives.build_block(Vector3(1, 1, 1))
    var hes := m.face_half_edges(0)
    assert_eq(hes.size(), 4)
    for h in hes:
        assert_eq(m.he_face[h], 0, "half-edge belongs to face 0")

func test_face_polygon_positions_match_vertices():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    var vs := m.face_vertices(0)
    var poly := m.face_polygon(0)
    assert_eq(poly.size(), vs.size())
    for i in range(vs.size()):
        assert_eq(poly[i], m.vertex_position[vs[i]])

func test_alloc_half_edge_appends_with_defaults():
    var m := HalfEdgeMesh.new()
    var v := m.add_vertex(Vector3.ZERO)
    var f := m.alloc_face(0)
    var h := m.alloc_half_edge(v, f)
    assert_eq(m.half_edge_count(), 1)
    assert_eq(m.he_vertex[h], v)
    assert_eq(m.he_face[h], f)
    assert_eq(m.he_twin[h], -1, "twin defaults to boundary")
    assert_eq(m.he_next[h], -1, "next set by caller")

func test_alloc_face_appends_with_slot():
    var m := HalfEdgeMesh.new()
    var f := m.alloc_face(3)
    assert_eq(m.face_count(), 1)
    assert_eq(m.face_material_slot[f], 3)

func test_new_faces_get_identity_uv_transform():
    var m := Primitives.build_block(Vector3.ONE)
    for f in range(m.face_count()):
        assert_eq(m.face_uv_scale[f], Vector2.ONE)
        assert_eq(m.face_uv_offset[f], Vector2.ZERO)
        assert_eq(m.face_uv_rotation[f], 0.0)

func test_alloc_face_seeds_uv_defaults():
    var m := HalfEdgeMesh.new()
    var f := m.alloc_face(0)
    assert_eq(m.face_uv_scale[f], Vector2.ONE)
    assert_eq(m.face_uv_offset[f], Vector2.ZERO)
    assert_eq(m.face_uv_rotation[f], 0.0)
