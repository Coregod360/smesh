@tool
class_name SmeshSceneActions
extends RefCounted

const SmeshLevel = preload("res://addons/smesh/runtime/nodes/smesh_level.gd")

## Depth-first search for the first SmeshLevel at or under `from`. Returns null
## if there is none.
static func find_level(from: Node) -> SmeshLevel:
    if from is SmeshLevel:
        return from as SmeshLevel
    for child in from.get_children():
        var found := find_level(child)
        if found != null:
            return found
    return null

## Pick the SmeshLevel a new primitive should join, given the current selection.
## Prefers the nearest SmeshLevel ancestor of `selected`; otherwise falls back
## to the first level anywhere under `scene_root`. Returns null if none exists.
static func level_for_selection(scene_root: Node, selected: Node) -> SmeshLevel:
    var node := selected
    while node != null:
        if node is SmeshLevel:
            return node as SmeshLevel
        node = node.get_parent()
    return find_level(scene_root)

## Build a SmeshMesh for the given primitive type with default dimensions.
## (SmeshMesh, SmeshMeshData, SmeshPrimitives are global class_names.)
static func make_primitive(type: String) -> SmeshMesh:
    var he: HalfEdgeMesh
    match type:
        "block": he = SmeshPrimitives.build_block(Vector3.ONE)
        "wedge": he = SmeshPrimitives.build_wedge(Vector3.ONE)
        "cylinder": he = SmeshPrimitives.build_cylinder(0.5, 1.0, 16)
        "sphere": he = SmeshPrimitives.build_sphere(0.5, 8, 16)
        _: he = SmeshPrimitives.build_block(Vector3.ONE)
    var node := SmeshMesh.new()
    node.name = type.capitalize()
    var d := SmeshMeshData.new()
    d.from_half_edge(he)
    d.params = he.params
    node.data = d
    return node

## Build a SmeshMesh block of the given size (centred on its local origin).
static func make_block_sized(size: Vector3) -> SmeshMesh:
    var he := SmeshPrimitives.build_block(size)
    var node := SmeshMesh.new()
    node.name = "Block"
    var d := SmeshMeshData.new()
    d.from_half_edge(he)
    d.params = he.params
    node.data = d
    return node

## Size and centre of a 1-footprint block spanning grid points `a`..`b` (on the
## same horizontal plane) with the given height, base sitting at the a/b plane.
static func block_from_footprint(a: Vector3, b: Vector3, height: float) -> Dictionary:
    var min_x := minf(a.x, b.x)
    var max_x := maxf(a.x, b.x)
    var min_z := minf(a.z, b.z)
    var max_z := maxf(a.z, b.z)
    return {
        "size": Vector3(max_x - min_x, height, max_z - min_z),
        "position": Vector3((min_x + max_x) * 0.5, a.y + height * 0.5, (min_z + max_z) * 0.5),
    }

## Create a primitive under the appropriate SmeshLevel, creating a SmeshLevel
## root if none exists. Returns the created SmeshMesh.
static func add_primitive(undo_redo: EditorUndoRedoManager, scene_root: Node, selected: Node, type: String) -> SmeshMesh:
    var node := make_primitive(type)
    _add_under_level(undo_redo, scene_root, selected, node, "Add Smesh %s" % type.capitalize())
    return node

## Create a drawn block of `size` at local `position` under the SmeshLevel.
static func add_drawn_block(undo_redo: EditorUndoRedoManager, scene_root: Node, selected: Node, size: Vector3, position: Vector3) -> SmeshMesh:
    var node := make_block_sized(size)
    node.position = position
    _add_under_level(undo_redo, scene_root, selected, node, "Draw Smesh Block")
    return node

## Add `node` under the SmeshLevel for the current selection (creating a level if
## none exists), as one undoable action.
static func _add_under_level(undo_redo: EditorUndoRedoManager, scene_root: Node, selected: Node, node: Node, action: String) -> void:
    undo_redo.create_action(action)
    var level := level_for_selection(scene_root, selected)
    if level == null:
        var new_level := SmeshLevel.new()
        new_level.name = "SmeshLevel"
        undo_redo.add_do_method(scene_root, "add_child", new_level)
        undo_redo.add_do_method(new_level, "set_owner", scene_root)
        undo_redo.add_do_reference(new_level)
        undo_redo.add_do_method(new_level, "add_child", node)
        undo_redo.add_do_method(node, "set_owner", scene_root)
        undo_redo.add_do_reference(node)
        undo_redo.add_undo_method(scene_root, "remove_child", new_level)
    else:
        undo_redo.add_do_method(level, "add_child", node)
        undo_redo.add_do_method(node, "set_owner", scene_root)
        undo_redo.add_do_reference(node)
        undo_redo.add_undo_method(level, "remove_child", node)
    undo_redo.commit_action()
