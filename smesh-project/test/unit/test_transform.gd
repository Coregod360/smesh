extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshMeshData = preload("res://addons/smesh/runtime/resources/smesh_mesh_data.gd")
const SmeshSelection = preload("res://addons/smesh/editor/selection.gd")
const SmeshTransform = preload("res://addons/smesh/editor/transform.gd")

func _block_data(size: Vector3) -> SmeshMeshData:
    var d := SmeshMeshData.new()
    d.from_half_edge(Primitives.build_block(size))
    return d

func test_affected_vertices_vertex_mode_is_the_selection():
    var data := _block_data(Vector3(2, 2, 2))
    var sel := SmeshSelection.new()
    sel.set_mode(SmeshSelection.VERTEX)
    sel.apply_pick(0, false, false)
    sel.apply_pick(3, true, false)
    var verts := SmeshTransform.affected_vertices(data, sel)
    assert_eq(Array(verts), [0, 3])

func test_affected_vertices_face_mode_is_the_face_corners():
    var data := _block_data(Vector3(2, 2, 2))
    var sel := SmeshSelection.new()
    sel.set_mode(SmeshSelection.FACE)
    sel.apply_pick(0, false, false)
    var verts := SmeshTransform.affected_vertices(data, sel)
    var m := data.to_half_edge()
    var expected := m.face_vertices(0)
    expected.sort()
    var got := Array(verts)
    got.sort()
    assert_eq(got, expected)

func test_affected_vertices_edge_mode_is_both_endpoints():
    var data := _block_data(Vector3(2, 2, 2))
    var m := data.to_half_edge()
    var sel := SmeshSelection.new()
    sel.set_mode(SmeshSelection.EDGE)
    var e: int = m.face_half_edges(0)[0]   # canonical-ish; fine for a closed block
    sel.apply_pick(e, false, false)
    var verts := SmeshTransform.affected_vertices(data, sel)
    assert_eq(verts.size(), 2)
    assert_true(verts.has(m.he_from_vertex(e)))
    assert_true(verts.has(m.he_vertex[e]))

func test_affected_vertices_deduplicates_shared_corners():
    var data := _block_data(Vector3(2, 2, 2))
    var sel := SmeshSelection.new()
    sel.set_mode(SmeshSelection.FACE)
    # Two adjacent faces share an edge (2 vertices); union must not double them.
    sel.apply_pick(0, false, false)
    sel.apply_pick(1, true, false)
    var verts := SmeshTransform.affected_vertices(data, sel)
    var seen := {}
    for v in verts:
        assert_false(seen.has(v), "vertex %d duplicated" % v)
        seen[v] = true

func test_centroid_local_is_average_of_affected_verts():
    var data := _block_data(Vector3(2, 2, 2))
    var verts := PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7])  # all corners
    var c := SmeshTransform.centroid_local(data, verts)
    assert_almost_eq(c, Vector3.ZERO, Vector3(0.001, 0.001, 0.001))

func test_closest_axis_param_along_x():
    # Axis = world X through origin. A ray from (5,3,0) pointing -Y crosses the
    # X axis at x = 5, so the closest param along X is 5.
    var t := SmeshTransform.closest_axis_param(
        Vector3.ZERO, Vector3(1, 0, 0), Vector3(5, 3, 0), Vector3(0, -1, 0))
    assert_almost_eq(t, 5.0, 0.001)

func test_closest_axis_param_offset_origin():
    # Axis through (2,0,0) along X; same ray at x=5 -> param 3 (5-2).
    var t := SmeshTransform.closest_axis_param(
        Vector3(2, 0, 0), Vector3(1, 0, 0), Vector3(5, 3, 0), Vector3(0, -1, 0))
    assert_almost_eq(t, 3.0, 0.001)

func test_snap_rounds_to_grid():
    assert_almost_eq(SmeshTransform.snap(0.61, 0.25), 0.5, 0.0001)
    assert_almost_eq(SmeshTransform.snap(-0.61, 0.25), -0.5, 0.0001)
    assert_almost_eq(SmeshTransform.snap(1.2, 0.0), 1.2, 0.0001)  # grid 0 = no snap

func test_world_delta_to_local_uses_inverse_basis():
    # Mesh rotated +90° about Y: its local +Z points to world +X, so a world +X
    # delta maps to local +Z.
    var xform := Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3.ZERO)
    var local := SmeshTransform.world_delta_to_local(xform, Vector3(1, 0, 0))
    assert_almost_eq(local, Vector3(0, 0, 1), Vector3(0.001, 0.001, 0.001))

func test_translated_positions_moves_only_affected():
    var data := _block_data(Vector3(2, 2, 2))
    var before := data.vertex_position[0]
    var verts := PackedInt32Array([0])
    var moved := SmeshTransform.translated_positions(data, verts, Vector3(0, 1, 0))
    assert_almost_eq(moved[0], before + Vector3(0, 1, 0), Vector3(0.001, 0.001, 0.001))
    # A non-affected vertex is unchanged.
    assert_almost_eq(moved[1], data.vertex_position[1], Vector3(0.001, 0.001, 0.001))

func test_local_aabb_of_block():
    var data := _block_data(Vector3(2, 4, 6))
    var box := SmeshTransform.local_aabb(data)
    assert_almost_eq(box.position, Vector3(-1, -2, -3), Vector3(0.001, 0.001, 0.001))
    assert_almost_eq(box.size, Vector3(2, 4, 6), Vector3(0.001, 0.001, 0.001))

func test_resize_along_axis_one_sided_grow():
    var data := _block_data(Vector3(2, 2, 2))   # x in [-1, 1]
    # Pull the +X face (old plane 1) out to 3, anchored at -1.
    var moved := SmeshTransform.resize_along_axis(data.vertex_position, 0, -1.0, 1.0, 3.0)
    var lo := INF
    var hi := -INF
    for p in moved:
        lo = minf(lo, p.x)
        hi = maxf(hi, p.x)
    assert_almost_eq(lo, -1.0, 0.001, "anchor (-X) face stays put")
    assert_almost_eq(hi, 3.0, 0.001, "+X face moved to 3")

func test_resize_along_axis_leaves_other_axes_untouched():
    var data := _block_data(Vector3(2, 2, 2))
    var moved := SmeshTransform.resize_along_axis(data.vertex_position, 0, -1.0, 1.0, 3.0)
    for i in range(moved.size()):
        assert_almost_eq(moved[i].y, data.vertex_position[i].y, 0.001)
        assert_almost_eq(moved[i].z, data.vertex_position[i].z, 0.001)

func test_resize_along_axis_negative_side_anchor():
    var data := _block_data(Vector3(2, 2, 2))
    # Pull the -X face (old plane -1) out to -3, anchored at +1.
    var moved := SmeshTransform.resize_along_axis(data.vertex_position, 0, 1.0, -1.0, -3.0)
    var lo := INF
    var hi := -INF
    for p in moved:
        lo = minf(lo, p.x)
        hi = maxf(hi, p.x)
    assert_almost_eq(hi, 1.0, 0.001, "anchor (+X) face stays put")
    assert_almost_eq(lo, -3.0, 0.001, "-X face moved to -3")

func test_resize_along_axis_degenerate_span_is_noop():
    var data := _block_data(Vector3(2, 2, 2))
    # old_plane == anchor -> zero span -> return unchanged.
    var moved := SmeshTransform.resize_along_axis(data.vertex_position, 0, 1.0, 1.0, 5.0)
    for i in range(moved.size()):
        assert_almost_eq(moved[i], data.vertex_position[i], Vector3(0.001, 0.001, 0.001))

func test_rotated_positions_half_turn_about_center():
    var data := _block_data(Vector3(2, 2, 2))
    data.vertex_position[0] = Vector3(2, 0, 0)
    data.vertex_position[1] = Vector3(1, 0, 2)
    var out := SmeshTransform.rotated_positions(
        data, PackedInt32Array([0]), Vector3(1, 0, 0), Vector3(0, 1, 0), PI)
    assert_true(out[0].is_equal_approx(Vector3(0, 0, 0)), "v0 mirrored across center: %s" % out[0])
    assert_true(out[1].is_equal_approx(Vector3(1, 0, 2)), "v1 untouched: %s" % out[1])

func test_rotated_positions_quarter_turn_preserves_radius():
    var data := _block_data(Vector3(2, 2, 2))
    data.vertex_position[0] = Vector3(2, 5, 0)
    var out := SmeshTransform.rotated_positions(
        data, PackedInt32Array([0]), Vector3.ZERO, Vector3(0, 1, 0), PI / 2.0)
    assert_almost_eq(out[0].y, 5.0, 0.0001, "height along axis preserved")
    assert_almost_eq(Vector2(out[0].x, out[0].z).length(), 2.0, 0.0001, "radius preserved")

func test_plane_basis_is_orthonormal_and_right_handed():
    var u := Vector3(0, 1, 0)
    var b := SmeshTransform.plane_basis(u)
    var e1: Vector3 = b[0]
    var e2: Vector3 = b[1]
    assert_almost_eq(e1.length(), 1.0, 0.0001)
    assert_almost_eq(e2.length(), 1.0, 0.0001)
    assert_almost_eq(e1.dot(e2), 0.0, 0.0001)
    assert_almost_eq(e1.dot(u), 0.0, 0.0001)
    assert_true(e1.cross(e2).is_equal_approx(u), "e1 x e2 == u (right-handed)")
