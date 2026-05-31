extends GutTest

const Primitives = preload("res://addons/smesh/runtime/mesh/primitives.gd")
const SmeshFaceOps = preload("res://addons/smesh/runtime/mesh/face_ops.gd")
const SmeshLoop = preload("res://addons/smesh/runtime/mesh/loop.gd")

func test_boundary_loop_of_a_hole_is_four_edges():
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var m := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))
    var start := -1
    for h in range(m.half_edge_count()):
        if m.he_twin[h] == -1:
            start = h
            break
    assert_gt(start, -1, "there is a boundary edge")
    var loop := SmeshLoop.select_loop(m, start)
    assert_eq(loop.size(), 4, "the hole border is a 4-edge loop")
    for e in loop:
        assert_eq(m.he_twin[e], -1, "loop edge %d is boundary" % e)

func test_boundary_loop_is_connected_cycle():
    var block := Primitives.build_block(Vector3(2, 2, 2))
    block.compute_normals()
    var m := SmeshFaceOps.delete_faces(block, PackedInt32Array([0]))
    var start := -1
    for h in range(m.half_edge_count()):
        if m.he_twin[h] == -1:
            start = h
            break
    var loop := SmeshLoop.select_loop(m, start)
    var verts := {}
    for e in loop:
        verts[m.he_from_vertex(e)] = true
        verts[m.he_vertex[e]] = true
    assert_eq(verts.size(), 4, "4 corners around the hole")

# Build a flat 3x3 vertex grid (4 quads). The center vertex is valence-4.
func _grid_3x3() -> HalfEdgeMesh:
    var m := HalfEdgeMesh.new()
    var ids := []
    for y in range(3):
        for x in range(3):
            ids.append(m.add_vertex(Vector3(x, 0, y)))
    var idx := func(x: int, y: int) -> int: return ids[y * 3 + x]
    for y in range(2):
        for x in range(2):
            m.add_face([idx.call(x, y), idx.call(x + 1, y), idx.call(x + 1, y + 1), idx.call(x, y + 1)])
    m.build_twins()
    m.compute_normals()
    return m

func _canon(m: HalfEdgeMesh, a: int, b: int) -> int:
    for h in range(m.half_edge_count()):
        var fa := m.he_from_vertex(h)
        var tb := m.he_vertex[h]
        if (fa == a and tb == b) or (fa == b and tb == a):
            var t := m.he_twin[h]
            return h if (t == -1 or h < t) else t
    return -1

func test_interior_loop_on_plain_box_is_single_edge():
    var m := Primitives.build_block(Vector3(2, 2, 2))   # all verts valence-3
    m.compute_normals()
    var e := m.face_half_edges(0)[0]
    var loop := SmeshLoop.select_loop(m, e)
    assert_eq(loop.size(), 1, "no valence-4 verts -> loop is just the edge")

func test_interior_loop_crosses_valence4_vertex():
    var m := _grid_3x3()
    var e := _canon(m, 3, 4)   # left-center horizontal edge
    var loop := SmeshLoop.select_loop(m, e)
    assert_true(loop.has(_canon(m, 3, 4)), "includes the start edge")
    assert_true(loop.has(_canon(m, 4, 5)), "continues through the center to 4-5")
    assert_eq(loop.size(), 2, "stops at the grid border (valence < 4)")
