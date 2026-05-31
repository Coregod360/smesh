extends GutTest

const SceneActions = preload("res://addons/smesh/editor/scene_actions.gd")
const SmeshLevel = preload("res://addons/smesh/runtime/nodes/smesh_level.gd")

func test_returns_null_when_no_level_present():
    var root := Node3D.new()
    add_child_autofree(root)
    var found := SceneActions.find_level(root)
    assert_null(found)

func test_finds_root_level():
    var level := SmeshLevel.new()
    add_child_autofree(level)
    var found := SceneActions.find_level(level)
    assert_eq(found, level)

func test_finds_descendant_level():
    var root := Node3D.new()
    var level := SmeshLevel.new()
    level.name = "Level"
    root.add_child(level)
    add_child_autofree(root)
    var found := SceneActions.find_level(root)
    assert_eq(found, level)

func test_prefers_selected_level_ancestor():
    var root := Node3D.new()
    var level_a := SmeshLevel.new()
    var level_b := SmeshLevel.new()
    root.add_child(level_a)
    root.add_child(level_b)
    var child := Node3D.new()
    level_b.add_child(child)
    add_child_autofree(root)
    # When a node inside level_b is selected, that level wins over level_a.
    var found := SceneActions.level_for_selection(root, child)
    assert_eq(found, level_b)

func test_selection_falls_back_to_first_level():
    var root := Node3D.new()
    var level_a := SmeshLevel.new()
    root.add_child(level_a)
    add_child_autofree(root)
    # Selected node is outside any level -> fall back to the first level found.
    var found := SceneActions.level_for_selection(root, root)
    assert_eq(found, level_a)

func test_make_primitive_block_has_valid_data():
    var node := SceneActions.make_primitive("block")
    assert_not_null(node.data)
    assert_eq(node.data.params.get("type"), "block")
    assert_eq(node.data.vertex_position.size(), 8)
    node.free()

func test_make_primitive_each_type_sets_matching_params():
    for type in ["block", "wedge", "cylinder", "sphere"]:
        var node := SceneActions.make_primitive(type)
        assert_eq(node.data.params.get("type"), type, "%s params" % type)
        assert_gt(node.data.vertex_position.size(), 3, "%s has geometry" % type)
        node.free()

func test_make_primitive_names_node_after_type():
    var node := SceneActions.make_primitive("cylinder")
    assert_eq(node.name, "Cylinder")
    node.free()

func test_block_from_footprint_size_and_center():
    var info := SceneActions.block_from_footprint(Vector3(0, 0, 0), Vector3(2, 0, 3), 1.0)
    assert_eq(info.size, Vector3(2, 1, 3), "footprint extents + unit height")
    assert_eq(info.position, Vector3(1, 0.5, 1.5), "centred on footprint, base on the plane")

func test_block_from_footprint_handles_reversed_drag():
    var info := SceneActions.block_from_footprint(Vector3(4, 0, 4), Vector3(1, 0, 0), 1.0)
    assert_eq(info.size, Vector3(3, 1, 4))
    assert_eq(info.position, Vector3(2.5, 0.5, 2.0))
