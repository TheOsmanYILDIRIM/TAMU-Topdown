extends RefCounted
class_name TamuVoxelModels
## Original, editable voxel recipes. Coordinates are local integer model cells;
## no external mesh files, one cached greedy surface per visual part.
## Legacy recipe unit: preserve existing meshes and physical sizes.
const MODEL_UNIT := 0.075
## Mandatory equal-cube lattice for newly authored V2 models.
const V2_MODEL_UNIT := 0.05
const Rocks = preload("res://voxel3d/rock_models.gd")
static var cache: Dictionary = {}
static var material: ShaderMaterial
static var blade_material: ShaderMaterial
var cells: Dictionary = {}
var unit: float = MODEL_UNIT

func box(a: Vector3i,b: Vector3i,color: Color) -> void:
	for y: int in range(a.y,b.y+1):
		for z: int in range(a.z,b.z+1):
			for x: int in range(a.x,b.x+1):
				cells[Vector3i(x,y,z)]=color

func blob(c: Vector3i,r: Vector3i,color: Color, shape: float=0.06) -> void:
	for y: int in range(c.y-r.y,c.y+r.y+1):
		for z: int in range(c.z-r.z,c.z+r.z+1):
			for x: int in range(c.x-r.x,c.x+r.x+1):
				var d := Vector3(x-c.x,y-c.y,z-c.z)/Vector3(r)
				var edge := 1.0+shape*sin(float(x*13+y*7+z*19))
				if d.length_squared()<=edge:
					cells[Vector3i(x,y,z)]=color

func branch(a: Vector3i,b: Vector3i,r: int,color: Color) -> void:
	var steps := maxi(1,ceili(Vector3(b-a).length()))
	for i: int in range(steps+1):
		var p := Vector3i(Vector3(a).lerp(Vector3(b),float(i)/steps).round())
		var width := maxi(0,roundi(lerpf(float(r),0.0,float(i)/steps)))
		box(p-Vector3i(width,width,width),p+Vector3i(width,width,width),color)

func pine_tier(y: int,r: int,ox: int,oz: int,color: Color) -> void:
	# Irregular spruce skirt: longer in a few hand-chosen branch directions.
	for dy: int in range(7):
		var radius := maxi(1,roundi(float(r)*(1.0-float(dy)*0.125)))
		for z: int in range(-radius-1,radius+2):
			for x: int in range(-radius-1,radius+2):
				var angle := atan2(float(z),float(x))
				var outline := radius*(0.91+0.11*cos(5.0*angle+float(y)*0.3)+0.06*sin(3.0*angle))
				if Vector2(x,z).length()<=outline:
					var tint := color.lightened(0.035*float(dy)) if dy>=4 else color.darkened(0.07 if dy==0 else 0.0)
					# Quantize shades to preserve greedy merging.
					if dy>=4: tint=color.lightened(0.15)
					cells[Vector3i(x+ox,y+dy,z+oz)]=tint

static func shared_material() -> ShaderMaterial:
	if material==null:
		material=ShaderMaterial.new()
		material.shader=preload("res://voxel3d/object.gdshader")
	return material

static func get_mesh(kind: String) -> ArrayMesh:
	if cache.has(kind): return cache[kind]
	var mesh: ArrayMesh
	if kind in ["rock","rock_moss","rock_large"]:
		mesh=Rocks.get_mesh(kind)
	elif kind in ["grass","flowers"]:
		mesh=blades(kind=="flowers")
	else:
		var model := new_builder(kind)
		if kind.ends_with("_canopy"): model.coarsen()
		mesh=model.bake()
	cache[kind]=mesh
	return mesh

static func new_builder(kind: String) -> TamuVoxelModels:
	var m := TamuVoxelModels.new()
	var bark := Color("#71523b")
	var dark := Color("#523e2e")
	match kind:
		"pine_trunk", "oak_trunk", "autumn_trunk":
			var h := 38 if kind=="pine_trunk" else 25
			m.box(Vector3i(-2,0,-2),Vector3i(2,5,2),dark)
			m.box(Vector3i(-1,3,-1),Vector3i(1,h,1),bark)
			m.box(Vector3i(2,2,0),Vector3i(2,15,0),Color("#89684b"))
			for root: Vector3i in [Vector3i(-4,0,0),Vector3i(4,0,1),Vector3i(0,0,-4),Vector3i(1,0,4)]:
				m.branch(Vector3i(0,3,0),root,1,dark)
			if kind!="pine_trunk":
				m.branch(Vector3i(0,12,0),Vector3i(-9,24,1),1,bark)
				m.branch(Vector3i(0,15,0),Vector3i(8,25,-4),1,bark)
				m.branch(Vector3i(0,17,0),Vector3i(1,27,7),1,bark)
		"pine_canopy":
			m.pine_tier(16,13,-1,0,Color("#344c38"))
			m.pine_tier(22,11,1,-1,Color("#405b3e"))
			m.pine_tier(28,9,0,1,Color("#476342"))
			m.pine_tier(34,6,-1,0,Color("#526c46"))
			m.pine_tier(39,3,0,0,Color("#5f784b"))
		"oak_canopy", "autumn_canopy":
			var autumn := kind=="autumn_canopy"
			var a := Color("#76623a") if autumn else Color("#465b37")
			var b := Color("#8e783e") if autumn else Color("#657548")
			var c := Color("#a08a4c") if autumn else Color("#829055")
			if autumn:
				# Taller, loose crown with a slanted silhouette and separate leaf masses.
				m.blob(Vector3i(-7,23,1),Vector3i(8,8,7),a)
				m.blob(Vector3i(7,25,-4),Vector3i(8,8,8),b)
				m.blob(Vector3i(1,29,7),Vector3i(7,9,7),b)
				m.blob(Vector3i(-4,34,-2),Vector3i(7,10,7),c)
				m.blob(Vector3i(3,39,0),Vector3i(5,7,6),b)
				m.blob(Vector3i(-10,29,4),Vector3i(5,5,5),c)
			else:
				m.blob(Vector3i(-6,23,2),Vector3i(10,8,10),a)
				m.blob(Vector3i(7,24,-4),Vector3i(10,9,9),b)
				m.blob(Vector3i(2,25,8),Vector3i(9,7,9),a)
				m.blob(Vector3i(-4,31,-3),Vector3i(10,8,9),b)
				m.blob(Vector3i(5,34,3),Vector3i(8,7,8),c)
				m.blob(Vector3i(-9,28,5),Vector3i(6,6,6),b)
				m.blob(Vector3i(12,29,-3),Vector3i(5,5,6),c)
		"rock", "rock_moss":
			var base := Color("#676b64")
			m.blob(Vector3i(-1,3,0),Vector3i(6,5,5),base,0.18)
			m.blob(Vector3i(3,3,2),Vector3i(4,4,4),Color("#828379"),0.13)
			m.blob(Vector3i(-3,5,-2),Vector3i(4,4,4),Color("#96978a"),0.10)
			for p: Vector3i in m.cells.keys():
				if p.y<0: m.cells.erase(p)
			if kind=="rock_moss":
				for p: Vector3i in m.cells.keys():
					if p.y>=6 and not m.cells.has(p+Vector3i.UP) and p.x+p.z<3:
						m.cells[p]=Color("#65734a")
		"berry":
			m.blob(Vector3i(0,3,0),Vector3i(5,4,5),Color("#415a35"))
			m.blob(Vector3i(-3,5,-1),Vector3i(3,3,4),Color("#627944"))
			m.blob(Vector3i(3,5,1),Vector3i(3,3,3),Color("#7c8a4e"))
			for p: Vector3i in [Vector3i(-4,6,2),Vector3i(-1,5,5),Vector3i(3,7,3),Vector3i(5,4,1),Vector3i(1,6,-4),Vector3i(-5,4,-1),Vector3i(3,6,-3)]:
				m.box(p,p+Vector3i(1,1,1),Color("#ad4540"))
				m.box(p+Vector3i(0,1,1),p+Vector3i(0,1,1),Color("#d07956"))
		"grass", "flowers", "mushrooms":
			m.unit=0.035
			if kind=="mushrooms":
				for p: Vector3i in [Vector3i(-3,0,0),Vector3i(3,0,2),Vector3i(0,0,-3)]:
					m.box(p,p+Vector3i(0,4,0),Color("#c5b99b"))
					m.blob(p+Vector3i(0,5,0),Vector3i(2,1,2),Color("#a46e45"))
			else:
				for p: Vector3i in [Vector3i(-3,0,-1),Vector3i(0,0,0),Vector3i(3,0,2),Vector3i(-1,0,3),Vector3i(2,0,-3),Vector3i(-4,0,2)]:
					var h := 4+posmod(p.x*7+p.z*3,5)
					m.branch(p,p+Vector3i(signi(p.x)*2,h,signi(p.z)),0,Color("#79874d") if h%2==0 else Color("#4d663b"))
					if kind=="flowers" and h%2==0:
						var top := p+Vector3i(signi(p.x)*2,h,signi(p.z))
						m.box(top-Vector3i(1,0,0),top+Vector3i(1,0,0),Color("#e0d8b3"))
						m.box(top-Vector3i(0,0,1),top+Vector3i(0,0,1),Color("#e0d8b3"))
						m.box(top,top,Color("#c4a34e"))
		"enemy":
			# Small hostile stone automaton, not a humanoid placeholder.
			m.unit=0.065
			m.blob(Vector3i(0,8,0),Vector3i(5,5,4),Color("#555b58"),0.12)
			m.blob(Vector3i(0,10,1),Vector3i(4,3,4),Color("#7b7b6b"),0.1)
			for x: int in [-4,3]:
				m.branch(Vector3i(x,7,0),Vector3i(x,2,2),1,Color("#474e49"))
				m.box(Vector3i(x-1,0,0),Vector3i(x+1,2,3),Color("#63675b"))
			m.box(Vector3i(-2,9,4),Vector3i(2,10,4),Color("#292d2c"))
			m.box(Vector3i(-2,9,5),Vector3i(-1,10,5),Color("#d7794d"))
			m.box(Vector3i(1,9,5),Vector3i(2,10,5),Color("#d7794d"))
		"chest":
			m.unit=0.065
			m.box(Vector3i(-6,0,-4),Vector3i(6,6,4),Color("#88623f"))
			m.box(Vector3i(-6,6,-5),Vector3i(6,6,5),Color("#503b2c"))
			m.box(Vector3i(-6,7,-4),Vector3i(6,8,4),Color("#b18a55"))
			for x: int in [-5,5]:
				m.box(Vector3i(x,0,-5),Vector3i(x+1,8,5),Color("#4c4c43"))
			m.box(Vector3i(-1,4,5),Vector3i(1,7,5),Color("#b7a16b"))
		"bench":
			m.unit=0.06
			for x: int in [-5,4]:
				for z: int in [-4,3]: m.box(Vector3i(x,0,z),Vector3i(x+1,11,z+1),dark)
			m.box(Vector3i(-6,5,-4),Vector3i(6,6,4),bark)
			for z: int in range(-5,6,2): m.box(Vector3i(-6,12,z),Vector3i(6,13,z+1),Color("#b18b5c") if z%4==1 else Color("#987043"))
			m.box(Vector3i(-5,14,-4),Vector3i(-3,16,-2),Color("#62645a"))
			m.box(Vector3i(-3,14,-3),Vector3i(1,14,-3),dark)
		"portal":
			m.unit=0.075
			for y: int in range(18):
				var opening := 4 if y<10 else maxi(0,4-(y-10))
				for x: int in range(-7,8):
					if absi(x)>opening or y>=15:
						m.box(Vector3i(x,y,-2),Vector3i(x,y,2),Color("#73766f") if posmod(x+floori(float(y)/3.0),3)==0 else Color("#565e59"))
			m.box(Vector3i(-4,0,-2),Vector3i(4,11,-2),Color("#20383b"))
			m.box(Vector3i(0,15,3),Vector3i(0,16,3),Color("#80c3bb"))
		_:
			m.box(Vector3i(-3,0,-3),Vector3i(3,6,3),Color("#867565"))
	return m

## Coarsen the dense authored foliage recipe by 2 while retaining its silhouette.
## This is a model-only resolution change; the 20cm world grid is unchanged.
func coarsen() -> void:
	var votes: Dictionary={}
	for p: Vector3i in cells:
		var q:=Vector3i((Vector3(p)*0.5).floor())
		if not votes.has(q): votes[q]={}
		var color: Color=cells[p]
		votes[q][color]=int(votes[q].get(color,0))+1
	var output: Dictionary={}
	for q: Vector3i in votes:
		var best:=0
		var color:=Color.WHITE
		var total:=0
		for c: Color in votes[q]:
			var n:int=votes[q][c]
			total+=n
			if n>best:
				best=n
				color=c
		if total>=3: output[q]=color
	cells=output
	unit*=2.0

## Explicit parametrically placed double-sided blade planes: four triangles per blade,
## white flower heads are two crossed planes. No texture or external mesh file.
static func blades(flowers: bool) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var positions: Array[Vector2]=[Vector2(-0.12,-0.06),Vector2(0.0,0.0),Vector2(0.11,0.06),Vector2(-0.03,0.11),Vector2(0.08,-0.12),Vector2(-0.15,0.08),Vector2(0.03,-0.04)]
	for i: int in range(positions.size()):
		var p:=Vector3(positions[i].x,0,positions[i].y)
		var angle:=float(i)*2.39996
		var d:=Vector3(cos(angle),0,sin(angle))
		var h:=0.14+float(i%4)*0.032
		var side:=Vector3(-d.z,0,d.x)*0.016
		var tip:=p+Vector3.UP*h+d*0.07
		var middle:=p+Vector3.UP*h*0.55+d*0.022
		var col:=Color("#71834b") if i%2==0 else Color("#4e633a")
		for point: Vector3 in [p-side,middle-side, p+side,p+side,middle-side,middle+side,middle-side,tip,middle+side]:
			st.set_color(col.lightened(0.09) if point.y>h*0.5 else col)
			st.set_normal(Vector3.UP)
			st.add_vertex(point)
		if flowers and i%3==0:
			# Five cream petals and a golden centre, visible from the isometric camera.
			for petal: int in range(5):
				var theta:=float(petal)*TAU/5.0
				var radial:=Vector3(cos(theta),0.2,sin(theta))
				var tangent:=Vector3(-sin(theta),0,cos(theta))
				var inner:=tip+radial*0.009
				for point: Vector3 in [inner-tangent*0.006,tip+radial*0.042+tangent*0.013,tip+radial*0.042-tangent*0.013,inner-tangent*0.006,inner+tangent*0.006,tip+radial*0.042+tangent*0.013]:
					st.set_color(Color("#ddd4aa"))
					st.set_normal(Vector3.UP)
					st.add_vertex(point)
			for point: Vector3 in [tip+Vector3(-0.012,0.004,-0.012),tip+Vector3(0.012,0.004,0.012),tip+Vector3(0.012,0.004,-0.012),tip+Vector3(-0.012,0.004,-0.012),tip+Vector3(-0.012,0.004,0.012),tip+Vector3(0.012,0.004,0.012)]:
				st.set_color(Color("#c8a34b"))
				st.set_normal(Vector3.UP)
				st.add_vertex(point)
	if blade_material==null:
		blade_material=ShaderMaterial.new()
		blade_material.shader=preload("res://voxel3d/plant.gdshader")
	st.set_material(blade_material)
	st.index()
	return st.commit()

func bake() -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	# One mask per slice & direction. Adjacent same-color faces merge into rectangles.
	for axis: int in range(3):
		var u := (axis+1)%3
		var v := (axis+2)%3
		for sign_value: int in [-1,1]:
			var direction := Vector3i.ZERO
			direction[axis]=sign_value
			var planes: Dictionary={}
			for p: Vector3i in cells:
				if cells.has(p+direction): continue
				var plane := p[axis]+(1 if sign_value>0 else 0)
				if not planes.has(plane): planes[plane]={}
				planes[plane][Vector2i(p[u],p[v])]=cells[p]
			for plane: int in planes:
				var mask: Dictionary=planes[plane]
				for q: Vector2i in mask.keys():
					if not mask.has(q): continue
					var color: Color=mask[q]
					var width:=1
					while mask.get(q+Vector2i(width,0))==color: width+=1
					var height:=1
					while true:
						var full:=true
						for x: int in range(width):
							if mask.get(q+Vector2i(x,height))!=color:
								full=false
								break
						if not full: break
						height+=1
					for y: int in range(height):
						for x: int in range(width): mask.erase(q+Vector2i(x,y))
					var a:=Vector3.ZERO
					a[axis]=plane; a[u]=q.x; a[v]=q.y
					var b:=a; b[u]+=width
					var c:=b; c[v]+=height
					var d:=a; d[v]+=height
					var offset:=verts.size()
					for point: Vector3 in [a,b,c,d]:
						verts.append((point-Vector3(0.5,0,0.5))*unit)
						normals.append(Vector3(direction))
						colors.append(color)
					for i: int in ([0,2,1,0,3,2] if sign_value>0 else [0,1,2,0,2,3]): indices.append(offset+i)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,shared_material())
	return mesh

static func instance(parent: Node3D,kind: String) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=get_mesh(kind)
	parent.add_child(node)
	return node
