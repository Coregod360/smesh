extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")
const SmeshExtrude = preload("res://addons/smesh/runtime/mesh/extrude.gd")

func _plus_x_face(m: HalfEdgeMesh) -> int:
    # The +X face of a centered block has normal ~+X.
    m.compute_normals()
    for f in range(m.face_count()):
        if m.face_normal[f].dot(Vector3(1, 0, 0)) > 0.99:
            return f
    return -1

func test_extrude_block_face_counts():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    var f := _plus_x_face(m)
    SmeshExtrude.extrude_face(m, f, 1.0)
    assert_eq(m.vertex_count(), 12, "8 + 4 new corners")
    assert_eq(m.face_count(), 10, "6 + 4 walls (face reused as top)")
    assert_eq(m.half_edge_count(), 40, "24 + 4 walls * 4")

func test_extrude_result_is_valid_and_closed():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    var f := _plus_x_face(m)
    SmeshExtrude.extrude_face(m, f, 1.0)
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "extruded block stays closed")

func test_extrude_moves_face_along_normal():
    var m := Primitives.build_block(Vector3(2, 2, 2))   # +X face at x = 1
    var f := _plus_x_face(m)
    SmeshExtrude.extrude_face(m, f, 1.5)
    # The reused face's corners are now at x = 1 + 1.5 = 2.5.
    for v in m.face_vertices(f):
        assert_almost_eq(m.vertex_position[v].x, 2.5, 0.001)

func test_extrude_top_and_walls_face_outward():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    var f := _plus_x_face(m)
    SmeshExtrude.extrude_face(m, f, 1.0)
    m.compute_normals()
    var center := _mesh_center(m)
    for fi in range(m.face_count()):
        var c := _face_centroid(m, fi)
        assert_gt((c - center).dot(m.face_normal[fi]), 0.0,
            "face %d points inward after extrude" % fi)

func test_extrude_preserves_material_slot_on_face_and_walls():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    var f := _plus_x_face(m)
    m.face_material_slot[f] = 2   # pretend this face uses palette slot 2
    var faces_before := m.face_count()
    SmeshExtrude.extrude_face(m, f, 1.0)
    assert_eq(m.face_material_slot[f], 2, "reused face keeps its slot")
    # The new wall faces (appended after the originals) inherit the slot.
    for w in range(faces_before, m.face_count()):
        assert_eq(m.face_material_slot[w], 2, "wall %d inherits the slot" % w)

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
