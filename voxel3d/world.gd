extends Node3D
const Generator = preload("res://voxel3d/terrain.gd")
const Rules = preload("res://voxel3d/world_rules.gd")
const S = preload("res://voxel3d/scale.gd")
const Models = preload("res://voxel3d/models.gd")
const Foliage = preload("res://voxel3d/foliage_cards.gd")
const VoxelTrees = preload("res://voxel3d/voxel_trees.gd")
const VoxelRocks = preload("res://voxel3d/voxel_rocks.gd")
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
var pine_bark_uv_scale: float = 0.5
var objects_root: Node3D
var player_cell := Vector2i.ZERO
var cave := false
var seed_value := 20261205
var water: MeshInstance3D
var grass_material: ShaderMaterial
var tree_batch_root: Node3D
var tree_batches: Dictionary = {}
var tree_impostor_count := 0
var tree_impostor_total := 0
var tree_light_basis := Basis.IDENTITY
var tree_light_initialized := false
const TREE_BATCH_METRES := 16.0
var decor_root: Node3D
var decoration_count: int = 0

func setup(seed_number: int, is_cave: bool, delta: Dictionary, legacy: bool = false) -> void:
	seed_value = seed_number
	cave = is_cave
	heights = delta.duplicate(true)
	generator = Generator.new()
	generator.configure(seed_number, cave, heights, legacy)
	# All terrain blocks are opaque cubes. Store the stable material ID in COLOR,
	# so the native C++ mesher can merge equal coplanar faces and build colliders.
	grass_material = ShaderMaterial.new()
	grass_material.shader = preload("res://voxel3d/terrain.gdshader")
	grass_material.set_shader_parameter("grass_detail",preload("res://voxel3d/grass_detail.png"))
	grass_material.set_shader_parameter("grass_detail_strength",1.0)
	grass_material.set_shader_parameter("grass_tile_metres",2.0)
	grass_material.set_shader_parameter("rock_detail",preload("res://voxel3d/rock_detail.png"))
	grass_material.set_shader_parameter("terrain_v4",not legacy)
	var palette := VoxelColorPalette.new()
	palette.set_color(0,Color(0,0,0,0))
	var colors: Array[Color] = Rules.COLORS.duplicate()
	if legacy: colors[3]=Color("#887957")
	for i: int in range(colors.size()):
		palette.set_color(i+1,colors[i])
	var mesher := VoxelMesherCubes.new()
	mesher.palette = palette
	mesher.color_mode = VoxelMesherCubes.COLOR_SHADER_PALETTE
	mesher.greedy_meshing_enabled = true
	mesher.opaque_material = grass_material
	terrain = VoxelTerrain.new()
	terrain.scale = Vector3.ONE * S.VOXEL_M
	terrain.bounds = AABB(Vector3(-S.VOXEL_HALF,0,-S.VOXEL_HALF), Vector3(S.VOXEL_HALF*2,32 if legacy else (64 if cave else Rules.MAX_Y),S.VOXEL_HALF*2))
	terrain.mesh_block_size = S.MESH_SIZE
	terrain.max_view_distance = 208
	terrain.generator = generator
	terrain.mesher = mesher
	terrain.stream = VoxelStreamMemory.new()
	terrain.generate_collisions = true
	terrain.collision_layer = 1
	add_child(terrain)
	tool = terrain.get_voxel_tool()
	tool.channel = Generator.CHANNEL
	viewer = VoxelViewer.new()
	viewer.view_distance = S.VIEW_M
	add_child(viewer)
	viewer.position = Vector3(0, 2, 0)
	objects_root = Node3D.new()
	add_child(objects_root)
	if not cave or not legacy:
		water = MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://voxel3d/water.gdshader")
		water.material_override=mat
		water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
		rebuild_water()

var wet_columns: int = 0
var water_quads: int = 0

func fluid_level(p: Vector2i) -> int:
	return generator.fluid_at(p,voxel_height(p))

func wet_voxel(p: Vector2i) -> bool:
	return fluid_level(p)!=Rules.NO_FLUID

func lava_voxel(p: Vector2i) -> bool:
	var level := fluid_level(p)
	return level!=Rules.NO_FLUID and level<0

func river_style(p: Vector2i) -> Color:
	var level := fluid_level(p)
	var depth := clampf(float(absi(level)-voxel_height(p)+1)/4.0,0.0,1.0)
	var edge := false
	for d: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		if fluid_level(p+d)!=level: edge=true
	return Color(depth,1.0 if edge else 0.0,1.0 if level<0 else 0.0)

func rebuild_water() -> void:
	if not is_instance_valid(water): return
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	wet_columns=0
	water_quads=0
	for z: int in range(-S.VOXEL_HALF,S.VOXEL_HALF):
		var x := -S.VOXEL_HALF
		while x<S.VOXEL_HALF:
			var p := Vector2i(x,z)
			var level := fluid_level(p)
			if level==Rules.NO_FLUID:
				x+=1
				continue
			var first := x
			var style := river_style(p)
			x+=1
			while x<S.VOXEL_HALF and fluid_level(Vector2i(x,z))==level and river_style(Vector2i(x,z))==style:
				x+=1
			var y := float(absi(level))*S.VOXEL_M+0.025
			var a := Vector3(first*S.VOXEL_M,y,z*S.VOXEL_M)
			var b := Vector3(x*S.VOXEL_M,y,z*S.VOXEL_M)
			var c := Vector3(x*S.VOXEL_M,y,(z+1)*S.VOXEL_M)
			var d := Vector3(first*S.VOXEL_M,y,(z+1)*S.VOXEL_M)
			for point: Vector3 in [a,b,c,a,c,d]:
				surface.set_color(style)
				surface.set_normal(Vector3.UP)
				surface.add_vertex(point)
			wet_columns+=x-first
			water_quads+=1
	water.mesh=surface.commit() if water_quads>0 else null


func base_height_at(p: Vector2i) -> int:
	return generator.base_height(S.nav_sample(p))

func voxel_height(p: Vector2i) -> int:
	return clampi(generator.base_height(p)+int(heights.get(S.key(S.nav_from_voxel(p)),0)),1,generator.height_limit())

func height_at(p: Vector2i) -> int:
	if not height_cache.has(p):
		height_cache[p] = voxel_height(S.nav_sample(p))
	return int(height_cache[p])

func inside(p: Vector2i) -> bool:
	if not S.valid_nav(p): return false
	if not cave: return true
	if generator.legacy: return absi(p.x)<35 and absi(p.y)<35
	return generator.cave_clearance(S.nav_sample(p))>=8

func center(p: Vector2i) -> Vector3:
	var xz := S.nav_center(p)
	return Vector3(xz.x,height_at(p)*S.VOXEL_M,xz.y)

func cell_at(p: Vector3) -> Vector2i:
	return S.nav_at(p)

func surface_y_at(p: Vector3) -> float:
	return voxel_height(S.voxel_at(p))*S.VOXEL_M

# Continuous render support, independent of the authoritative stepped collider.
func visual_surface_y(p: Vector3) -> float:
	var sample := Vector2(p.x,p.z)/S.VOXEL_M-Vector2(0.5,0.5)
	var v := Vector2i(floori(sample.x),floori(sample.y))
	var f := sample-Vector2(v)
	var a := float(voxel_height(v))
	var b := float(voxel_height(v+Vector2i.RIGHT))
	var c := float(voxel_height(v+Vector2i.DOWN))
	var d := float(voxel_height(v+Vector2i.ONE))
	return lerpf(lerpf(a,b,f.x),lerpf(c,d,f.x),f.y)*S.VOXEL_M

func move_on_surface(from: Vector3,to: Vector3,distance: float) -> Vector3:
	var xz := Vector2(from.x,from.z).move_toward(Vector2(to.x,to.z),distance)
	var result := Vector3(xz.x,from.y,xz.y)
	result.y = surface_y_at(result)
	return result

func id_at(p: Vector2i) -> int:
	return (p.y+LIMIT)*(LIMIT*2)+p.x+LIMIT

func dry(p: Vector2i) -> bool:
	return not wet_voxel(S.nav_sample(p))

func passable(p: Vector2i) -> bool:
	return inside(p) and not occupied.has(p) and not lava_voxel(S.nav_sample(p))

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
		var sample := v+direction*i
		var h := voxel_height(sample)
		if (cave and not generator.legacy and generator.cave_clearance(sample)<8) or lava_voxel(sample) or absi(h-previous)>S.MAX_STEP:
			return false
		previous=h
	return true

# Diagonals require both orthogonal corridors and a safe fine-column profile.
func can_travel(p: Vector2i,q: Vector2i) -> bool:
	var d := q-p
	if absi(d.x)+absi(d.y)==1:
		return can_step(p,q)
	if absi(d.x)!=1 or absi(d.y)!=1:
		return false
	var a := p+Vector2i(d.x,0)
	var b := p+Vector2i(0,d.y)
	if not (can_step(p,a) and can_step(p,b) and can_step(a,q) and can_step(b,q)):
		return false
	var v := S.nav_sample(p)
	var previous := height_at(p)
	for i: int in range(1,S.NAV_VOXELS+1):
		var sample := v+d*i
		var h := voxel_height(sample)
		if (cave and not generator.legacy and generator.cave_clearance(sample)<8) or lava_voxel(sample) or absi(h-previous)>S.MAX_STEP:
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
			for offset: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i(1,1),Vector2i(-1,1)]:
				var q := p+offset
				if nav_rect.has_point(q) and can_travel(p,q):
					grid.connect_points(id_at(p),id_at(q))

func path(from: Vector2i,to: Vector2i) -> PackedVector2Array:
	if not passable(from) or not passable(to):
		return PackedVector2Array()
	var rect := Rect2i(Vector2i(mini(from.x,to.x),mini(from.y,to.y)),Vector2i(absi(from.x-to.x)+1,absi(from.y-to.y)+1))
	for margin: int in [8,16,40]:
		var needed := rect.grow(margin).intersection(S.NAV_BOUNDS)
		if not nav_rect.encloses(needed):
			build_navigation(needed if nav_rect.size==Vector2i.ZERO else nav_rect.merge(needed))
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
	var low := generator.height_limit()
	var high := 0
	for z: int in range(start.y,start.y+S.NAV_VOXELS):
		for x: int in range(start.x,start.x+S.NAV_VOXELS):
			var h := voxel_height(Vector2i(x,z))
			low=mini(low,mini(h,h+amount)-1)
			high=maxi(high,maxi(h,h+amount))
	var area := AABB(Vector3(start.x,maxi(0,low),start.y),Vector3(S.NAV_VOXELS,high-maxi(0,low),S.NAV_VOXELS))
	if not tool.is_area_editable(area):
		return false
	for z: int in range(start.y,start.y+S.NAV_VOXELS):
		for x: int in range(start.x,start.x+S.NAV_VOXELS):
			var v := Vector2i(x,z)
			var base := generator.base_height(v)
			if base+after<1 or base+after>generator.height_limit():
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
			if generator.fluid_at(Vector2i(x,z),h)!=Rules.NO_FLUID or generator.fluid_at(Vector2i(x,z),h-amount)!=Rules.NO_FLUID:
				water_changed=true
	if water_changed: rebuild_water()
	rebuild_decor()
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

func spawn_object(id: String, kind: String, p: Vector2i, block: bool = true, family_override: String = "") -> StaticBody3D:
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
	shape.size = Vector3(S.NAV_M*0.9, 3.1 if kind == "tree" else (1.45 if kind=="portal" else 1.0), S.NAV_M*0.9)
	pick.shape = shape
	pick.position.y = shape.size.y * 0.5
	root.add_child(pick)
	match kind:
		"tree":
			# Stable family selection; the first tutorial tree is the broadleaf variant.
			var family: String = ["oak","pine","autumn","young","old"][posmod(p.x*17+p.y*11,5)]
			if p==Vector2i(2,0): family="oak"
			if family_override in VoxelTrees.FAMILIES: family=family_override
			# Authored 5cm voxels; fixed orientation matches the game-camera impostor.
			tree_canopies[id]=VoxelTrees.spawn(root,family)
			if family=="pine":
				shape.size.y=4.0
				pick.position.y=2.0
			if family in ["young","old"]:
				var source_mesh: Mesh = VoxelTrees.source(family)["full"]
				shape.size.y=source_mesh.get_aabb().size.y
				pick.position.y=shape.size.y*0.5
			root.set_meta("tree_family",family)
		"stone":
			var rock_kind: String = "rock_v2_small" if cave else (["rock_v2_small","rock_moss","rock_large","rock_v2_medium"][posmod(p.x*17+p.y*11,4)])
			if not cave and p==Vector2i(0,3): rock_kind="rock_v2_medium"
			# Geological formations now belong to terrain. Only small collectible loose stones remain in V4.
			if not generator.legacy: rock_kind="rock_v2_small"
			if family_override in VoxelRocks.FAMILIES and generator.legacy: rock_kind=family_override
			if rock_kind in VoxelRocks.FAMILIES:
				VoxelRocks.spawn(root,rock_kind)
			else:
				Models.instance(root,rock_kind)
			root.set_meta("rock_family",rock_kind)
			root.rotation.y=posmod(p.x+p.y*3,4)*PI*0.5
		"enemy":
			var visual := Node3D.new()
			visual.name = "EnemyVisual"
			root.add_child(visual)
			Models.instance(visual,kind)
		"berry", "chest", "portal", "bench":
			Models.instance(root,kind)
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
	if body.has_meta("voxel_batched"):
		rebuild_tree_batches()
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
	rebuild_decor()
	rebuild_navigation()

## Noninteractive ground detail is grouped into spatial batches. No physics or per-frame nodes.
func rebuild_decor() -> void:
	if cave: return
	if is_instance_valid(decor_root): decor_root.free()
	decor_root=Node3D.new()
	decor_root.name="GroundDetail"
	add_child(decor_root)
	decoration_count=0
	var batches: Dictionary={}
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value+501
	for attempt: int in range(1900):
		var p:=Vector2i(rng.randi_range(-39,39),rng.randi_range(-39,39))
		if p.length()<2.5 or not passable(p) or reserved.has(p) or not dry(p): continue
		var position_xz:=S.nav_center(p)+Vector2(rng.randf_range(-0.27,0.27),rng.randf_range(-0.27,0.27))
		var voxel:=S.voxel_at(Vector3(position_xz.x,0,position_xz.y))
		var h:=voxel_height(voxel)
		if not generator.surface_type(voxel,h) in [1,6,8]: continue
		var kind: String="flowers" if attempt%11==0 else ("mushrooms" if attempt%31==0 else "grass")
		var tile:=Vector2i(floori(position_xz.x/12.8),floori(position_xz.y/12.8))
		var key: String=kind+":"+str(tile)
		if not batches.has(key): batches[key]={"kind":kind,"transforms":[]}
		var scale_value:=rng.randf_range(0.7,1.15)
		var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*scale_value)
		batches[key].transforms.append(Transform3D(basis,Vector3(position_xz.x,h*S.VOXEL_M,position_xz.y)))
		decoration_count+=1
	for data: Variant in batches.values():
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=Models.get_mesh(data.kind)
		mm.instance_count=data.transforms.size()
		for i: int in range(mm.instance_count): mm.set_instance_transform(i,data.transforms[i])
		var node:=MultiMeshInstance3D.new()
		node.multimesh=mm
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		decor_root.add_child(node)

func update_roofs(p: Vector2i) -> void:
	for value: Variant in roofs.values():
		var q: Vector2i = value["center"]
		value["node"].visible = absi(p.x-q.x) > 1 or absi(p.y-q.y) > 1

## Only hide a canopy intersecting the camera-to-character sight line.
## The trunk, interaction collision and world state stay intact.
func update_tree_visibility(camera_pos: Vector3, actor_pos: Vector3) -> void:
	var changed := false
	var focus := actor_pos+Vector3(0,0.8,0)
	for value: Variant in tree_canopies.values():
		var canopy := value as MeshInstance3D
		if not is_instance_valid(canopy):
			continue
		var body := canopy.get_parent() as Node3D
		if body.has_meta("voxel_tree_v2"):
			var hidden := false
			if canopy.global_position.distance_squared_to(focus) <= 25.0:
				hidden = canopy.get_aabb().grow(0.25).intersects_segment(canopy.to_local(focus),canopy.to_local(camera_pos)) != null
			if bool(body.get_meta("voxel_canopy_hidden",false)) != hidden:
				changed = true
			VoxelTrees.set_occluded(body,hidden)
			continue
		var offset := canopy.global_position-focus
		if offset.length_squared()>25.0:
			canopy.visible=true
			continue
		if canopy.has_meta("foliage_cards"):
			canopy.visible = not Foliage.occludes(canopy,focus,camera_pos)
			continue
		# Test the actual canopy bounds, expanded for the projected radius of the Core.
		var bounds := canopy.get_aabb().grow(0.25)
		canopy.visible = bounds.intersects_segment(canopy.to_local(focus),canopy.to_local(camera_pos)) == null
	if changed:
		sync_tree_batches()

func refresh_tree_impostors() -> void:
	for value: Variant in objects.values():
		var body := value as Node3D
		if is_instance_valid(body) and body.has_meta("voxel_tree_v2"):
			VoxelTrees.install(body)
	rebuild_tree_batches()

# Keep existing per-tree nodes as transforms and occlusion fallback, not draw calls.
# Only baked static trees are grouped; interaction bodies and approved voxel source
# geometry are unchanged. Separate regions keep the culling bounds small.
func rebuild_tree_batches() -> void:
	if is_instance_valid(tree_batch_root):
		tree_batch_root.free()
	tree_batch_root = Node3D.new()
	tree_batch_root.name = "TreeImpostorBatches"
	add_child(tree_batch_root)
	tree_batches.clear()
	tree_impostor_total = 0
	for value: Variant in objects.values():
		var body := value as Node3D
		if not is_instance_valid(body) or not body.has_node("VoxelImpostor"):
			continue
		var card := body.get_node("VoxelImpostor") as MeshInstance3D
		var shadow := body.get_node("VoxelShadow") as MeshInstance3D
		var sector := Vector2i(floori(body.position.x/TREE_BATCH_METRES),floori(body.position.z/TREE_BATCH_METRES))
		var key := str(body.get_meta("voxel_tree_v2"))+":"+str(sector)
		if not tree_batches.has(key):
			tree_batches[key] = {"members":[],"color_mesh":card.mesh,"shadow_mesh":shadow.mesh}
		tree_batches[key]["members"].append(body)
		tree_impostor_total += 1
		body.set_meta("voxel_batched",true)
		VoxelTrees.set_occluded(body,bool(body.get_meta("voxel_canopy_hidden",false)))
	for group: Dictionary in tree_batches.values():
		for kind: String in ["color","shadow"]:
			var node := MultiMeshInstance3D.new()
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = group[kind+"_mesh"]
			mm.instance_count = group["members"].size()
			mm.visible_instance_count = 0
			node.multimesh = mm
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if kind=="color" else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			tree_batch_root.add_child(node)
			group[kind] = node
	sync_tree_batches()

func sync_tree_batches(shadow_only: bool = false) -> void:
	if not is_instance_valid(tree_batch_root):
		return
	var inverse := tree_batch_root.global_transform.affine_inverse()
	var total := 0
	for group: Dictionary in tree_batches.values():
		var color_node := group["color"] as MultiMeshInstance3D
		var shadow_node := group["shadow"] as MultiMeshInstance3D
		var count := 0
		for body: Node3D in group["members"]:
			if not is_instance_valid(body) or bool(body.get_meta("voxel_canopy_hidden",false)):
				continue
			var shadow := body.get_node("VoxelShadow") as MeshInstance3D
			var shadow_transform := shadow.global_transform
			if tree_light_initialized:
				shadow_transform.basis = tree_light_basis
			shadow_node.multimesh.set_instance_transform(count,inverse*shadow_transform)
			if not shadow_only:
				var card := body.get_node("VoxelImpostor") as MeshInstance3D
				color_node.multimesh.set_instance_transform(count,inverse*card.global_transform)
			count += 1
		shadow_node.multimesh.visible_instance_count = count
		if not shadow_only:
			color_node.multimesh.visible_instance_count = count
		total += count
	tree_impostor_count = total

func update_tree_light(daylight: float, sun_basis: Basis) -> void:
	VoxelTrees.set_lighting(daylight)
	tree_light_basis = Basis.looking_at(-sun_basis.z,Vector3.UP)
	tree_light_initialized = true
	sync_tree_batches(true)
