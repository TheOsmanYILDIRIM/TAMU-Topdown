extends Node3D
const Generator = preload("res://voxel3d/terrain.gd")
const S = preload("res://voxel3d/scale.gd")
const LIMIT := S.NAV_HALF
var generator: Generator
var terrain: VoxelTerrain
var tool: VoxelTool
var viewer: VoxelViewer
var grid := AStar2D.new()
var nav_rect := Rect2i()
var nav_revision: int = 0
var height_cache: Dictionary = {}
var occupied: Dictionary = {}
var reserved: Dictionary = {}
var heights: Dictionary = {}
var objects: Dictionary = {}
var roofs: Dictionary = {}
var tree_canopies: Dictionary = {}
var objects_root: Node3D
var player_cell := Vector2i.ZERO
var cave := false
var seed_value := 20261205
var water: MeshInstance3D

func setup(seed_number: int, is_cave: bool, delta: Dictionary) -> void:
	seed_value = seed_number
	cave = is_cave
	heights = delta.duplicate(true)
	generator = Generator.new()
	generator.configure(seed_number, cave, heights)
	var material := ShaderMaterial.new()
	material.shader = preload("res://voxel3d/terrain.gdshader")
	var library := VoxelBlockyLibrary.new()
	library.add_model(VoxelBlockyModelEmpty.new())
	for color: Color in [Color("#7b854c"), Color("#806044"), Color("#797c74"), Color("#a69b74"), Color("#62636a"), Color("#536944"), Color("#a38b61")]:
		var model := VoxelBlockyModelCube.new()
		model.color = color
		model.set_material_override(0, material)
		library.add_model(model)
	library.bake()
	var mesher := VoxelMesherBlocky.new()
	mesher.library = library
	terrain = VoxelTerrain.new()
	terrain.scale = Vector3.ONE * S.VOXEL_M
	terrain.bounds = AABB(Vector3(-S.VOXEL_HALF,0,-S.VOXEL_HALF), Vector3(S.VOXEL_HALF*2,32,S.VOXEL_HALF*2))
	terrain.mesh_block_size = S.MESH_SIZE
	terrain.max_view_distance = 160
	terrain.generator = generator
	terrain.mesher = mesher
	terrain.stream = VoxelStreamMemory.new()
	terrain.generate_collisions = true
	terrain.collision_layer = 1
	add_child(terrain)
	tool = terrain.get_voxel_tool()
	tool.channel = VoxelBuffer.CHANNEL_TYPE
	viewer = VoxelViewer.new()
	viewer.view_distance = S.VIEW_M
	add_child(viewer)
	viewer.position = Vector3(0, 2, 0)
	objects_root = Node3D.new()
	add_child(objects_root)
	if not cave:
		water = MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://voxel3d/water.gdshader")
		water.material_override=mat
		water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
		rebuild_water()

var wet_columns: int = 0
var water_quads: int = 0

func wet_voxel(p: Vector2i) -> bool:
	return not cave and S.valid_voxel(p) and voxel_height(p)<=S.WATER_HEIGHT

func river_style(p: Vector2i) -> Color:
	var depth := clampf(float(S.WATER_HEIGHT-voxel_height(p)+1)/4.0,0.0,1.0)
	var edge := not wet_voxel(p+Vector2i.LEFT) or not wet_voxel(p+Vector2i.RIGHT) or not wet_voxel(p+Vector2i.UP) or not wet_voxel(p+Vector2i.DOWN)
	return Color(depth,1.0 if edge else 0.0,0.0)

func rebuild_water() -> void:
	if cave or not is_instance_valid(water): return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	wet_columns=0
	water_quads=0
	var y := float(S.WATER_HEIGHT)*S.VOXEL_M+0.025
	for z: int in range(-S.VOXEL_HALF,S.VOXEL_HALF):
		var x := -S.VOXEL_HALF
		while x<S.VOXEL_HALF:
			if not wet_voxel(Vector2i(x,z)):
				x+=1
				continue
			var start := x
			var style := river_style(Vector2i(x,z))
			x+=1
			while x<S.VOXEL_HALF and wet_voxel(Vector2i(x,z)) and river_style(Vector2i(x,z))==style:
				x+=1
			var a := Vector3(start*S.VOXEL_M,y,z*S.VOXEL_M)
			var b := Vector3(x*S.VOXEL_M,y,z*S.VOXEL_M)
			var c := Vector3(x*S.VOXEL_M,y,(z+1)*S.VOXEL_M)
			var d := Vector3(start*S.VOXEL_M,y,(z+1)*S.VOXEL_M)
			for point: Vector3 in [a,b,c,a,c,d]:
				surface.set_color(style)
				surface.set_normal(Vector3.UP)
				surface.add_vertex(point)
			wet_columns+=x-start
			water_quads+=1
	water.mesh=surface.commit() if water_quads>0 else null


func base_height_at(p: Vector2i) -> int:
	return generator.base_height(S.nav_sample(p))

func voxel_height(p: Vector2i) -> int:
	return clampi(generator.base_height(p)+int(heights.get(S.key(S.nav_from_voxel(p)),0)),1,S.MAX_HEIGHT)

func height_at(p: Vector2i) -> int:
	if not height_cache.has(p):
		height_cache[p] = voxel_height(S.nav_sample(p))
	return int(height_cache[p])

func inside(p: Vector2i) -> bool:
	return S.valid_nav(p) and (not cave or (absi(p.x)<35 and absi(p.y)<35))

func center(p: Vector2i) -> Vector3:
	var xz := S.nav_center(p)
	return Vector3(xz.x,height_at(p)*S.VOXEL_M,xz.y)

func cell_at(p: Vector3) -> Vector2i:
	return S.nav_at(p)

func surface_y_at(p: Vector3) -> float:
	return voxel_height(S.voxel_at(p))*S.VOXEL_M

func move_on_surface(from: Vector3,to: Vector3,distance: float) -> Vector3:
	var xz := Vector2(from.x,from.z).move_toward(Vector2(to.x,to.z),distance)
	var result := Vector3(xz.x,from.y,xz.y)
	result.y = surface_y_at(result)
	return result

func id_at(p: Vector2i) -> int:
	return (p.y+LIMIT)*(LIMIT*2)+p.x+LIMIT

func dry(p: Vector2i) -> bool:
	return cave or height_at(p)>S.WATER_HEIGHT

func passable(p: Vector2i) -> bool:
	return inside(p) and not occupied.has(p)

func can_step(p: Vector2i,q: Vector2i) -> bool:
	if not passable(p) or not passable(q) or absi(p.x-q.x)+absi(p.y-q.y)!=1:
		return false
	if absi(height_at(p)-height_at(q))>S.MAX_STEP:
		return false
	# A fine ridge or ditch between two walkable navigation centres can still block travel.
	var direction := q-p
	var v := S.nav_sample(p)
	var previous := height_at(p)
	for i: int in range(1,S.NAV_VOXELS+1):
		var h := voxel_height(v+direction*i)
		if absi(h-previous)>S.MAX_STEP:
			return false
		previous=h
	return true

## Invalidate on topology changes, not on every frame or every query.
func rebuild_navigation() -> void:
	nav_rect = Rect2i()
	grid.clear()
	nav_revision += 1

func build_navigation(area: Rect2i) -> void:
	grid.clear()
	nav_rect = area.intersection(S.NAV_BOUNDS)
	for z: int in range(nav_rect.position.y,nav_rect.end.y):
		for x: int in range(nav_rect.position.x,nav_rect.end.x):
			var p := Vector2i(x,z)
			if passable(p):
				grid.add_point(id_at(p),Vector2(p))
	for z: int in range(nav_rect.position.y,nav_rect.end.y):
		for x: int in range(nav_rect.position.x,nav_rect.end.x):
			var p := Vector2i(x,z)
			if not grid.has_point(id_at(p)):
				continue
			for offset: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
				var q := p+offset
				if nav_rect.has_point(q) and can_step(p,q):
					grid.connect_points(id_at(p),id_at(q))

func path(from: Vector2i,to: Vector2i) -> PackedVector2Array:
	if not passable(from) or not passable(to):
		return PackedVector2Array()
	var rect := Rect2i(Vector2i(mini(from.x,to.x),mini(from.y,to.y)),Vector2i(absi(from.x-to.x)+1,absi(from.y-to.y)+1))
	for margin: int in [8,16,40]:
		var needed := rect.grow(margin).intersection(S.NAV_BOUNDS)
		if not nav_rect.encloses(needed):
			build_navigation(needed)
		var result := grid.get_point_path(id_at(from),id_at(to))
		if not result.is_empty():
			return result
		if nav_rect==S.NAV_BOUNDS:
			break
	return PackedVector2Array()

func adjacent_path(from: Vector2i,to: Vector2i) -> PackedVector2Array:
	var best := PackedVector2Array()
	for offset: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		var candidate := path(from,to+offset)
		if not candidate.is_empty() and (best.is_empty() or candidate.size()<best.size()):
			best = candidate
	return best

## One edit covers one 0.8m interaction patch, one 0.2m layer only.
## Native coordinates are never confused with navigation/world coordinates.
func edit(p: Vector2i,amount: int) -> bool:
	if not passable(p) or reserved.has(p) or p==player_cell or cave or absi(amount)!=1:
		return false
	var previous := int(heights.get(S.key(p),0))
	var after := previous+amount
	if absi(after)>S.EDIT_DEPTH:
		return false
	var start := p*S.NAV_VOXELS
	var area := AABB(Vector3(start.x,0,start.y),Vector3(S.NAV_VOXELS,S.MAX_HEIGHT+1,S.NAV_VOXELS))
	if not tool.is_area_editable(area):
		return false
	for z: int in range(start.y,start.y+S.NAV_VOXELS):
		for x: int in range(start.x,start.x+S.NAV_VOXELS):
			var v := Vector2i(x,z)
			var base := generator.base_height(v)
			if base+after<1 or base+after>S.MAX_HEIGHT:
				return false
	for z: int in range(start.y,start.y+S.NAV_VOXELS):
		for x: int in range(start.x,start.x+S.NAV_VOXELS):
			var v := Vector2i(x,z)
			var old_h := voxel_height(v)
			var new_h := old_h+amount
			for y: int in range(maxi(0,mini(old_h,new_h)-1),maxi(old_h,new_h)):
				tool.set_voxel(Vector3i(x,y,z),generator.type_at(v,y,new_h))
	if after==0:
		heights.erase(S.key(p))
	else:
		heights[S.key(p)]=after
	height_cache.erase(p)
	# Rebuild the single water mesh only when an edit crosses the water line.
	var water_changed := false
	for z: int in range(start.y,start.y+S.NAV_VOXELS):
		for x: int in range(start.x,start.x+S.NAV_VOXELS):
			var h := voxel_height(Vector2i(x,z))
			if mini(h,h-amount)<=S.WATER_HEIGHT:
				water_changed=true
	if water_changed: rebuild_water()
	rebuild_navigation()
	return true

func solid_box(parent: Node3D, size: Vector3, offset: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	node.material_override = mat
	node.position = offset
	parent.add_child(node)
	return node

func spawn_object(id: String, kind: String, p: Vector2i, block: bool = true) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.collision_layer = 2
	root.collision_mask = 0
	root.set_meta("id", id)
	root.set_meta("kind", kind)
	root.set_meta("cell", p)
	objects_root.add_child(root)
	root.position = center(p)
	var pick := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(S.NAV_M*0.9, 2.0 if kind == "tree" else 1.0, S.NAV_M*0.9)
	pick.shape = shape
	pick.position.y = shape.size.y * 0.5
	root.add_child(pick)
	match kind:
		"tree":
			solid_box(root, Vector3(0.27, 1.8, 0.27), Vector3(0, 0.9, 0), Color("#795035"))
			tree_canopies[id] = solid_box(root, Vector3(1.6, 1.55, 1.6), Vector3(0, 2.1, 0), Color("#3e703c"))
		"stone":
			solid_box(root, Vector3(0.8, 0.65, 0.8), Vector3(0, 0.325, 0), Color("#929995"))
		"berry":
			solid_box(root, Vector3(0.7, 0.55, 0.7), Vector3(0, 0.275, 0), Color("#9b4359"))
		"chest":
			solid_box(root, Vector3(0.9, 0.65, 0.7), Vector3(0, 0.325, 0), Color("#a46c35"))
		"portal":
			solid_box(root, Vector3(0.9, 1.2, 0.9), Vector3(0, 0.6, 0), Color("#544183"))
		"bench":
			solid_box(root, Vector3(0.72, 0.14, 0.64), Vector3(0, 0.8, 0), Color("#bc8950"))
			for x: float in [-0.3, 0.3]:
				for z: float in [-0.22, 0.22]:
					solid_box(root, Vector3(0.12, 0.75, 0.12), Vector3(x, 0.375, z), Color("#765234"))
		_:
			solid_box(root, Vector3(0.7, 1.1, 0.7), Vector3(0, 0.55, 0), Color("#b04b48"))
	objects[id] = root
	if block:
		occupied[p] = id
	return root

func remove_object(id: String) -> void:
	var body: Node3D = objects.get(id)
	if body == null:
		return
	var p: Vector2i = body.get_meta("cell")
	if occupied.get(p) == id:
		occupied.erase(p)
	objects.erase(id)
	tree_canopies.erase(id)
	body.queue_free()
	rebuild_navigation()

func flat_patch(p: Vector2i) -> bool:
	var h := height_at(p)
	var v := p*S.NAV_VOXELS
	for z: int in range(v.y,v.y+S.NAV_VOXELS):
		for x: int in range(v.x,v.x+S.NAV_VOXELS):
			if voxel_height(Vector2i(x,z))!=h:
				return false
	return true

func placement_ok(p: Vector2i, kind: String) -> bool:
	var extent := 1 if kind == "cabin" else 0
	for z: int in range(-extent, extent + 1):
		for x: int in range(-extent, extent + 1):
			var q := p + Vector2i(x, z)
			if not passable(q) or reserved.has(q) or q == player_cell or not dry(q) or height_at(q) != height_at(p) or not flat_patch(q):
				return false
			for value: Variant in objects.values():
				if value.get_meta("cell") == q:
					return false
	return true

func add_structure(id: String, kind: String, p: Vector2i, rotation_steps: int) -> void:
	if kind == "bench":
		reserved[p] = id
		var bench := spawn_object(id, "bench", p)
		bench.rotation.y = rotation_steps * PI * 0.5
	else:
		var root := Node3D.new()
		for a: int in range(-1,2):
			for b: int in range(-1,2):
				reserved[p+Vector2i(a,b)] = id
		objects_root.add_child(root)
		root.position = center(p)
		root.rotation.y = rotation_steps * PI * 0.5
		var roof := solid_box(root, Vector3(2.56, 0.25, 2.56), Vector3(0, 2.2, 0), Color("#594636"))
		roofs[id] = {"node":roof, "center":p}
		solid_box(root, Vector3(2.4, 0.08, 2.4), Vector3(0, 0.04, 0), Color("#b18a5d"))
		for x: int in range(-1, 2):
			for z: int in range(-1, 2):
				if (x == 0 and z == 0) or (x == 0 and z == 1):
					continue
				var local := Vector2i(x, z)
				for i: int in range(rotation_steps):
					local = Vector2i(local.y, -local.x)
				occupied[p + local] = id
				solid_box(root, Vector3(S.NAV_M*0.9, 2.0, S.NAV_M*0.9), Vector3(x*S.NAV_M, 1.0, z*S.NAV_M), Color("#a57a4e"))
	rebuild_navigation()

func update_roofs(p: Vector2i) -> void:
	for value: Variant in roofs.values():
		var q: Vector2i = value["center"]
		value["node"].visible = absi(p.x-q.x) > 1 or absi(p.y-q.y) > 1

## Only hide a canopy intersecting the camera-to-character sight line.
## The trunk, interaction collision and world state stay intact.
func update_tree_visibility(camera_pos: Vector3, actor_pos: Vector3) -> void:
	var focus := actor_pos+Vector3(0,0.8,0)
	for value: Variant in tree_canopies.values():
		var canopy := value as MeshInstance3D
		if not is_instance_valid(canopy):
			continue
		var offset := canopy.global_position-focus
		if offset.length_squared()>25.0:
			canopy.visible=true
			continue
		# Test the actual canopy bounds, expanded for the projected radius of the Core.
		var bounds := canopy.get_aabb().grow(0.25)
		canopy.visible = bounds.intersects_segment(canopy.to_local(focus),canopy.to_local(camera_pos)) == null
