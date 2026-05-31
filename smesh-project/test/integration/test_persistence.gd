extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const SmeshMesh = preload("res://addons/smesh/runtime/nodes/smesh_mesh.gd")
const SmeshLevel = preload("res://addons/smesh/runtime/nodes/smesh_level.gd")

func test_level_has_default_grid_size():
    var level := SmeshLevel.new()
    assert_almost_eq(level.default_grid_size, 0.25, 0.0001)
    level.free()

func test_save_and_load_level_as_scene_preserves_mesh():
    # Build a level with one block mesh.
    var level := SmeshLevel.new()
    level.name = "Level"
    var mesh_node := SmeshMesh.new()
    mesh_node.name = "Block"
    var d := SmeshMeshData.new()
    d.from_half_edge(Primitives.build_block(Vector3(2, 2, 2)))
    mesh_node.data = d
    level.add_child(mesh_node)
    mesh_node.owner = level   # required for PackedScene to include the child

    # Pack and save.
    var packed := PackedScene.new()
    assert_eq(packed.pack(level), OK)
    var path := "user://smesh_level_test.tscn"
    assert_eq(ResourceSaver.save(packed, path), OK)
    level.free()

    # Reload from disk and confirm the mesh regenerates.
    var loaded_scene: PackedScene = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
    var loaded_level: Node = loaded_scene.instantiate()
    add_child_autofree(loaded_level)
    await get_tree().process_frame

    var loaded_block: SmeshMesh = loaded_level.get_node("Block")
    assert_not_null(loaded_block.data, "SmeshMeshData survived serialization")
    assert_eq(loaded_block.data.vertex_position.size(), 8)
    assert_not_null(loaded_block.mesh, "ArrayMesh regenerated on _ready")
    assert_true(loaded_block.mesh is ArrayMesh)

    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
