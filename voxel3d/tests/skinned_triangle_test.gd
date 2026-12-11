extends RefCounted
# Exact triangle SAT after a conservative AABB broad phase. The old X-axis
# gap is still reported; a negative projection is not a collision proof.
const EPS := 0.0000001

static func separates(a: PackedVector3Array, b: PackedVector3Array, axis: Vector3) -> bool:
	var n2 := axis.length_squared()
	if n2<1e-16: return false
	var x0 := a[0].dot(axis)
	var x1 := x0
	var y0 := b[0].dot(axis)
	var y1 := y0
	for i in range(1,3):
		var x := a[i].dot(axis)
		var y := b[i].dot(axis)
		x0=minf(x0,x); x1=maxf(x1,x)
		y0=minf(y0,y); y1=maxf(y1,y)
	var eps := EPS*sqrt(n2)
	return x1<y0-eps or y1<x0-eps

static func intersect(a: PackedVector3Array,b: PackedVector3Array) -> bool:
	var ea := [a[1]-a[0],a[2]-a[1],a[0]-a[2]]
	var eb := [b[1]-b[0],b[2]-b[1],b[0]-b[2]]
	var na: Vector3=ea[0].cross(ea[1])
	var nb: Vector3=eb[0].cross(eb[1])
	if separates(a,b,na) or separates(a,b,nb): return false
	for x: Vector3 in ea:
		# Coplanar triangles require in-plane edge perpendiculars too.
		if separates(a,b,na.cross(x)): return false
		for y: Vector3 in eb:
			if separates(a,b,x.cross(y)): return false
	for y: Vector3 in eb:
		if separates(a,b,nb.cross(y)): return false
	return true

static func triangles(vertices: PackedVector3Array) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array]=[]
	for i in range(0,vertices.size(),4):
		out.append(PackedVector3Array([vertices[i],vertices[i+2],vertices[i+1]]))
		out.append(PackedVector3Array([vertices[i],vertices[i+3],vertices[i+2]]))
	return out

static func bounds(t: PackedVector3Array) -> AABB:
	var low := t[0].min(t[1]).min(t[2])
	var high := t[0].max(t[1]).max(t[2])
	return AABB(low-Vector3.ONE*EPS,high-low+Vector3.ONE*(2.0*EPS))

static func hit(left: PackedVector3Array,right: PackedVector3Array) -> bool:
	var a := triangles(left)
	var b := triangles(right)
	var bb: Array[AABB]=[]
	for t in b: bb.append(bounds(t))
	for t in a:
		var ab := bounds(t)
		for j in range(b.size()):
			if ab.intersects(bb[j]) and intersect(t,b[j]): return true
	return false

static func fixtures() -> bool:
	var a := PackedVector3Array([Vector3.ZERO,Vector3.RIGHT,Vector3.UP])
	var cross := PackedVector3Array([Vector3(0.2,0.2,-1),Vector3(0.2,0.2,1),Vector3(0.7,0.2,0)])
	var parallel := PackedVector3Array([Vector3(0,0,0.1),Vector3(1,0,0.1),Vector3(0,1,0.1)])
	var overlap := PackedVector3Array([Vector3(0.1,0.1,0),Vector3(0.4,0.1,0),Vector3(0.1,0.4,0)])
	var separate := PackedVector3Array([Vector3(0.6,0.6,0),Vector3(1,0.6,0),Vector3(0.6,1,0)])
	return intersect(a,cross) and not intersect(a,parallel) and intersect(a,overlap) and not intersect(a,separate)
