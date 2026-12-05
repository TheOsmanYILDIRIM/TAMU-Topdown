extends RefCounted
## Hand-authored closed stone profiles. Keep the original voxel footprint language,
## but soften the vertical rise with a slight side-profile bulge.
static var cache: Dictionary = {}
static var material: ShaderMaterial

static func shared_material() -> ShaderMaterial:
	if material == null:
		material = ShaderMaterial.new()
		material.shader = preload("res://voxel3d/rock.gdshader")
		material.set_shader_parameter("rock_detail",load("res://voxel3d/rock_detail.png"))
	return material

static func get_mesh(kind: String) -> ArrayMesh:
	if cache.has(kind): return cache[kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"rock":
			# Low chipped pebble; small enough to stay mostly planar.
			chunk(st, [Vector2(-0.5,-0.21),Vector2(-0.22,-0.48),Vector2(0.34,-0.43),Vector2(0.52,-0.08),Vector2(0.24,0.47),Vector2(-0.38,0.39)],Vector3.ZERO,Vector3(0.60,0.38,0.48),Vector2(0.06,-0.08),0.68,false,0)
		"rock_moss":
			# Reference A: same tiered footprint, but the sides now swell very slightly before tapering in.
			terrace_bulged(st, Vector3(0,0,0), Vector3(0.99,0.45,0.87), 8, Vector2(-0.025,0.018), 0.86, 0.018, 0.055, Color("#8b847a"), true, 1)
			terrace_bulged(st, Vector3(-0.09,0.40,-0.10), Vector3(0.63,0.35,0.58), 6, Vector2(-0.035,0.022), 0.80, 0.025, 0.045, Color("#918a80"), true, 2)
			terrace(st, Vector3(0.43,0,0.36), Vector3(0.24,0.16,0.22), 4, Vector2(-0.01,0.0),0.81,0.014,Color("#8d867c"),false,3)
		"rock_large":
			# Reference B: preserve the stacked chunky silhouette, but bow the two tall masses in side view.
			terrace_bulged(st, Vector3(-0.16,0,-0.16),Vector3(0.82,1.12,0.79),6,Vector2(-0.045,-0.02),0.78,0.035,0.060,Color("#8c857b"),true,4)
			terrace_bulged(st, Vector3(0.30,0,-0.035),Vector3(0.69,0.76,0.82),6,Vector2(-0.025,-0.035),0.83,0.023,0.050,Color("#817c74"),true,5)
			terrace(st, Vector3(-0.38,0,0.24),Vector3(0.60,0.53,0.63),6,Vector2(0.025,-0.035),0.82,0.024,Color("#898279"),true,6)
			terrace(st, Vector3(0.06,0,0.40),Vector3(0.68,0.30,0.49),4,Vector2(-0.02,-0.025),0.87,0.018,Color("#8e877e"),true,7)
		_:
			push_error("Unknown rock type: "+kind)
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0,shared_material())
	cache[kind]=mesh
	return mesh

# Original two-ring profile: broad planar faces.
static func terrace(st: SurfaceTool, origin: Vector3, size: Vector3, sides: int, shift: Vector2, taper: float, slope: float, tint: Color, moss: bool, salt: int) -> void:
	var outline: Array[Vector2]=get_outline(sides)
	var lower:=PackedVector3Array()
	var upper:=PackedVector3Array()
	for p: Vector2 in outline:
		lower.append(origin+Vector3(p.x*size.x,0,p.y*size.z))
		upper.append(origin+Vector3((p.x*taper+shift.x)*size.x,size.y+slope*(p.x-p.y),(p.y*taper+shift.y)*size.z))
	var center:=origin+Vector3.UP*size.y*0.5
	for i: int in range(sides):
		var j: int=(i+1)%sides
		var panel:=tint.darkened(0.025+0.045*(0.5+0.5*sin(float(i*7+salt))))
		triangle(st,lower[i],lower[j],upper[j],center,panel,moss,salt,size.y,origin.y)
		triangle(st,lower[i],upper[j],upper[i],center,panel,moss,salt,size.y,origin.y)
	for i: int in range(1,sides-1):
		triangle(st,lower[0],lower[i],lower[i+1],center,tint.darkened(0.10),false,salt,size.y,origin.y)
		triangle(st,upper[0],upper[i],upper[i+1],center,tint.lightened(0.035),moss,salt,size.y,origin.y)

# Same footprint logic, but adds one middle ring that bulges slightly outward.
static func terrace_bulged(st: SurfaceTool, origin: Vector3, size: Vector3, sides: int, shift: Vector2, taper: float, slope: float, bulge: float, tint: Color, moss: bool, salt: int) -> void:
	var outline: Array[Vector2]=get_outline(sides)
	var lower:=PackedVector3Array()
	var mid:=PackedVector3Array()
	var upper:=PackedVector3Array()
	var center:=origin+Vector3.UP*size.y*0.53
	var bulge_radius:=minf(size.x,size.z)*bulge
	for p: Vector2 in outline:
		var low:=origin+Vector3(p.x*size.x,0,p.y*size.z)
		var high:=origin+Vector3((p.x*taper+shift.x)*size.x,size.y+slope*(p.x-p.y),(p.y*taper+shift.y)*size.z)
		var outward:=Vector3(p.x,0,p.y).normalized()
		var mid_pos:=low.lerp(high,0.56) + outward*bulge_radius
		mid_pos.y = origin.y + size.y*0.58 + slope*(p.x-p.y)*0.45
		lower.append(low)
		mid.append(mid_pos)
		upper.append(high)
	for ring_idx: int in range(2):
		var a_ring:PackedVector3Array = lower if ring_idx==0 else mid
		var b_ring:PackedVector3Array = mid if ring_idx==0 else upper
		for i: int in range(sides):
			var j: int=(i+1)%sides
			var panel:=tint.darkened(0.025+0.045*(0.5+0.5*sin(float(i*7+salt+ring_idx*11))))
			triangle(st,a_ring[i],a_ring[j],b_ring[j],center,panel,moss,salt,size.y,origin.y)
			triangle(st,a_ring[i],b_ring[j],b_ring[i],center,panel,moss,salt,size.y,origin.y)
	for i: int in range(1,sides-1):
		triangle(st,lower[0],lower[i],lower[i+1],center,tint.darkened(0.10),false,salt,size.y,origin.y)
		triangle(st,upper[0],upper[i],upper[i+1],center,tint.lightened(0.035),moss,salt,size.y,origin.y)

static func get_outline(sides: int) -> Array[Vector2]:
	var outline: Array[Vector2]=[]
	match sides:
		4: outline.assign([Vector2(-0.50,-0.48),Vector2(0.48,-0.49),Vector2(0.50,0.46),Vector2(-0.48,0.50)])
		6: outline.assign([Vector2(-0.50,-0.35),Vector2(-0.32,-0.50),Vector2(0.46,-0.47),Vector2(0.50,0.32),Vector2(0.32,0.50),Vector2(-0.49,0.47)])
		8: outline.assign([Vector2(-0.50,-0.30),Vector2(-0.34,-0.50),Vector2(0.33,-0.48),Vector2(0.50,-0.28),Vector2(0.48,0.33),Vector2(0.31,0.50),Vector2(-0.32,0.48),Vector2(-0.50,0.32)])
	return outline

static func chunk(st: SurfaceTool, outline: Array, origin: Vector3, size: Vector3, top_shift: Vector2, top_scale: float, moss: bool, salt: int) -> void:
	var rings: Array[PackedVector3Array]=[]
	var n: int=outline.size()
	for row: int in range(3):
		var ring := PackedVector3Array()
		for i: int in range(n):
			var p: Vector2=outline[i]
			var r := 0.87 if row==0 else (1.0 if row==1 else top_scale)
			var shift := top_shift if row==2 else Vector2.ZERO
			var h := 0.0 if row==0 else (0.32+0.09*sin(float(i*3+salt)) if row==1 else 0.87+0.10*cos(float(i*2+salt)))
			ring.append(origin+Vector3((p.x*r+shift.x)*size.x,h*size.y,(p.y*r+shift.y)*size.z))
		rings.append(ring)
	var center:=origin+Vector3.UP*size.y*0.43
	for row: int in range(2):
		for i: int in range(n):
			var j: int=(i+1)%n
			var a: Vector3=rings[row][i]
			var b: Vector3=rings[row][j]
			var c: Vector3=rings[row+1][j]
			var d: Vector3=rings[row+1][i]
			var tint:=Color("#70756e").lerp(Color("#898d85"),0.25+0.20*sin(float(i*4+salt)))
			triangle(st,a,b,c,center,tint,moss,salt,size.y,origin.y)
			triangle(st,a,c,d,center,tint,moss,salt,size.y,origin.y)
	for i: int in range(1,n-1):
		triangle(st,rings[0][0],rings[0][i],rings[0][i+1],center,Color("#60655f"),false,salt,size.y,origin.y)
		triangle(st,rings[2][0],rings[2][i],rings[2][i+1],center,Color("#7c827a"),moss,salt,size.y,origin.y)

static func triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,center: Vector3,tint: Color,moss: bool,_salt: int,height: float,base_y: float) -> void:
	var normal := (c-a).cross(b-a).normalized()
	if normal.dot((a+b+c)/3.0-center)<0.0:
		var swap:=b
		b=c
		c=swap
		normal=-normal
	var axis := Vector3.UP if absf(normal.y)<0.85 else Vector3.RIGHT
	var u := axis.cross(normal).normalized()
	var v := normal.cross(u).normalized()
	for p: Vector3 in [a,b,c]:
		var color := tint
		color.a=0.0
		if moss:
			color.a=clampf((p.y-base_y)/height,0.0,1.0)
		st.set_normal(normal)
		st.set_color(color)
		st.set_uv(Vector2(p.dot(u),p.dot(v))/0.72)
		st.add_vertex(p)
