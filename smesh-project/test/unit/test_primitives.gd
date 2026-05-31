extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")

func test_block_has_8_verts_6_faces_24_half_edges():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    assert_eq(m.vertex_count(), 8)
    assert_eq(m.face_count(), 6)
    assert_eq(m.half_edge_count(), 24)

func test_block_is_a_valid_closed_mesh():
    var m := Primitives.build_block(Vector3(1, 1, 1))
    var errors := Validator.validate(m)
    assert_eq(errors.size(), 0, str(errors))

func test_block_is_fully_closed_no_boundary_edges():
    var m := Primitives.build_block(Vector3(1, 1, 1))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "a closed box has no boundary half-edge")

func test_block_is_centered_on_origin():
    var m := Primitives.build_block(Vector3(2, 4, 6))
    var lo := Vector3.INF
    var hi := -Vector3.INF
    for p in m.vertex_position:
        lo = lo.min(p)
        hi = hi.max(p)
    assert_almost_eq(lo, Vector3(-1, -2, -3), Vector3(0.0001, 0.0001, 0.0001))
    assert_almost_eq(hi, Vector3(1, 2, 3), Vector3(0.0001, 0.0001, 0.0001))

func test_block_normals_point_outward():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    # For a box centered on origin, each face centroid dotted with its normal
    # must be positive (normal points away from center).
    for f in range(m.face_count()):
        var centroid := _face_centroid(m, f)
        assert_gt(centroid.dot(m.face_normal[f]), 0.0,
            "face %d normal points inward" % f)

func _face_centroid(m: HalfEdgeMesh, f: int) -> Vector3:
    var sum := Vector3.ZERO
    var count := 0
    var start: int = m.face_he[f]
    var h := start
    while true:
        sum += m.vertex_position[m.he_vertex[h]]
        count += 1
        h = m.he_next[h]
        if h == start:
            break
    return sum / count

func _mesh_center(m: HalfEdgeMesh) -> Vector3:
    var s := Vector3.ZERO
    for p in m.vertex_position:
        s += p
    return s / m.vertex_count()

func test_wedge_has_6_verts_5_faces():
    var m := Primitives.build_wedge(Vector3(2, 2, 2))
    assert_eq(m.vertex_count(), 6)
    assert_eq(m.face_count(), 5)

func test_wedge_is_valid_and_closed():
    var m := Primitives.build_wedge(Vector3(2, 3, 4))
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "wedge is closed")

func test_wedge_normals_point_outward():
    var m := Primitives.build_wedge(Vector3(2, 2, 2))
    m.compute_normals()
    var center := _mesh_center(m)
    for f in range(m.face_count()):
        var c := _face_centroid(m, f)
        assert_gt((c - center).dot(m.face_normal[f]), 0.0,
            "wedge face %d normal points inward" % f)

func test_cylinder_counts_for_8_segments():
    var m := Primitives.build_cylinder(0.5, 2.0, 8)
    # 2 rings of 8 verts.
    assert_eq(m.vertex_count(), 16)
    # 8 side quads + 2 caps.
    assert_eq(m.face_count(), 10)

func test_cylinder_is_valid_and_closed():
    var m := Primitives.build_cylinder(1.0, 3.0, 12)
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "cylinder is closed")

func test_cylinder_normals_point_outward():
    var m := Primitives.build_cylinder(0.5, 2.0, 10)
    m.compute_normals()
    var center := _mesh_center(m)
    for f in range(m.face_count()):
        var c := _face_centroid(m, f)
        assert_gt((c - center).dot(m.face_normal[f]), 0.0,
            "cylinder face %d normal points inward" % f)

func test_cylinder_radius_and_height():
    var m := Primitives.build_cylinder(2.0, 6.0, 6)
    var lo := Vector3.INF
    var hi := -Vector3.INF
    for p in m.vertex_position:
        lo = lo.min(p)
        hi = hi.max(p)
    assert_almost_eq(hi.y, 3.0, 0.001)
    assert_almost_eq(lo.y, -3.0, 0.001)
    assert_almost_eq(hi.x, 2.0, 0.001)

func test_sphere_counts_for_rings_and_segments():
    # rings = 4 (latitude bands), segments = 8 (longitude).
    var m := Primitives.build_sphere(1.0, 4, 8)
    # 2 poles + (rings-1)*segments ring verts = 2 + 3*8 = 26.
    assert_eq(m.vertex_count(), 26)
    # 2 pole bands of `segments` triangles + (rings-2) quad bands of `segments`.
    # tri faces: 2*8 = 16 ; quad faces: (4-2)*8 = 16 ; total 32.
    assert_eq(m.face_count(), 32)

func test_sphere_is_valid_and_closed():
    var m := Primitives.build_sphere(1.0, 6, 10)
    assert_eq(Validator.validate(m).size(), 0, str(Validator.validate(m)))
    for h in range(m.half_edge_count()):
        assert_ne(m.he_twin[h], -1, "sphere is closed")

func test_sphere_normals_point_outward():
    var m := Primitives.build_sphere(1.0, 5, 9)
    m.compute_normals()
    var center := _mesh_center(m)
    for f in range(m.face_count()):
        var c := _face_centroid(m, f)
        assert_gt((c - center).dot(m.face_normal[f]), 0.0,
            "sphere face %d normal points inward" % f)

func test_sphere_radius():
    var m := Primitives.build_sphere(2.5, 6, 12)
    for p in m.vertex_position:
        assert_almost_eq(p.length(), 2.5, 0.001)
