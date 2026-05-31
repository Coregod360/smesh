@tool
class_name SmeshSelection
extends RefCounted

## Sub-object selection state, scoped to a single primary mesh. Modes mirror
## the dock buttons; OBJECT means normal node editing (no sub-object picking).
const OBJECT := 0
const VERTEX := 1
const EDGE := 2
const FACE := 3

var mode: int = OBJECT
var verts: PackedInt32Array = PackedInt32Array()
var edges: PackedInt32Array = PackedInt32Array()   # canonical half-edge ids
var faces: PackedInt32Array = PackedInt32Array()

func clear() -> void:
    verts = PackedInt32Array()
    edges = PackedInt32Array()
    faces = PackedInt32Array()

func set_mode(new_mode: int) -> void:
    if new_mode != mode:
        clear()
        mode = new_mode

func _active_array() -> PackedInt32Array:
    match mode:
        VERTEX: return verts
        EDGE: return edges
        FACE: return faces
        _: return PackedInt32Array()

func _store(arr: PackedInt32Array) -> void:
    match mode:
        VERTEX: verts = arr
        EDGE: edges = arr
        FACE: faces = arr

## Apply a pick result. `additive` (shift) adds; `toggle` (ctrl) flips; plain
## click replaces. id == -1 means empty space (plain click clears).
func apply_pick(id: int, additive: bool, toggle: bool) -> void:
    if mode == OBJECT:
        return
    var arr := _active_array()
    if id == -1:
        if not additive and not toggle:
            _store(PackedInt32Array())
        return
    var idx := arr.find(id)
    if toggle:
        if idx != -1:
            arr.remove_at(idx)
        else:
            arr.append(id)
    elif additive:
        if idx == -1:
            arr.append(id)
    else:
        arr = PackedInt32Array([id])
    _store(arr)
