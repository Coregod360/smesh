extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const SmeshMesh = preload("res://addons/smesh/runtime/nodes/smesh_mesh.gd")

func _block_data(size: Vector3) -> SmeshMeshData:
    var d := SmeshMeshData.new()
    d.from_half_edge(Primitives.build_block(size))
    return d

func test_rebuild_produces_an_array_mesh():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(2, 2, 2))
    node.rebuild()
    assert_not_null(node.mesh)
    assert_true(node.mesh is ArrayMesh)
    assert_eq(node.mesh.get_surface_count(), 1, "single material slot -> 1 surface")
    node.free()

func test_rebuilt_mesh_has_expected_triangle_count():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(1, 1, 1))
    node.rebuild()
    var arrays := node.mesh.surface_get_arrays(0)
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    # 6 quad faces -> 12 triangles -> 36 indices.
    assert_eq(indices.size(), 36)
    node.free()

func test_rebuilt_mesh_aabb_matches_block_size():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(2, 4, 6))
    node.rebuild()
    var aabb := node.mesh.get_aabb()
    assert_almost_eq(aabb.size, Vector3(2, 4, 6), Vector3(0.001, 0.001, 0.001))
    node.free()

func test_ready_rebuilds_automatically():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(1, 1, 1))
    add_child_autofree(node)   # triggers _ready
    await get_tree().process_frame
    assert_not_null(node.mesh)

func test_rebuild_emits_uv_array():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(2, 2, 2))
    node.rebuild()
    var arrays := node.mesh.surface_get_arrays(0)
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    assert_eq(uvs.size(), verts.size(), "one UV per vertex")
    node.free()

func test_rebuild_applies_uv_scale():
    var node := SmeshMesh.new()
    var data := _block_data(Vector3(2, 2, 2))
    node.data = data
    node.rebuild()
    var uv_before: PackedVector2Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
    for i in range(data.face_uv_scale.size()):
        data.face_uv_scale[i] = Vector2(2, 2)
    node.rebuild()
    var uv_after: PackedVector2Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
    var idx := -1
    for i in range(uv_before.size()):
        if uv_before[i].length() > 0.01:
            idx = i
            break
    assert_gt(idx, -1)
    assert_almost_eq(uv_after[idx], uv_before[idx] * 2.0, Vector2(0.001, 0.001))
    node.free()

func test_rebuild_assigns_surface_material_from_palette():
    var node := SmeshMesh.new()
    var data := _block_data(Vector3(2, 2, 2))
    var mat := StandardMaterial3D.new()
    data.materials.append(mat)
    for i in range(data.face_material_slot.size()):
        data.face_material_slot[i] = 0
    node.data = data
    node.rebuild()
    assert_eq(node.mesh.surface_get_material(0), mat)
    node.free()

func test_rebuild_groups_two_materials_into_two_surfaces():
    var node := SmeshMesh.new()
    var data := _block_data(Vector3(2, 2, 2))
    data.materials.append(StandardMaterial3D.new())
    data.materials.append(StandardMaterial3D.new())
    data.face_material_slot[0] = 1   # one face on slot 1, the rest on slot 0
    node.data = data
    node.rebuild()
    assert_eq(node.mesh.get_surface_count(), 2, "two slots -> two surfaces")
    node.free()

func test_set_data_emits_mesh_changed():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3.ONE)
    watch_signals(node)
    node.set_data(_block_data(Vector3(2, 2, 2)))
    assert_signal_emitted(node, "mesh_changed")
    node.free()

func test_set_data_replaces_and_rebuilds():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(2, 2, 2))
    node.rebuild()
    var small := _block_data(Vector3(1, 1, 1))
    node.set_data(small)
    assert_eq(node.data, small)
    assert_almost_eq(node.mesh.get_aabb().size, Vector3(1, 1, 1), Vector3(0.01, 0.01, 0.01))
    node.free()

func test_set_vertex_positions_updates_data_and_mesh():
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(2, 2, 2))
    node.rebuild()
    var moved := PackedVector3Array(node.data.vertex_position)
    moved[0] = moved[0] + Vector3(0, 5, 0)
    node.set_vertex_positions(moved)
    assert_almost_eq(node.data.vertex_position[0], moved[0], Vector3(0.001, 0.001, 0.001))
    # The renderable AABB grew because a corner moved up by 5.
    assert_gt(node.mesh.get_aabb().size.y, 2.0)
    node.free()

func test_triangle_winding_matches_godot_front_face():
    # Godot treats CLOCKWISE-from-outside winding as the front face. For a
    # clockwise triangle (viewed from the normal side), the right-hand-rule
    # winding normal (b-a)x(c-a) points OPPOSITE the outward vertex normal.
    # If this dot were positive, faces would back-cull from outside (the M2
    # inverted-faces bug).
    var node := SmeshMesh.new()
    node.data = _block_data(Vector3(2, 3, 4))
    node.rebuild()
    var arrays := node.mesh.surface_get_arrays(0)
    var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var t := 0
    while t < idx.size():
        var a := verts[idx[t]]
        var b := verts[idx[t + 1]]
        var c := verts[idx[t + 2]]
        var winding_normal := (b - a).cross(c - a)
        var face_normal := normals[idx[t]]
        assert_lt(winding_normal.dot(face_normal), 0.0,
            "triangle %d is not clockwise-from-outside (would back-cull)" % (t / 3))
        t += 3
    node.free()
