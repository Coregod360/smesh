extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const Validator = preload("res://addons/smesh/runtime/mesh/mesh_validator.gd")

func test_round_trip_preserves_topology_counts():
    var original := Primitives.build_block(Vector3(2, 3, 4))
    var data := SmeshMeshData.new()
    data.from_half_edge(original)
    var restored := data.to_half_edge()
    assert_eq(restored.vertex_count(), original.vertex_count())
    assert_eq(restored.half_edge_count(), original.half_edge_count())
    assert_eq(restored.face_count(), original.face_count())

func test_round_trip_preserves_positions_and_twins():
    var original := Primitives.build_block(Vector3(1, 1, 1))
    var data := SmeshMeshData.new()
    data.from_half_edge(original)
    var restored := data.to_half_edge()
    for i in range(original.vertex_count()):
        assert_almost_eq(restored.vertex_position[i], original.vertex_position[i],
            Vector3(0.0001, 0.0001, 0.0001))
    for h in range(original.half_edge_count()):
        assert_eq(restored.he_twin[h], original.he_twin[h])
        assert_eq(restored.he_next[h], original.he_next[h])
        assert_eq(restored.he_vertex[h], original.he_vertex[h])

func test_restored_mesh_is_valid():
    var original := Primitives.build_block(Vector3(1, 1, 1))
    var data := SmeshMeshData.new()
    data.from_half_edge(original)
    var restored := data.to_half_edge()
    assert_eq(Validator.validate(restored).size(), 0)

func test_disk_round_trip_via_resource_saver():
    var data := SmeshMeshData.new()
    data.from_half_edge(Primitives.build_block(Vector3(1, 2, 3)))
    var path := "user://smesh_test_data.tres"
    assert_eq(ResourceSaver.save(data, path), OK)
    var loaded: SmeshMeshData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
    assert_not_null(loaded)
    assert_eq(loaded.vertex_position.size(), data.vertex_position.size())
    assert_eq(loaded.he_twin, data.he_twin)
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_uv_transform_round_trips_through_half_edge():
    var he := Primitives.build_block(Vector3.ONE)
    he.face_uv_scale[0] = Vector2(2, 3)
    he.face_uv_offset[0] = Vector2(0.5, 0.25)
    he.face_uv_rotation[0] = 1.0
    var data := SmeshMeshData.new()
    data.from_half_edge(he)
    var back := data.to_half_edge()
    assert_almost_eq(back.face_uv_scale[0], Vector2(2, 3), Vector2(0.001, 0.001))
    assert_almost_eq(back.face_uv_offset[0], Vector2(0.5, 0.25), Vector2(0.001, 0.001))
    assert_almost_eq(back.face_uv_rotation[0], 1.0, 0.001)

func test_to_half_edge_default_fills_missing_uv_transform():
    var data := SmeshMeshData.new()
    data.from_half_edge(Primitives.build_block(Vector3.ONE))
    data.face_uv_scale = PackedVector2Array()      # simulate absent
    data.face_uv_offset = PackedVector2Array()
    data.face_uv_rotation = PackedFloat32Array()
    var back := data.to_half_edge()
    assert_eq(back.face_uv_scale.size(), back.face_count())
    assert_eq(back.face_uv_scale[0], Vector2.ONE)

func test_materials_palette_defaults_empty():
    var data := SmeshMeshData.new()
    assert_eq(data.materials.size(), 0)

func test_collision_is_on_by_default_and_persists():
    var data := SmeshMeshData.new()
    assert_false(data.no_collision, "default: collides (opt-out is the optional state)")
    data.no_collision = true
    var path := "user://smesh_nocol_test.tres"
    assert_eq(ResourceSaver.save(data, path), OK)
    var loaded: SmeshMeshData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
    assert_true(loaded.no_collision, "the opt-out flag round-trips")
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_materials_survive_disk_round_trip():
    var data := SmeshMeshData.new()
    data.from_half_edge(Primitives.build_block(Vector3.ONE))
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.2, 0.4, 0.8)
    data.materials.append(mat)
    var path := "user://smesh_mat_test.tres"
    assert_eq(ResourceSaver.save(data, path), OK)
    var loaded: SmeshMeshData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
    assert_eq(loaded.materials.size(), 1)
    assert_true(loaded.materials[0] is StandardMaterial3D)
    DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
