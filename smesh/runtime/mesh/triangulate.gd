class_name SmeshTriangulate
extends RefCounted

## Ear-clip a simple (possibly concave, possibly non-planar) polygon into
## triangles. Returns indices INTO the supplied `poly` array, three per
## triangle. `normal` orients the projection so winding is consistent.
static func triangulate_face(poly: PackedVector3Array, normal: Vector3) -> PackedInt32Array:
    var n := poly.size()
    var out := PackedInt32Array()
    if n < 3:
        return out
    if n == 3:
        out.append_array([0, 1, 2])
        return out

    # Project to 2D using an orthonormal basis perpendicular to the normal.
    var u := normal.cross(Vector3.UP)
    if u.length() < 0.0001:
        u = normal.cross(Vector3.RIGHT)
    u = u.normalized()
    var w := normal.cross(u).normalized()
    var p2 := PackedVector2Array()
    for i in range(n):
        p2.append(Vector2(poly[i].dot(u), poly[i].dot(w)))

    # Working list of original indices.
    var remaining: Array[int] = []
    for i in range(n):
        remaining.append(i)

    # Ensure CCW in 2D so the convex/ear test below is consistent.
    if _signed_area_2d(p2, remaining) < 0.0:
        remaining.reverse()

    var guard := 0
    while remaining.size() > 3:
        guard += 1
        if guard > n * n + 10:
            # Fallback: fan the remainder rather than loop forever.
            for k in range(1, remaining.size() - 1):
                out.append_array([remaining[0], remaining[k], remaining[k + 1]])
            return out
        var ear_found := false
        var count := remaining.size()
        for i in range(count):
            var i_prev: int = remaining[(i - 1 + count) % count]
            var i_cur: int = remaining[i]
            var i_next: int = remaining[(i + 1) % count]
            if _is_ear(p2, remaining, i_prev, i_cur, i_next):
                out.append_array([i_prev, i_cur, i_next])
                remaining.remove_at(i)
                ear_found = true
                break
        if not ear_found:
            # Degenerate; fan the remainder.
            for k in range(1, remaining.size() - 1):
                out.append_array([remaining[0], remaining[k], remaining[k + 1]])
            return out
    out.append_array([remaining[0], remaining[1], remaining[2]])
    return out

static func _signed_area_2d(p2: PackedVector2Array, ring: Array) -> float:
    var a := 0.0
    var m := ring.size()
    for i in range(m):
        var cur: Vector2 = p2[ring[i]]
        var nxt: Vector2 = p2[ring[(i + 1) % m]]
        a += cur.x * nxt.y - nxt.x * cur.y
    return a * 0.5

static func _is_ear(p2: PackedVector2Array, ring: Array, a: int, b: int, c: int) -> bool:
    var pa := p2[a]
    var pb := p2[b]
    var pc := p2[c]
    # Convex corner test (CCW): cross product must be positive.
    if (pb - pa).cross(pc - pa) <= 0.0:
        return false
    # No other vertex may lie inside triangle (a, b, c).
    for idx in ring:
        if idx == a or idx == b or idx == c:
            continue
        if _point_in_tri(p2[idx], pa, pb, pc):
            return false
    return true

static func _point_in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
    var d1 := (p - b).cross(a - b)
    var d2 := (p - c).cross(b - c)
    var d3 := (p - a).cross(c - a)
    var has_neg := d1 < 0.0 or d2 < 0.0 or d3 < 0.0
    var has_pos := d1 > 0.0 or d2 > 0.0 or d3 > 0.0
    return not (has_neg and has_pos)
