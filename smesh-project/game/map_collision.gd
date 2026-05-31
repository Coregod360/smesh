extends Node

## Add this node anywhere in a play scene. At runtime it gives every mesh in the
## scene trimesh static collision, so the player can walk on Smesh maps. The bake
## is deferred so it runs after each SmeshMesh has rebuilt its ArrayMesh. No-op in
## the editor.

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_bake_scene.call_deferred()

func _bake_scene() -> void:
	var scene := get_tree().current_scene
	if scene != null:
		_bake(scene)

func _bake(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		if not _opted_out(node):
			(node as MeshInstance3D).create_trimesh_collision()
	for child in node.get_children():
		_bake(child)

## A SmeshMesh collides by default; only skip ones whose data sets no_collision.
func _opted_out(node: Node) -> bool:
	return node is SmeshMesh and (node as SmeshMesh).data != null and (node as SmeshMesh).data.no_collision
