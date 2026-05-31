@tool
class_name SmeshDrawPreview
extends MeshInstance3D

## A lightweight, reusable preview drawer: renders a set of world-space vertices
## as small markers and a set of index-pair edges as lines. Used by the block
## draw tool now, and intended for the vertex-editing UI later.

const EDGE_COLOR := Color(0.3, 0.8, 1.0, 0.95)
const VERT_COLOR := Color(1.0, 0.75, 0.2, 1.0)
const VERT_SIZE := 0.04

func _ready() -> void:
    set_meta("_edit_lock_", true)   # not pickable, not serialized

func _material(color: Color) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    mat.albedo_color = color
    mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    mat.no_depth_test = true
    mat.vertex_color_use_as_albedo = true
    return mat

## `positions` are world-space points; `edges` is an Array of Vector2i index
## pairs into `positions`. Vertices are drawn as small crosses on top.
func render(positions: PackedVector3Array, edges: Array) -> void:
    var im := ImmediateMesh.new()
    if not edges.is_empty():
        im.surface_begin(Mesh.PRIMITIVE_LINES, _material(EDGE_COLOR))
        for e in edges:
            im.surface_set_color(EDGE_COLOR)
            im.surface_add_vertex(positions[e.x])
            im.surface_add_vertex(positions[e.y])
        im.surface_end()
    if not positions.is_empty():
        im.surface_begin(Mesh.PRIMITIVE_LINES, _material(VERT_COLOR))
        for p in positions:
            for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
                im.surface_set_color(VERT_COLOR)
                im.surface_add_vertex(p - axis * VERT_SIZE)
                im.surface_add_vertex(p + axis * VERT_SIZE)
        im.surface_end()
    mesh = im
