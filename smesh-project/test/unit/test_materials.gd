extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const SmeshMaterials = preload("res://addons/smesh/editor/materials.gd")

func _block_data() -> SmeshMeshData:
    var d := SmeshMeshData.new()
    d.from_half_edge(Primitives.build_block(Vector3.ONE))
    return d

func test_assign_reserves_slot_0_and_uses_slot_1():
    var data := _block_data()
    var mat := StandardMaterial3D.new()
    SmeshMaterials.assign_material(data, PackedInt32Array([0, 2]), mat)
    assert_eq(data.materials.size(), 2, "null sentinel at 0, material at 1")
    assert_null(data.materials[0], "slot 0 is the no-material default")
    assert_eq(data.materials[1], mat)
    assert_eq(data.face_material_slot[0], 1)
    assert_eq(data.face_material_slot[2], 1)

func test_first_assign_leaves_unselected_faces_on_default():
    var data := _block_data()
    var mat := StandardMaterial3D.new()
    SmeshMaterials.assign_material(data, PackedInt32Array([0]), mat)
    # Face 1 was never selected -> stays on the default null slot 0.
    assert_eq(data.face_material_slot[1], 0)
    assert_null(data.materials[0])

func test_assign_reuses_existing_palette_slot():
    var data := _block_data()
    var mat := StandardMaterial3D.new()
    SmeshMaterials.assign_material(data, PackedInt32Array([0]), mat)
    SmeshMaterials.assign_material(data, PackedInt32Array([1]), mat)
    assert_eq(data.materials.size(), 2, "same material is not duplicated")
    assert_eq(data.face_material_slot[1], 1)

func test_assign_second_material_gets_new_slot():
    var data := _block_data()
    var a := StandardMaterial3D.new()
    var b := StandardMaterial3D.new()
    SmeshMaterials.assign_material(data, PackedInt32Array([0]), a)
    SmeshMaterials.assign_material(data, PackedInt32Array([1]), b)
    assert_eq(data.materials.size(), 3, "null + a + b")
    assert_eq(data.face_material_slot[0], 1)
    assert_eq(data.face_material_slot[1], 2)
