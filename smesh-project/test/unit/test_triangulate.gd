extends GutTest

const Tri = preload("res://addons/smesh/runtime/mesh/triangulate.gd")

func test_triangle_returns_single_triangle():
    var poly := PackedVector3Array([
        Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(0, 1, 0)])
    var idx := Tri.triangulate_face(poly, Vector3(0, 0, 1))
    assert_eq(idx.size(), 3)
    assert_eq(Array(idx), [0, 1, 2])

func test_convex_quad_returns_two_triangles():
    var poly := PackedVector3Array([
        Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0)])
    var idx := Tri.triangulate_face(poly, Vector3(0, 0, 1))
    assert_eq(idx.size(), 6, "a quad -> 2 triangles -> 6 indices")
    assert_almost_eq(_area_from_indices(poly, idx), 1.0, 0.0001)

func test_concave_polygon_triangulates_without_spanning_the_notch():
    # An arrow/notch shape (concave) in the XY plane, CCW.
    var poly := PackedVector3Array([
        Vector3(0, 0, 0),
        Vector3(2, 0, 0),
        Vector3(2, 2, 0),
        Vector3(1, 1, 0),   # the reflex vertex (notch)
        Vector3(0, 2, 0)])
    var idx := Tri.triangulate_face(poly, Vector3(0, 0, 1))
    assert_eq(idx.size(), 9, "5-gon -> 3 triangles -> 9 indices")
    # Total triangulated area must equal the polygon's true area (3.0),
    # which only holds if the notch was respected.
    assert_almost_eq(_area_from_indices(poly, idx), 3.0, 0.0001)

func _area_from_indices(poly: PackedVector3Array, idx: PackedInt32Array) -> float:
    var area := 0.0
    var t := 0
    while t < idx.size():
        var a := poly[idx[t]]
        var b := poly[idx[t + 1]]
        var c := poly[idx[t + 2]]
        area += (b - a).cross(c - a).length() * 0.5
        t += 3
    return area
