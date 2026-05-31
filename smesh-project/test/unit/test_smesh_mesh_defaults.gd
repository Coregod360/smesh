extends GutTest

const SmeshMesh = preload("res://addons/smesh/runtime/nodes/smesh_mesh.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")

func test_default_block_data_is_a_unit_block():
    var data := SmeshMesh.default_block_data()
    assert_true(data is SmeshMeshData)
    assert_eq(data.vertex_position.size(), 8)
    var restored := data.to_half_edge()
    assert_eq(Validator.validate(restored).size(), 0)

func test_default_block_data_is_one_meter():
    var data := SmeshMesh.default_block_data()
    var lo := Vector3.INF
    var hi := -Vector3.INF
    for p in data.vertex_position:
        lo = lo.min(p)
        hi = hi.max(p)
    assert_almost_eq(hi - lo, Vector3(1, 1, 1), Vector3(0.001, 0.001, 0.001))

func test_default_block_records_params():
    var data := SmeshMesh.default_block_data()
    assert_eq(data.params.get("type"), "block")
