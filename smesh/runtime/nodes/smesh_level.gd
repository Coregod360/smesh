@tool
@icon("res://addons/smesh/icons/smesh_level.svg")
class_name SmeshLevel
extends Node3D

## Document root for a Smesh level. Anchors the plugin's "I own this
## subtree" scope (used by tools/overlay in later milestones) and holds
## level-wide authoring settings. Pure data at runtime — no editor deps.

## Default grid snap size in meters for tools operating in this level.
@export var default_grid_size: float = 0.25

## Default material applied to new faces (optional).
@export var default_material: Material
