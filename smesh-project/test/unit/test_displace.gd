extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")
const SmeshDisplace = preload("res://addons/smesh/runtime/mesh/displace.gd")

func test_subdivide_quad_stays_valid_and_closed():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var res = SmeshDisplace.subdivide_quad(m, 0, 2)
    assert_not_null(res)
    var dm: HalfEdgeMesh = res.mesh
    # face 0 -> 2x2 grid (4); 6 - 1 + 4 = 9 faces. 4 edge mids + 1 centre = 5 new verts.
    assert_eq(dm.face_count(), 9, "target quad replaced by a 2x2 grid")
    assert_eq(dm.vertex_count(), 13, "5 new grid verts")
    assert_eq(Validator.validate(dm).size(), 0, str(Validator.validate(dm)))
    for h in range(dm.half_edge_count()):
        assert_ne(dm.he_twin[h], -1, "neighbours got the boundary splits — still closed")

func test_subdivide_finer_grid_is_valid():
    var m := Primitives.build_block(Vector3(2, 2, 2))
    m.compute_normals()
    var res = SmeshDisplace.subdivide_quad(m, 0, 4)
    var dm: HalfEdgeMesh = res.mesh
    assert_eq(dm.face_count(), 6 - 1 + 16, "4x4 grid = 16 quads")
    assert_eq(Validator.validate(dm).size(), 0, str(Validator.validate(dm)))
    assert_eq(res.interior.size(), 9, "(4-1)^2 interior verts")

func test_subdivide_non_quad_is_null():
    var m := Primitives.build_wedge(Vector3.ONE)   # has triangle faces
    m.compute_normals()
    var tri := -1
    for f in range(m.face_count()):
        if m.face_vertices(f).size() == 3:
            tri = f
            break
    assert_eq(SmeshDisplace.subdivide_quad(m, tri, 2), null, "only quads subdivide for now")

func test_displace_face_moves_interior_and_stays_valid():
    var m := Primitives.build_block(Vector3(4, 2, 4))
    m.compute_normals()
    var top := -1
    for f in range(m.face_count()):
        if m.face_normal[f].dot(Vector3.UP) > 0.9:
            top = f
            break
    var before := m.vertex_count()
    var dm := SmeshDisplace.displace_face(m, top, 6, 0.5, 0.5, 1)
    assert_gt(dm.vertex_count(), before, "subdivided")
    assert_eq(Validator.validate(dm).size(), 0, str(Validator.validate(dm)))
    # Some interior vertex should have been pushed off the original top plane (y=1).
    var moved := false
    for v in range(dm.vertex_count()):
        if absf(dm.vertex_position[v].y - 1.0) > 0.01 and dm.vertex_position[v].y > 0.5:
            moved = true
            break
    assert_true(moved, "interior grid verts were displaced off the flat top")
