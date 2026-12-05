extends RefCounted
## World-space 3D crowns built from small intersecting foliage clusters. No billboards.
## All card geometry is batched into one cached ArrayMesh and one cutout material.
static var cache: Dictionary = {}
static var leaf_material: StandardMaterial3D
static func material() -> StandardMaterial3D:
	if leaf_material == null:
		leaf_material=StandardMaterial3D.new()
		leaf_material.albedo_texture=preload("res://voxel3d/broadleaf_card.png")
		leaf_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		leaf_material.alpha_scissor_threshold=0.5
		leaf_material.cull_mode=BaseMaterial3D.CULL_DISABLED
		leaf_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		leaf_material.roughness=1.0
		leaf_material.vertex_color_use_as_albedo=true
		leaf_material.albedo_color=Color(0.85,0.89,0.82)
	return leaf_material

static func crown_mesh() -> ArrayMesh:
	if cache.has("oak_crown"): return cache["oak_crown"]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Individual rounded branch-tip lobes, not rings of roof-like surfaces.
	var centers: Array[Vector3]=[Vector3(-0.76,2.20,0.20),Vector3(0.72,2.38,-0.37),Vector3(0.30,2.33,0.72),Vector3(-0.34,2.52,-0.69),Vector3(-0.35,2.96,0.11),Vector3(0.43,2.87,0.02)]
	var sizes: Array[float]=[0.93,0.95,0.82,0.87,0.87,0.77]
	for lobe:int in range(centers.size()):
		var c:=centers[lobe]
		var size:=sizes[lobe]
		for j:int in range(4):
			var a:=TAU*float(j)/4.0+float(lobe)*1.41+0.23
			var radial:=Vector3(cos(a),0,sin(a))
			var right:=Vector3(-sin(a),0,cos(a))
			var center:=c+radial*size*0.24+Vector3.UP*size*(0.09*sin(a*2.0+lobe)-0.02)
			var up:=(-radial+Vector3.UP*(1.35+0.48*sin(a*2.0+lobe))).normalized()
			var shade:=0.89+0.065*sin(a+lobe)+0.035*float(lobe>=4)
			compact_card(st,center,size*1.20,size*1.35,right,up,Color(shade,shade,shade),j%2==1)
		# Small oblique cap closes the lobe instead of spanning the whole tree.
		var a:=float(lobe)*2.39996
		var r:=Vector3(cos(a),0,sin(a))
		var u:=Vector3(-sin(a),0.35,cos(a)).normalized()
		compact_card(st,c+Vector3.UP*size*0.38,size*1.10,size*1.10,r,u,Color(0.97,0.97,0.97),lobe%2==1)
	var mesh:=st.commit()
	mesh.surface_set_material(0,material())
	cache["oak_crown"]=mesh
	return mesh

## Two-triangle card approximates the original bowed surface using its area-average offset.
static func compact_card(st: SurfaceTool,center: Vector3,w: float,h: float,right: Vector3,up: Vector3,tint: Color,flip: bool)->void:
	var r:=right.normalized()
	var u:=up.normalized()
	var n:=r.cross(u).normalized()
	var reverse_winding:=n.y<0.0
	if reverse_winding: n=-n
	var c:=center+n*w*0.115
	var verts: Array[Vector3]=[c-r*w*0.5+u*h*0.5,c+r*w*0.5+u*h*0.5,c+r*w*0.5-u*h*0.5,c-r*w*0.5-u*h*0.5]
	var coords: Array[Vector2]=[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
	for k:int in ([0,2,1,0,3,2] if reverse_winding else [0,1,2,0,2,3]):
		st.set_uv(Vector2(1.0-coords[k].x if flip else coords[k].x,coords[k].y))
		st.set_color(tint)
		var outward:=(verts[k]-Vector3(0,2.35,0))/Vector3(1.8,1.2,1.8)
		st.set_normal((outward.normalized()*0.60+Vector3.UP*0.85).normalized())
		st.add_vertex(verts[k])

static func quad(st: SurfaceTool,center: Vector3,w: float,h: float,right: Vector3,up: Vector3,tint: Color,flip: bool)->void:
	var r:=right.normalized()*w*0.5
	var u:=up.normalized()*h*0.5
	var corners: Array[Vector3]=[center-r+u,center+r+u,center+r-u,center-r-u]
	var uv: Array[Vector2]=[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)]
	for i: int in [0,1,2,0,2,3]:
		st.set_uv(Vector2(1.0-uv[i].x,uv[i].y) if flip else uv[i])
		st.set_color(tint)
		# Upward-biased normals reduce harsh changes across the artificial planes.
		st.set_normal(Vector3(0.15,0.96,0.15).normalized())
		st.add_vertex(corners[i])

static func instance(parent: Node3D)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name="OakCrown"
	node.mesh=crown_mesh()
	node.set_meta("foliage_cards",true)
	parent.add_child(node)
	return node

static func trunk_mesh(bark_uv_scale: float=0.5) -> ArrayMesh:
	var key:="oak_trunk_%.3f"%bark_uv_scale
	if cache.has(key): return cache[key]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Horizontal square rings preserve the voxel-like profile and keep the foot flush.
	var centers: Array[Vector3]=[Vector3.ZERO,Vector3(-0.012,0.20,0.008),Vector3(0.006,1.05,-0.015),Vector3(-0.035,2.44,-0.06)]
	var half_widths: Array[float]=[0.125,0.110,0.088,0.035]
	oak_voxel_shaft(st,centers,half_widths,Color("#715741"))
	# Branch tips end inside the foliage; triangular tapered geometry is sufficient.
	oak_branch(st,Vector3(0.025,0.94,0),Vector3(-0.65,1.93,0.17),0.091,Color("#6f543c"))
	oak_branch(st,Vector3(-0.035,1.58,-0.035),Vector3(0.70,2.12,-0.33),0.071,Color("#765943"))
	oak_branch(st,Vector3(0,1.33,0),Vector3(0.25,2.10,0.57),0.068,Color("#674c37"))
	st.generate_normals()
	var mesh:=st.commit()
	var bark:=ShaderMaterial.new()
	bark.shader=preload("res://voxel3d/bark.gdshader")
	bark.set_shader_parameter("bark_detail",preload("res://voxel3d/bark_detail.png"))
	bark.set_shader_parameter("detail_strength",1.0)
	mesh.surface_set_material(0,bark)
	bark.set_shader_parameter("bark_uv_scale",bark_uv_scale)
	cache[key]=mesh
	return mesh

## Four planar sides, four level rings. No inclined ground cap or flared roots.
static func oak_voxel_shaft(st:SurfaceTool,centers:Array[Vector3],half_widths:Array[float],color:Color)->void:
	var corners: Array[Vector3]=[Vector3(1,0,1),Vector3(1,0,-1),Vector3(-1,0,-1),Vector3(-1,0,1)]
	var rings: Array[PackedVector3Array]=[]
	for i:int in range(centers.size()):
		var ring:=PackedVector3Array()
		for corner:Vector3 in corners: ring.append(centers[i]+corner*half_widths[i])
		rings.append(ring)
	for side:int in range(4):
		# Per-side smoothing only: crisp voxel corners, no visible diagonal on each face.
		st.set_smooth_group(side+1)
		var j:=(side+1)%4
		var tint:=color.lightened(0.045) if side%2==0 else color.darkened(0.045)
		for i:int in range(rings.size()-1):
			var u0:=float(side)/4.0
			var u1:=float(side+1)/4.0
			var v0:=centers[i].y/0.90
			var v1:=centers[i+1].y/0.90
			var vertices:Array[Vector3]=[rings[i][side],rings[i+1][side],rings[i+1][j],rings[i][side],rings[i+1][j],rings[i][j]]
			var uvs:Array[Vector2]=[Vector2(u0,v0),Vector2(u0,v1),Vector2(u1,v1),Vector2(u0,v0),Vector2(u1,v1),Vector2(u1,v0)]
			for k:int in range(6):
				st.set_uv(uvs[k])
				st.set_color(tint)
				st.add_vertex(vertices[k])
	st.set_smooth_group(-1)
	for side:int in range(1,3):
		for v:Vector3 in [rings[0][0],rings[0][side],rings[0][side+1],rings[-1][0],rings[-1][side+1],rings[-1][side]]:
			st.set_uv(Vector2(v.x,v.z)/0.90)
			st.set_color(color)
			st.add_vertex(v)
	st.set_smooth_group(0)

static func oak_branch(st:SurfaceTool,start:Vector3,tip:Vector3,radius:float,color:Color)->void:
	var axis:=(tip-start).normalized()
	var x:=axis.cross(Vector3.BACK).normalized()
	var z:=axis.cross(x).normalized()
	var ring: Array[Vector3]=[]
	for j:int in range(3):
		var a:=TAU*float(j)/3.0
		ring.append(start+(x*cos(a)+z*sin(a))*radius)
	for j:int in range(3):
		var k:=(j+1)%3
		var vertices: Array[Vector3]=[ring[j],tip,ring[k]]
		var uvs: Array[Vector2]=[Vector2(float(j)/3.0,0),Vector2((float(j)+0.5)/3.0,start.distance_to(tip)/0.90),Vector2(float(j+1)/3.0,0)]
		for i:int in range(3):
			st.set_uv(uvs[i])
			st.set_color(color)
			st.add_vertex(vertices[i])

static func taper(st: SurfaceTool,points: Array[Vector3],radii: Array[float],sides:int,color:Color)->void:
	var rings: Array[PackedVector3Array]=[]
	var axis: Vector3=(points[-1]-points[0]).normalized()
	var x:Vector3=axis.cross(Vector3.BACK).normalized()
	var z:Vector3=axis.cross(x).normalized()
	for i:int in range(points.size()):
		var ring:=PackedVector3Array()
		for side:int in range(sides):
			var angle:=TAU*float(side)/float(sides)
			ring.append(points[i]+(x*cos(angle)+z*sin(angle))*radii[i])
		rings.append(ring)
	var distances: Array[float]=[0.0]
	for i:int in range(1,points.size()):
		distances.append(distances[-1]+points[i].distance_to(points[i-1]))
	for i:int in range(rings.size()-1):
		for side:int in range(sides):
			var j:= (side+1)%sides
			var tint:=color.lightened(0.075) if side%3==0 else color.darkened(0.08 if side%3==1 else 0.0)
			# One seamless wrap around each trunk/branch; constant vertical scale.
			var u0:=float(side)/float(sides)
			var u1:=float(side+1)/float(sides)
			var v0:=distances[i]/0.90
			var v1:=distances[i+1]/0.90
			var coords: Array[Vector2]=[Vector2(u0,v0),Vector2(u0,v1),Vector2(u1,v1),Vector2(u0,v0),Vector2(u1,v1),Vector2(u1,v0)]
			var verts: Array[Vector3]=[rings[i][side],rings[i+1][side],rings[i+1][j],rings[i][side],rings[i+1][j],rings[i][j]]
			for k:int in range(6):
				st.set_uv(coords[k])
				st.set_color(tint)
				st.add_vertex(verts[k])
	# End caps close the mesh, including for shadow casting.
	for side:int in range(1,sides-1):
		for v:Vector3 in [rings[0][0],rings[0][side],rings[0][side+1],rings[-1][0],rings[-1][side+1],rings[-1][side]]:
			st.set_uv(Vector2(v.x,v.z)/0.90)
			st.set_color(color)
			st.add_vertex(v)

static func trunk(parent: Node3D,bark_uv_scale: float=0.5)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name="OakTrunk"
	node.mesh=trunk_mesh(bark_uv_scale)
	parent.add_child(node)
	return node

## Test actual planes, not the oversized 3D AABB of crossing foliage cards.
static func occludes(node: MeshInstance3D,focus:Vector3,camera:Vector3)->bool:
	var verts:PackedVector3Array=node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var a:=node.to_local(focus)
	var b:=node.to_local(camera)
	if node.name=="OakCrown":
		var bounds:=node.get_aabb().grow(0.18)
		if bounds.intersects_segment(a,b)==null: return false
		var side:=(b-a).cross(Vector3.UP).normalized()*0.18
		for shift:Vector3 in [Vector3.ZERO,side,-side,Vector3.UP*0.18]:
			for i:int in range(0,verts.size(),3):
				if Geometry3D.segment_intersects_triangle(a+shift,b+shift,verts[i],verts[i+1],verts[i+2])!=null: return true
		return false
	for i:int in range(0,verts.size(),6):
		var center:Vector3=(verts[i]+verts[i+2])*0.5
		var r:Vector3=(verts[i+1]-verts[i])*0.5
		var u:Vector3=(verts[i]-verts[i+5])*0.5
		var n:Vector3=r.cross(u).normalized()
		var hit:Variant=Plane(n,center).intersects_segment(a,b)
		if hit==null: continue
		var d:Vector3=hit-center
		# Solve coordinates even for slightly skewed support cards.
		var rr:float=r.dot(r)
		var uu:float=u.dot(u)
		var ru:float=r.dot(u)
		var det:float=rr*uu-ru*ru
		if det<=0.00001: continue
		var x:float=(d.dot(r)*uu-d.dot(u)*ru)/det
		var y:float=(d.dot(u)*rr-d.dot(r)*ru)/det
		if absf(x)<=1.0+0.18/r.length() and absf(y)<=1.0+0.18/u.length(): return true
	return false

## Conifer: radial branch whorls in 3D, using the standalone needle cluster texture.
## Shared bark texture; per-scale cached material/mesh. No external model files.
static var pine_material: StandardMaterial3D
static func pine_crown_mesh() -> ArrayMesh:
	if cache.has("pine_crown"): return cache["pine_crown"]
	if pine_material==null:
		pine_material=StandardMaterial3D.new()
		pine_material.albedo_texture=preload("res://voxel3d/pine_card.png")
		pine_material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		pine_material.alpha_scissor_threshold=0.5
		pine_material.cull_mode=BaseMaterial3D.CULL_DISABLED
		pine_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		pine_material.roughness=1.0
		pine_material.vertex_color_use_as_albedo=true
		pine_material.albedo_color=Color(0.79,0.84,0.76)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four radial tiers, each with four sloping cards. Stagger tier azimuths.
	var heights: Array[float]=[1.38,2.10,2.73,3.30]
	var radii: Array[float]=[1.42,1.11,0.79,0.49]
	for tier: int in range(4):
		var radius:=radii[tier]
		for branch: int in range(4):
			var angle:=TAU*float(branch)/4.0+float(tier)*0.71
			var radial:=Vector3(cos(angle),0,sin(angle))
			var right:=Vector3(-sin(angle),0,cos(angle))
			var inward:=(-radial+Vector3.UP*0.60).normalized()
			var center:=radial*radius*0.40+Vector3.UP*(heights[tier]+0.035*sin(angle*3.0))
			quad(st,center,radius*1.32,radius*1.53,right,inward,Color(0.84+0.045*tier,0.86+0.035*tier,0.84+0.035*tier),branch%2==1)
	# Three oblique tip clusters converge toward the leader, rather than an upright cross.
	for j:int in range(3):
		var angle:=0.31+TAU*float(j)/3.0
		var radial:=Vector3(cos(angle),0,sin(angle))
		var right:=Vector3(-sin(angle),0,cos(angle))
		var inward:=(-radial+Vector3.UP*1.65).normalized()
		quad(st,radial*0.15+Vector3.UP*3.67,0.53,0.85,right,inward,Color.WHITE,j%2==1)
	var mesh:=st.commit()
	mesh.surface_set_material(0,pine_material)
	cache["pine_crown"]=mesh
	return mesh

static func pine_trunk_mesh(bark_uv_scale: float=0.5) -> ArrayMesh:
	var k:="pine_trunk_%.3f"%bark_uv_scale
	if cache.has(k): return cache[k]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[Vector3]=[Vector3.ZERO,Vector3(-0.018,0.22,0.01),Vector3(0.025,1.42,0),Vector3(-0.02,2.62,-0.018),Vector3(0.012,3.49,0.012)]
	var radii: Array[float]=[0.205,0.143,0.108,0.067,0.022]
	taper(st,rings,radii,6,Color("#78583c"))
	st.generate_normals()
	var mesh:=st.commit()
	var bark:=ShaderMaterial.new()
	bark.shader=preload("res://voxel3d/bark.gdshader")
	bark.set_shader_parameter("bark_detail",preload("res://voxel3d/bark_detail.png"))
	bark.set_shader_parameter("detail_strength",1.0)
	bark.set_shader_parameter("bark_uv_scale",bark_uv_scale)
	mesh.surface_set_material(0,bark)
	cache[k]=mesh
	return mesh

static func pine_trunk(parent: Node3D,bark_uv_scale: float=0.5)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name="PineTrunk"
	node.mesh=pine_trunk_mesh(bark_uv_scale)
	parent.add_child(node)
	return node

static func pine_crown(parent: Node3D)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name="PineCrown"
	node.mesh=pine_crown_mesh()
	node.set_meta("foliage_cards",true)
	parent.add_child(node)
	return node
