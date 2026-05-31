@tool
class_name SmeshUVEdit
extends RefCounted

## Set the UV transform on the given faces. Mutates `data`.
static func set_face_uv(data: SmeshMeshData, faces: PackedInt32Array, scale: Vector2, offset: Vector2, rotation: float) -> void:
    ensure_uv_arrays(data)
    for f in faces:
        data.face_uv_scale[f] = scale
        data.face_uv_offset[f] = offset
        data.face_uv_rotation[f] = rotation

## Read a face's UV transform as {scale, offset, rotation} (for the UI).
static func face_uv(data: SmeshMeshData, face: int) -> Dictionary:
    if face >= data.face_uv_scale.size():
        return {"scale": Vector2.ONE, "offset": Vector2.ZERO, "rotation": 0.0}
    return {
        "scale": data.face_uv_scale[face],
        "offset": data.face_uv_offset[face],
        "rotation": data.face_uv_rotation[face],
    }

## The bounding rect of a face's corners in BASE planar UV (scale 1, no
## transform). Basis for fit/justify.
static func face_uv_bounds(data: SmeshMeshData, face: int) -> Rect2:
    var m := data.to_half_edge()
    var poly := m.face_polygon(face)
    var normal := m.face_normal[face]
    var lo := Vector2(INF, INF)
    var hi := Vector2(-INF, -INF)
    for p in poly:
        var uv := SmeshUV.planar_uv(p, normal, 1.0)
        lo = lo.min(uv)
        hi = hi.max(uv)
    return Rect2(lo, hi - lo)

## Scale/offset each face so its texture fills the face exactly once (rotation
## reset to 0).
static func fit(data: SmeshMeshData, faces: PackedInt32Array) -> void:
    ensure_uv_arrays(data)
    for f in faces:
        var b := face_uv_bounds(data, f)
        if b.size.x < 0.00001 or b.size.y < 0.00001:
            continue
        var scale := Vector2(1.0 / b.size.x, 1.0 / b.size.y)
        data.face_uv_scale[f] = scale
        data.face_uv_offset[f] = Vector2(-b.position.x * scale.x, -b.position.y * scale.y)
        data.face_uv_rotation[f] = 0.0

## Reset each face to the default world-aligned planar projection (identity).
static func reset(data: SmeshMeshData, faces: PackedInt32Array) -> void:
    ensure_uv_arrays(data)
    for f in faces:
        data.face_uv_scale[f] = Vector2.ONE
        data.face_uv_offset[f] = Vector2.ZERO
        data.face_uv_rotation[f] = 0.0

## Shift each face's texture to align its coverage to the unit tile per `mode`:
## "left"/"right" (u), "top"/"bottom" (v), or "center" (both). Keeps the current
## scale and rotation; only the offset changes.
static func justify(data: SmeshMeshData, faces: PackedInt32Array, mode: String) -> void:
    ensure_uv_arrays(data)
    var m := data.to_half_edge()
    for f in faces:
        var poly := m.face_polygon(f)
        var normal := m.face_normal[f]
        var scale := data.face_uv_scale[f]
        var rot := data.face_uv_rotation[f]
        var lo := Vector2(INF, INF)
        var hi := Vector2(-INF, -INF)
        for p in poly:
            var t := SmeshUV.transform_uv(SmeshUV.planar_uv(p, normal, 1.0), scale, rot, Vector2.ZERO)
            lo = lo.min(t)
            hi = hi.max(t)
        var off := data.face_uv_offset[f]
        match mode:
            "left": off.x = -lo.x
            "right": off.x = 1.0 - hi.x
            "top": off.y = -lo.y
            "bottom": off.y = 1.0 - hi.y
            "center": off = Vector2(0.5, 0.5) - (lo + (hi - lo) * 0.5)
        data.face_uv_offset[f] = off

## Make sure the per-face UV arrays are sized to the face count, filling with
## identity. Heals data created before per-face UVs existed (the arrays would
## be empty), so edits don't silently drop on out-of-bounds writes.
static func ensure_uv_arrays(data: SmeshMeshData) -> void:
    var n := data.face_material_slot.size()
    if data.face_uv_scale.size() == n:
        return
    var s := PackedVector2Array()
    var o := PackedVector2Array()
    var r := PackedFloat32Array()
    for i in range(n):
        s.append(Vector2.ONE)
        o.append(Vector2.ZERO)
        r.append(0.0)
    data.face_uv_scale = s
    data.face_uv_offset = o
    data.face_uv_rotation = r
