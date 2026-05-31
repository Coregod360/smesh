extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const SmeshUVEdit = preload("res://addons/smesh/editor/uv_edit.gd")
const SmeshUV = preload("res://addons/smesh/runtime/mesh/uv.gd")

# Rendered UV of a face corner = transform applied to its planar UV.
func _rendered_uv(data: SmeshMeshData, m: HalfEdgeMesh, face: int, corner: int) -> Vector2:
    var poly := m.face_polygon(face)
    var base := SmeshUV.planar_uv(poly[corner], m.face_normal[face], 1.0)
    return SmeshUV.transform_uv(base, data.face_uv_scale[face], data.face_uv_rotation[face], data.face_uv_offset[face])

func _face_rendered_bounds(data: SmeshMeshData, face: int) -> Rect2:
    var m := data.to_half_edge()
    var lo := Vector2(INF, INF)
    var hi := Vector2(-INF, -INF)
    for c in range(m.face_polygon(face).size()):
        var uv := _rendered_uv(data, m, face, c)
        lo = lo.min(uv)
        hi = hi.max(uv)
    return Rect2(lo, hi - lo)

func _block_data() -> SmeshMeshData:
    var d := SmeshMeshData.new()
    d.from_half_edge(Primitives.build_block(Vector3.ONE))
    return d

func test_set_face_uv_writes_selected_faces():
    var data := _block_data()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([1, 3]), Vector2(2, 2), Vector2(0.5, 0), 1.0)
    for f in [1, 3]:
        assert_almost_eq(data.face_uv_scale[f], Vector2(2, 2), Vector2(0.001, 0.001))
        assert_almost_eq(data.face_uv_offset[f], Vector2(0.5, 0), Vector2(0.001, 0.001))
        assert_almost_eq(data.face_uv_rotation[f], 1.0, 0.001)
    assert_almost_eq(data.face_uv_scale[0], Vector2.ONE, Vector2(0.001, 0.001))

func test_set_face_uv_heals_empty_arrays():
    # A mesh created before per-face UVs (empty arrays) must still be editable.
    var data := _block_data()
    data.face_uv_scale = PackedVector2Array()
    data.face_uv_offset = PackedVector2Array()
    data.face_uv_rotation = PackedFloat32Array()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([2]), Vector2(4, 4), Vector2.ZERO, 0.0)
    assert_eq(data.face_uv_scale.size(), data.face_material_slot.size(), "arrays sized to faces")
    assert_almost_eq(data.face_uv_scale[2], Vector2(4, 4), Vector2(0.001, 0.001))
    assert_almost_eq(data.face_uv_scale[0], Vector2.ONE, Vector2(0.001, 0.001), "others identity")

func test_face_uv_reads_back():
    var data := _block_data()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([2]), Vector2(3, 1), Vector2(0, 0.2), 0.5)
    var t := SmeshUVEdit.face_uv(data, 2)
    assert_almost_eq(t.scale, Vector2(3, 1), Vector2(0.001, 0.001))
    assert_almost_eq(t.offset, Vector2(0, 0.2), Vector2(0.001, 0.001))
    assert_almost_eq(t.rotation, 0.5, 0.001)

func test_face_uv_bounds_of_unit_block_face_is_unit():
    var data := _block_data()    # 1m block -> a face spans 1 unit of planar UV
    var b := SmeshUVEdit.face_uv_bounds(data, 0)
    assert_almost_eq(b.size, Vector2(1, 1), Vector2(0.01, 0.01))

func test_fit_maps_face_to_unit_tile():
    var data := SmeshMeshData.new()
    data.from_half_edge(Primitives.build_block(Vector3(3, 3, 3)))   # 3m face
    SmeshUVEdit.fit(data, PackedInt32Array([0]))
    var r := _face_rendered_bounds(data, 0)
    assert_almost_eq(r.position, Vector2(0, 0), Vector2(0.01, 0.01))
    assert_almost_eq(r.size, Vector2(1, 1), Vector2(0.01, 0.01))

func test_reset_restores_identity():
    var data := _block_data()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([0]), Vector2(5, 5), Vector2(2, 2), 1.0)
    SmeshUVEdit.reset(data, PackedInt32Array([0]))
    assert_almost_eq(data.face_uv_scale[0], Vector2.ONE, Vector2(0.001, 0.001))
    assert_almost_eq(data.face_uv_offset[0], Vector2.ZERO, Vector2(0.001, 0.001))
    assert_almost_eq(data.face_uv_rotation[0], 0.0, 0.001)

func test_justify_left_puts_min_u_at_zero():
    var data := _block_data()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([0]), Vector2(0.5, 0.5), Vector2.ZERO, 0.0)
    SmeshUVEdit.justify(data, PackedInt32Array([0]), "left")
    var r := _face_rendered_bounds(data, 0)
    assert_almost_eq(r.position.x, 0.0, 0.01, "left edge flush at u=0")

func test_justify_right_puts_max_u_at_one():
    var data := _block_data()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([0]), Vector2(0.5, 0.5), Vector2.ZERO, 0.0)
    SmeshUVEdit.justify(data, PackedInt32Array([0]), "right")
    var r := _face_rendered_bounds(data, 0)
    assert_almost_eq(r.end.x, 1.0, 0.01, "right edge flush at u=1")

func test_justify_center_centers_both_axes():
    var data := _block_data()
    SmeshUVEdit.set_face_uv(data, PackedInt32Array([0]), Vector2(0.5, 0.5), Vector2(3, -2), 0.0)
    SmeshUVEdit.justify(data, PackedInt32Array([0]), "center")
    var r := _face_rendered_bounds(data, 0)
    assert_almost_eq(r.position + r.size * 0.5, Vector2(0.5, 0.5), Vector2(0.01, 0.01))
