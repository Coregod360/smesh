extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const SmeshPicker = preload("res://addons/smesh/editor/picker.gd")

func _block_data(size: Vector3) -> SmeshMeshData:
    var d := SmeshMeshData.new()
    d.from_half_edge(Primitives.build_block(size))
    return d

func test_ray_from_plus_x_hits_a_face():
    var data := _block_data(Vector3(2, 2, 2))
    # Ray from far +X pointing toward -X hits the +X face (x = +1).
    var result := SmeshPicker.raycast_face(data, Vector3(10, 0, 0), Vector3(-1, 0, 0))
    assert_ne(result.face, -1, "ray should hit a face")
    assert_almost_eq(result.point.x, 1.0, 0.001, "hits +X face at x=1")

func test_ray_missing_the_mesh_returns_no_face():
    var data := _block_data(Vector3(2, 2, 2))
    var result := SmeshPicker.raycast_face(data, Vector3(10, 10, 10), Vector3(0, 1, 0))
    assert_eq(result.face, -1, "ray pointing away hits nothing")

func test_ray_picks_nearest_face_not_far_one():
    var data := _block_data(Vector3(2, 2, 2))
    # Ray along -X through the whole box: must return the NEAR (+X) face.
    var result := SmeshPicker.raycast_face(data, Vector3(10, 0, 0), Vector3(-1, 0, 0))
    assert_almost_eq(result.point.x, 1.0, 0.001, "nearest hit is the +X face, not -X")

func test_nearest_vertex_in_face():
    var data := _block_data(Vector3(2, 2, 2))
    var hit := SmeshPicker.raycast_face(data, Vector3(10, 0.9, 0.9), Vector3(-1, 0, 0))
    assert_ne(hit.face, -1)
    var v := SmeshPicker.nearest_vertex_in_face(data, hit.face, hit.point)
    var m := data.to_half_edge()
    # The picked corner should be the +X,+Y,+Z corner (1,1,1).
    assert_almost_eq(m.vertex_position[v], Vector3(1, 1, 1), Vector3(0.001, 0.001, 0.001))

func test_nearest_edge_in_face_returns_canonical_id():
    var data := _block_data(Vector3(2, 2, 2))
    var hit := SmeshPicker.raycast_face(data, Vector3(10, 0.95, 0.0), Vector3(-1, 0, 0))
    assert_ne(hit.face, -1)
    var e := SmeshPicker.nearest_edge_in_face(data, hit.face, hit.point)
    var m := data.to_half_edge()
    # The two endpoints must straddle the top of the face (y ≈ 1).
    var a := m.vertex_position[m.he_from_vertex(e)]
    var b := m.vertex_position[m.he_vertex[e]]
    assert_almost_eq(max(a.y, b.y), 1.0, 0.001, "nearest edge is along the top of the face")

func test_ray_to_local_transforms_into_mesh_space():
    # A mesh translated +5 on X: a world ray at x=15 maps to local x=10.
    var xform := Transform3D(Basis(), Vector3(5, 0, 0))
    var lo := SmeshPicker.ray_to_local(xform, Vector3(15, 0, 0), Vector3(-1, 0, 0))
    assert_almost_eq(lo.origin, Vector3(10, 0, 0), Vector3(0.001, 0.001, 0.001))
    assert_almost_eq(lo.direction, Vector3(-1, 0, 0), Vector3(0.001, 0.001, 0.001))
