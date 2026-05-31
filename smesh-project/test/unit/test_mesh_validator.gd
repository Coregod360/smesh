extends GutTest

const HalfEdgeMesh = preload("res://addons/smesh/runtime/mesh/half_edge_mesh.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")

func _valid_quad() -> HalfEdgeMesh:
    var m := HalfEdgeMesh.new()
    var v0 := m.add_vertex(Vector3(0, 0, 0))
    var v1 := m.add_vertex(Vector3(1, 0, 0))
    var v2 := m.add_vertex(Vector3(1, 1, 0))
    var v3 := m.add_vertex(Vector3(0, 1, 0))
    m.add_face([v0, v1, v2, v3])
    m.build_twins()
    m.compute_normals()
    return m

func test_valid_mesh_has_no_errors():
    var errors := Validator.validate(_valid_quad())
    assert_eq(errors.size(), 0, str(errors))

func test_detects_broken_twin_symmetry():
    var m := _valid_quad()
    m.he_twin[0] = 2   # bogus: 2's twin is not 0
    var errors := Validator.validate(m)
    assert_true(_has_error(errors, "twin"), str(errors))

func test_detects_zero_length_edge():
    var m := HalfEdgeMesh.new()
    var v0 := m.add_vertex(Vector3(0, 0, 0))
    var v1 := m.add_vertex(Vector3(0, 0, 0))   # coincident with v0
    var v2 := m.add_vertex(Vector3(1, 1, 0))
    m.add_face([v0, v1, v2])
    m.build_twins()
    m.compute_normals()
    var errors := Validator.validate(m)
    assert_true(_has_error(errors, "zero-length"), str(errors))

func test_detects_degenerate_face_degree():
    var m := HalfEdgeMesh.new()
    # Manually craft a 2-corner "face" by corrupting a quad.
    var q := _valid_quad()
    q.he_next[q.face_he[0]] = q.face_he[0]   # next points to self -> degree 1 cycle
    var errors := Validator.validate(q)
    assert_true(_has_error(errors, "degree"), str(errors))

func _has_error(errors: Array, needle: String) -> bool:
    for e in errors:
        if String(e).to_lower().contains(needle):
            return true
    return false
