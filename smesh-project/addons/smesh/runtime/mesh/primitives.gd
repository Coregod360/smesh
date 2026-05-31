class_name SmeshPrimitives
extends RefCounted

## Build an axis-aligned box centered on the origin with the given full size.
## All faces are wound CCW so normals point outward.
static func build_block(size: Vector3) -> HalfEdgeMesh:
    var h := size * 0.5
    var m := HalfEdgeMesh.new()
    # 8 corners. Index bit pattern: x = bit0, y = bit1, z = bit2.
    var v := []
    for zi in [-1, 1]:
        for yi in [-1, 1]:
            for xi in [-1, 1]:
                v.append(m.add_vertex(Vector3(xi * h.x, yi * h.y, zi * h.z)))
    # Corner lookup: c(x,y,z) with x,y,z in {0,1}.
    var c := func(x: int, y: int, z: int) -> int:
        return v[x + y * 2 + z * 4]
    # Six faces, each CCW seen from outside.
    # -X face (x=0): normal -X
    m.add_face([c.call(0,0,0), c.call(0,0,1), c.call(0,1,1), c.call(0,1,0)])
    # +X face (x=1): normal +X
    m.add_face([c.call(1,0,0), c.call(1,1,0), c.call(1,1,1), c.call(1,0,1)])
    # -Y face (y=0): normal -Y
    m.add_face([c.call(0,0,0), c.call(1,0,0), c.call(1,0,1), c.call(0,0,1)])
    # +Y face (y=1): normal +Y
    m.add_face([c.call(0,1,0), c.call(0,1,1), c.call(1,1,1), c.call(1,1,0)])
    # -Z face (z=0): normal -Z
    m.add_face([c.call(0,0,0), c.call(0,1,0), c.call(1,1,0), c.call(1,0,0)])
    # +Z face (z=1): normal +Z
    m.add_face([c.call(0,0,1), c.call(1,0,1), c.call(1,1,1), c.call(0,1,1)])
    m.build_twins()
    m.compute_normals()
    m.params = {"type": "block", "size": size}
    return m

## Add each face (an array of vertex indices) to the mesh, reversing any whose
## tentative normal points toward the solid's interior so all normals end up
## pointing outward. The interior reference is the average of all vertices,
## which is strictly inside any convex solid; this also guarantees a consistent
## manifold orientation, so build_twins() pairs every interior edge.
## All vertices must be added before calling.
static func _add_faces_outward(m: HalfEdgeMesh, faces: Array) -> void:
    var center := Vector3.ZERO
    for p in m.vertex_position:
        center += p
    center /= m.vertex_count()
    for fv in faces:
        var verts: Array = fv.duplicate()
        var nrm := _polygon_normal(m, verts)
        var c := _polygon_centroid(m, verts)
        if nrm.dot(c - center) < 0.0:
            verts.reverse()
        m.add_face(verts)
    m.build_twins()
    m.compute_normals()

static func _polygon_normal(m: HalfEdgeMesh, verts: Array) -> Vector3:
    var n := Vector3.ZERO
    var count := verts.size()
    for i in range(count):
        var cur: Vector3 = m.vertex_position[verts[i]]
        var nxt: Vector3 = m.vertex_position[verts[(i + 1) % count]]
        n.x += (cur.y - nxt.y) * (cur.z + nxt.z)
        n.y += (cur.z - nxt.z) * (cur.x + nxt.x)
        n.z += (cur.x - nxt.x) * (cur.y + nxt.y)
    return n

static func _polygon_centroid(m: HalfEdgeMesh, verts: Array) -> Vector3:
    var s := Vector3.ZERO
    for vi in verts:
        s += m.vertex_position[vi]
    return s / verts.size()

## A right-triangular prism (ramp): full height at +Z, zero at -Z.
static func build_wedge(size: Vector3) -> HalfEdgeMesh:
    var h := size * 0.5
    var m := HalfEdgeMesh.new()
    var p0 := m.add_vertex(Vector3(-h.x, -h.y, -h.z))
    var p1 := m.add_vertex(Vector3( h.x, -h.y, -h.z))
    var p2 := m.add_vertex(Vector3( h.x, -h.y,  h.z))
    var p3 := m.add_vertex(Vector3(-h.x, -h.y,  h.z))
    var p4 := m.add_vertex(Vector3(-h.x,  h.y,  h.z))
    var p5 := m.add_vertex(Vector3( h.x,  h.y,  h.z))
    var faces := [
        [p0, p1, p2, p3],   # bottom (-Y)
        [p3, p2, p5, p4],   # back wall (+Z)
        [p0, p1, p5, p4],   # sloped top
        [p0, p3, p4],       # left cap (-X)
        [p1, p2, p5],       # right cap (+X)
    ]
    _add_faces_outward(m, faces)
    m.params = {"type": "wedge", "size": size}
    return m

## A right circular cylinder centered on the origin, axis along Y. Caps are
## single n-gon faces (the triangulator handles them at render time).
static func build_cylinder(radius: float, height: float, segments: int) -> HalfEdgeMesh:
    var seg: int = max(3, segments)
    var hy := height * 0.5
    var m := HalfEdgeMesh.new()
    var bottom: Array[int] = []
    var top: Array[int] = []
    for i in range(seg):
        var a := TAU * float(i) / float(seg)
        var x := radius * cos(a)
        var z := radius * sin(a)
        bottom.append(m.add_vertex(Vector3(x, -hy, z)))
        top.append(m.add_vertex(Vector3(x, hy, z)))
    var faces: Array = []
    faces.append(bottom.duplicate())   # bottom cap (-Y)
    faces.append(top.duplicate())      # top cap (+Y)
    for i in range(seg):
        var j := (i + 1) % seg
        faces.append([bottom[i], bottom[j], top[j], top[i]])  # side quad
    _add_faces_outward(m, faces)
    m.params = {"type": "cylinder", "radius": radius, "height": height, "segments": seg}
    return m

## A UV sphere centered on the origin. `rings` is the number of latitude bands
## (>= 2), `segments` the number of longitude divisions (>= 3). Pole bands are
## triangles; the rest are quads.
static func build_sphere(radius: float, rings: int, segments: int) -> HalfEdgeMesh:
    var r_count: int = max(2, rings)
    var s_count: int = max(3, segments)
    var m := HalfEdgeMesh.new()
    var top_pole := m.add_vertex(Vector3(0, radius, 0))
    var bottom_pole := m.add_vertex(Vector3(0, -radius, 0))
    # Interior latitude rings 1..r_count-1.
    var ring_verts: Array = []   # ring_verts[j-1] -> Array[int] of size s_count
    for j in range(1, r_count):
        var phi := PI * float(j) / float(r_count)
        var y := radius * cos(phi)
        var ring_r := radius * sin(phi)
        var ring: Array[int] = []
        for i in range(s_count):
            var theta := TAU * float(i) / float(s_count)
            ring.append(m.add_vertex(Vector3(ring_r * cos(theta), y, ring_r * sin(theta))))
        ring_verts.append(ring)
    var faces: Array = []
    var first_ring: Array = ring_verts[0]
    var last_ring: Array = ring_verts[r_count - 2]
    # Top cap triangles.
    for i in range(s_count):
        var j := (i + 1) % s_count
        faces.append([top_pole, first_ring[i], first_ring[j]])
    # Middle quad bands.
    for band in range(r_count - 2):
        var upper: Array = ring_verts[band]
        var lower: Array = ring_verts[band + 1]
        for i in range(s_count):
            var j := (i + 1) % s_count
            faces.append([upper[i], lower[i], lower[j], upper[j]])
    # Bottom cap triangles.
    for i in range(s_count):
        var j := (i + 1) % s_count
        faces.append([bottom_pole, last_ring[j], last_ring[i]])
    _add_faces_outward(m, faces)
    m.params = {"type": "sphere", "radius": radius, "rings": r_count, "segments": s_count}
    return m
