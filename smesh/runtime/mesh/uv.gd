@tool
class_name SmeshUV
extends RefCounted

## World-aligned planar UV for a position on a face with the given normal.
## Projects onto the world plane perpendicular to the normal's dominant axis,
## scaled by `scale` (UV units per world meter -> texture tiles every 1/scale m).
static func planar_uv(pos: Vector3, normal: Vector3, scale: float) -> Vector2:
    var n := normal.abs()
    var u: Vector3
    var v: Vector3
    if n.x >= n.y and n.x >= n.z:
        u = Vector3(0, 0, 1)   # X-facing: u = Z, v = Y
        v = Vector3(0, 1, 0)
    elif n.y >= n.x and n.y >= n.z:
        u = Vector3(1, 0, 0)   # Y-facing: u = X, v = Z
        v = Vector3(0, 0, 1)
    else:
        u = Vector3(1, 0, 0)   # Z-facing: u = X, v = Y
        v = Vector3(0, 1, 0)
    return Vector2(pos.dot(u), pos.dot(v)) * scale

## Apply a per-face UV transform to a base UV: scale (component-wise), then
## rotate (radians, CCW), then shift.
static func transform_uv(base: Vector2, scale: Vector2, rotation: float, offset: Vector2) -> Vector2:
    var s := Vector2(base.x * scale.x, base.y * scale.y)
    return s.rotated(rotation) + offset
