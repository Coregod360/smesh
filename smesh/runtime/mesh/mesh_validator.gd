class_name SmeshMeshValidator
extends RefCounted

const EPSILON := 0.000001

## Returns an array of human-readable error strings. Empty == valid.
static func validate(m: HalfEdgeMesh) -> Array:
    var errors: Array = []
    _check_twin_symmetry(m, errors)
    _check_face_cycles(m, errors)
    _check_edge_lengths(m, errors)
    return errors

static func _check_twin_symmetry(m: HalfEdgeMesh, errors: Array) -> void:
    for h in range(m.half_edge_count()):
        var t := m.he_twin[h]
        if t == -1:
            continue
        if t < 0 or t >= m.half_edge_count():
            errors.append("half-edge %d has out-of-range twin %d" % [h, t])
        elif m.he_twin[t] != h:
            errors.append("twin symmetry broken at half-edge %d (twin %d points to %d)" % [h, t, m.he_twin[t]])

static func _check_face_cycles(m: HalfEdgeMesh, errors: Array) -> void:
    for f in range(m.face_count()):
        var start := m.face_he[f]
        var h := start
        var degree := 0
        var guard := 0
        while true:
            degree += 1
            guard += 1
            if guard > 1000:
                errors.append("face %d next-cycle does not close" % f)
                break
            h = m.he_next[h]
            if h == start:
                break
        if guard <= 1000 and degree < 3:
            errors.append("face %d has degree %d (< 3)" % [f, degree])

static func _check_edge_lengths(m: HalfEdgeMesh, errors: Array) -> void:
    for h in range(m.half_edge_count()):
        var to_v := m.he_vertex[h]
        var from_v := m.he_from_vertex(h)
        if m.vertex_position[to_v].distance_to(m.vertex_position[from_v]) < EPSILON:
            errors.append("zero-length edge at half-edge %d" % h)
