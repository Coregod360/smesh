@tool
class_name SmeshLoop
extends RefCounted

## Select the edge loop containing `he` (a half-edge id). Boundary edges follow
## the hole border; interior edges follow the quad loop. Returns canonical edge
## ids (min(h, twin), or h when twin == -1).
static func select_loop(m: HalfEdgeMesh, he: int) -> PackedInt32Array:
    if m.he_twin[he] == -1:
        return boundary_loop(m, he)
    return interior_loop(m, he)

## Walk the boundary loop (twin == -1 half-edges) around a hole, starting at
## `start`. Returns the boundary half-edge ids in order.
static func boundary_loop(m: HalfEdgeMesh, start: int) -> PackedInt32Array:
    var out := PackedInt32Array()
    var h := start
    var guard := 0
    while true:
        out.append(h)
        h = _next_boundary(m, h)
        guard += 1
        if h == start or h == -1 or guard > m.half_edge_count():
            break
    return out

## The next boundary half-edge after `h` (which has twin == -1): fan around h's
## to-vertex through interior edges until the next boundary half-edge.
static func _next_boundary(m: HalfEdgeMesh, h: int) -> int:
    var e := m.he_next[h]
    var guard := 0
    while m.he_twin[e] != -1:
        e = m.he_next[m.he_twin[e]]
        guard += 1
        if guard > m.half_edge_count():
            return -1
    return e

## Walk the interior edge loop through `he`, continuing across valence-4 vertices
## and stopping at irregular ones / boundaries. Returns canonical edge ids.
static func interior_loop(m: HalfEdgeMesh, he: int) -> PackedInt32Array:
    var seen := {}
    var out := PackedInt32Array()
    seen[_canon(m, he)] = true
    out.append(_canon(m, he))
    # Forward from `he`, then backward from the far side of the start edge.
    # Start each direction at the NEXT edge so the start isn't re-processed.
    for h_start in [_next_loop(m, he), _next_loop(m, m.he_twin[he])]:
        var h: int = h_start
        var guard := 0
        while h != -1:
            var c := _canon(m, h)
            if seen.has(c):
                break
            seen[c] = true
            out.append(c)
            h = _next_loop(m, h)
            guard += 1
            if guard > m.half_edge_count():
                break
    return out

static func _canon(m: HalfEdgeMesh, h: int) -> int:
    var t := m.he_twin[h]
    return h if (t == -1 or h < t) else t

## Next loop half-edge past h's to-vertex, or -1 if the vertex isn't valence-4
## (or the pivot is a boundary). Uses next(twin(next(h))).
static func _next_loop(m: HalfEdgeMesh, h: int) -> int:
    if _vertex_valence(m, m.he_vertex[h]) != 4:
        return -1
    var nxt := m.he_next[h]
    var t := m.he_twin[nxt]
    if t == -1:
        return -1
    return m.he_next[t]

static func _vertex_valence(m: HalfEdgeMesh, v: int) -> int:
    var c := 0
    for h in range(m.half_edge_count()):
        if m.he_vertex[h] == v:
            c += 1
    return c
