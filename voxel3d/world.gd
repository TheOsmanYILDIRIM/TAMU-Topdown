extends Node3D
const Generator = preload("res://voxel3d/terrain.gd")
const NavSearch = preload("res://voxel3d/nav_search.gd")
const Rules = preload("res://voxel3d/world_rules.gd")
const S = preload("res://voxel3d/scale.gd")
const Models = preload("res://voxel3d/models.gd")
const Foliage = preload("res://voxel3d/foliage_cards.gd")
const VoxelTrees = preload("res://voxel3d/voxel_trees.gd")
const VoxelRocks = preload("res://voxel3d/voxel_rocks.gd")
const Vegetation = preload("res://voxel3d/vegetation.gd")
const LIMIT := S.NAV_HALF
var generator: Generator
var terrain: VoxelTerrain
var tool: VoxelTool
var viewer: VoxelViewer
var collision_viewer: VoxelViewer
var nav_snapshot: Dictionary = {}
var nav_index: Dictionary = {}
var nav_index_job: NavSearch
var nav_index_attempted := -1
var nav_index_build_usec := 0
var nav_last_abstract := 0
var nav_last_first_usec := 0
var nav_last_mode := "cold"
var nav_jobs: Dictionary = {}
var nav_pending: Dictionary = {}
var nav_results: Dictionary = {}
var nav_serial := 0
var nav_last_usec := 0
var nav_last_expanded := 0
var nav_peak_submit_usec := 0
var nav_revision: int = 0
var height_cache: Dictionary = {}
var occupied: Dictionary = {}
var reserved: Dictionary = {}
# Transient mob terrain traversals; does not affect player nav snapshots.
var mob_step_reservations: Dictionary = {}
var heights: Dictionary = {}
var objects: Dictionary = {}
# Static world-object membership revision, not a second occupancy map.
var object_revision := 0
const MobConfig = preload("res://voxel3d/mob_config.gd")
var nav_peak_mob_workers := 0
var roofs: Dictionary = {}
var tree_canopies: Dictionary = {}
var pine_bark_uv_scale: float = 0.5
var objects_root: Node3D
var player_cell := Vector2i.ZERO
var cave := false
var seed_value := 20261205
var sector := Vector2i.ZERO
var sector_seed := 20261205
var neighbor: Node3D
var neighbors: Dictionary={}
var neighbor_direction := Vector2i.ZERO
var static_ready := false
# Page-local storage, simulation membership decided by the player window.
var ecology: Dictionary={}
var nav_peers: Array[Node]=[]
var prepared_branches: Array=[]
var pick_enabled := true
var batch_static := false
var decoration_base_count := 0
var decor_build_pending := false
var decor_build_cursor := 0
var decor_build_rng := RandomNumberGenerator.new()
var decor_build_batches: Dictionary={}
var decor_build_keys: Array=[]
var decor_publish_cursor := 0
var decor_build_changed := Vector2i(999,999)
var decor_build_extent := 0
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
var vegetation: Vegetation
var decoration_count: int = 0

func setup(seed_number: int, is_cave: bool, delta: Dictionary, legacy: bool = false, page: Vector2i=Vector2i.ZERO, prepared: Dictionary={}, preview_only: bool=false) -> void:
	seed_value = seed_number
	sector=page
	pick_enabled=not preview_only
	sector_seed=S.sector_seed(seed_number,page)
	cave = is_cave
	heights = delta.duplicate(true)
	if prepared.has("generator"): generator=prepared["generator"]
	else:
		generator = Generator.new()
		generator.configure(seed_number, cave, heights, legacy,page)
	# All terrain blocks are opaque cubes. Store the stable material ID in COLOR,
	# so the native C++ mesher can merge equal coplanar faces and build colliders.
	grass_material = ShaderMaterial.new()
	grass_material.shader = preload("res://voxel3d/terrain.gdshader")
	grass_material.set_shader_parameter("grass_detail",preload("res://voxel3d/grass_detail.png"))
	grass_material.set_shader_parameter("grass_detail_strength",1.0)
	grass_material.set_shader_parameter("grass_tile_metres",2.0)
	grass_material.set_shader_parameter("rock_detail",preload("res://voxel3d/rock_detail.png"))
	grass_material.set_shader_parameter("soil_detail",preload("res://voxel3d/soil_detail.png"))
	grass_material.set_shader_parameter("sand_detail",preload("res://voxel3d/sand_detail.png"))
	grass_material.set_shader_parameter("mud_detail",preload("res://voxel3d/mud_detail.png"))
	grass_material.set_shader_parameter("gravel_detail",preload("res://voxel3d/gravel_detail.png"))
	grass_material.set_shader_parameter("moss_detail",preload("res://voxel3d/moss_detail.png"))
	grass_material.set_shader_parameter("ore_mask",preload("res://voxel3d/ore_mask.png"))
	grass_material.set_shader_parameter("snow_detail",preload("res://voxel3d/snow_detail.png"))
	grass_material.set_shader_parameter("ice_detail",preload("res://voxel3d/ice_detail.png"))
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
	if not preview_only: enable_viewer()
	objects_root = Node3D.new()
	add_child(objects_root)
	if not cave or not legacy:
		water = MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://voxel3d/water.gdshader")
		water.material_override=mat
		water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
		if prepared.has("water"): apply_water_data(prepared["water"])
		else: rebuild_water()

func enable_viewer() -> void:
	if is_instance_valid(viewer): return
	viewer = VoxelViewer.new()
	viewer.view_distance = S.VIEW_M
	add_child(viewer)
	viewer.position = Vector3(0,2,0)
	if not generator.legacy:
		# Visual distance may grow with aspect ratio; collision distance must not.
		viewer.requires_collisions=false
		collision_viewer=VoxelViewer.new()
		collision_viewer.requires_visuals=false
		collision_viewer.requires_collisions=true
		collision_viewer.view_distance=ceili(MobConfig.SIM_FAR)
		viewer.add_child(collision_viewer)

func disable_viewer() -> void:
	if is_instance_valid(viewer): viewer.free()
	viewer=null
	collision_viewer=null

func set_pick_enabled(enabled: bool) -> void:
	pick_enabled=enabled
	for body: Variant in objects.values():
		if is_instance_valid(body) and body is CollisionObject3D: body.collision_layer=2 if enabled else 0

# Worker prepares immutable generator arrays and water mesh inputs, no Nodes.
static func prepare_sector(seed_number: int,is_cave: bool,delta: Dictionary,page: Vector2i) -> Dictionary:
	var gen := Generator.new()
	gen.configure_uncached(seed_number,is_cave,delta,page)
	return {"generator":gen,"water":water_data(gen,delta)}

var wet_columns: int = 0
var water_quads: int = 0

func fluid_level(p: Vector2i) -> int:
	if not S.valid_voxel(p):
		var direction := Vector2i(floori(float(p.x+S.VOXEL_HALF)/S.SECTOR_VOXELS),floori(float(p.y+S.VOXEL_HALF)/S.SECTOR_VOXELS))
		var target: Node3D=neighbors.get(direction)
		if is_instance_valid(target): return int(target.fluid_level(p-direction*S.SECTOR_VOXELS))
	return generator.fluid_at(p,voxel_height(p))

# Actual rendered water plane; lava/dry columns never qualify.
# Conservative whole-body footprint for the approved swimming poses.
func swim_profile(pos: Vector3) -> Vector2:
	var center_level := fluid_level(S.voxel_at(pos))
	if center_level==Rules.NO_FLUID or center_level<0: return Vector2(-INF,0.0)
	var surface := float(center_level)*S.VOXEL_M+0.025
	var depth := surface-surface_y_at(pos)
	if depth<0.63: return Vector2(surface,0.0)
	for dx: float in [-1.0,-0.5,0.0,0.5,1.0]:
		for dz: float in [-1.0,-0.5,0.0,0.5,1.0]:
			if dx*dx+dz*dz>1.01 or (dx==0.0 and dz==0.0): continue
			var sample := pos+Vector3(dx,0,dz)
			if fluid_level(S.voxel_at(sample))!=center_level: return Vector2(surface,0.0)
			depth=minf(depth,surface-surface_y_at(sample))
	return Vector2(surface,maxf(0.0,depth))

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

static func sample_height(gen: Generator,delta: Dictionary,p: Vector2i) -> int:
	return clampi(gen.base_height(p)+int(delta.get(S.key(S.nav_from_voxel(p)),0)),1,gen.height_limit())

static func sample_fluid(gen: Generator,delta: Dictionary,p: Vector2i) -> int:
	return gen.fluid_at(p,sample_height(gen,delta,p))

static func sample_river_style(gen: Generator,delta: Dictionary,p: Vector2i) -> Color:
	var level := sample_fluid(gen,delta,p)
	var depth := clampf(float(absi(level)-sample_height(gen,delta,p)+1)/4.0,0.0,1.0)
	var edge := false
	for d: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
		if sample_fluid(gen,delta,p+d)!=level: edge=true
	return Color(depth,1.0 if edge else 0.0,1.0 if level<0 else 0.0)

static func water_data(gen: Generator,delta: Dictionary) -> Dictionary:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var normals := PackedVector3Array()
	var wet := 0
	var quads := 0
	for z: int in range(-S.VOXEL_HALF,S.VOXEL_HALF):
		var x := -S.VOXEL_HALF
		while x<S.VOXEL_HALF:
			var p := Vector2i(x,z)
			var level := sample_fluid(gen,delta,p)
			if level==Rules.NO_FLUID:
				x+=1
				continue
			var first := x
			var style := sample_river_style(gen,delta,p)
			x+=1
			while x<S.VOXEL_HALF and sample_fluid(gen,delta,Vector2i(x,z))==level and sample_river_style(gen,delta,Vector2i(x,z))==style: x+=1
			var y := float(absi(level))*S.VOXEL_M+0.025
			var a := Vector3(first*S.VOXEL_M,y,z*S.VOXEL_M)
			var b := Vector3(x*S.VOXEL_M,y,z*S.VOXEL_M)
			var c := Vector3(x*S.VOXEL_M,y,(z+1)*S.VOXEL_M)
			var d := Vector3(first*S.VOXEL_M,y,(z+1)*S.VOXEL_M)
			for point: Vector3 in [a,b,c,a,c,d]:
				vertices.append(point); colors.append(style); normals.append(Vector3.UP)
			wet+=x-first
			quads+=1
	return {"vertices":vertices,"colors":colors,"normals":normals,"wet":wet,"quads":quads}

func apply_water_data(data: Dictionary) -> void:
	wet_columns=int(data["wet"]); water_quads=int(data["quads"])
	if not is_instance_valid(water): return
	if water_quads==0:
		water.mesh=null
		return
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=data["vertices"]
	arrays[Mesh.ARRAY_COLOR]=data["colors"]
	arrays[Mesh.ARRAY_NORMAL]=data["normals"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	water.mesh=mesh

func rebuild_water() -> void:
	if is_instance_valid(water): apply_water_data(water_data(generator,heights))

func base_height_at(p: Vector2i) -> int:
	return generator.base_height(S.nav_sample(p))

func voxel_height(p: Vector2i) -> int:
	if not S.valid_voxel(p) and not generator.legacy:
		var direction := Vector2i(floori(float(p.x+S.VOXEL_HALF)/S.SECTOR_VOXELS),floori(float(p.y+S.VOXEL_HALF)/S.SECTOR_VOXELS))
		var target: Node3D=neighbors.get(direction)
		if is_instance_valid(target): return int(target.voxel_height(p-direction*S.SECTOR_VOXELS))
		p=Vector2i(clampi(p.x,-S.VOXEL_HALF,S.VOXEL_HALF-1),clampi(p.y,-S.VOXEL_HALF,S.VOXEL_HALF-1))
	return sample_height(generator,heights,p)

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

# Capture immutable packed data only. Sparse occupancy/edits are copied on the
# main thread; all fine-column expansion happens in an isolated worker.
func navigation_snapshot() -> Dictionary:
	if not nav_snapshot.is_empty(): return nav_snapshot
	var blocked := PackedByteArray()
	var delta := PackedInt32Array()
	blocked.resize(NavSearch.COUNT)
	delta.resize(NavSearch.COUNT)
	for p: Vector2i in occupied:
		if S.valid_nav(p): blocked[id_at(p)]=1
	for key: String in heights:
		var parts := key.split(":")
		var p := Vector2i(int(parts[0]),int(parts[1]))
		if S.valid_nav(p): delta[id_at(p)]=int(heights[key])
	nav_snapshot={"base":generator.base_levels,"roofs":generator.roof_levels,"fluids":generator.fluid_levels,"edits":delta,"blocked":blocked,"cave":cave,"legacy":generator.legacy,"limit":generator.height_limit(),"revision":nav_revision}
	return nav_snapshot

func rebuild_navigation() -> void:
	nav_snapshot={}
	nav_index={}
	nav_revision+=1
	if nav_index_job!=null: nav_index_job.cancel()
	# A topology revision cannot publish a stale route.
	for record: Dictionary in nav_jobs.values(): record.job.cancel()
	nav_pending.clear()
	nav_results.clear()

func cancel_path(channel: String) -> void:
	nav_pending.erase(channel)
	nav_results.erase(channel)
	if nav_jobs.has(channel): nav_jobs[channel].job.cancel()

func request_path(channel: String, from: Vector2i, targets: Array[Vector2i]) -> int:
	var start := Time.get_ticks_usec()
	cancel_path(channel)
	nav_serial+=1
	var token := nav_serial
	nav_pending[channel]={"token":token,"from":from,"targets":targets.duplicate(),"snapshot":navigation_snapshot()}
	pump_navigation()
	nav_peak_submit_usec=maxi(nav_peak_submit_usec,Time.get_ticks_usec()-start)
	return token

func pump_navigation(dispatch: bool=true) -> void:
	# Index is published only after its worker has finished, then immutable.
	if nav_index_job!=null and not nav_index_job.thread.is_alive():
		nav_index_job.thread.wait_to_finish()
		if nav_index_job.revision==nav_revision and not nav_index_job.is_cancelled():
			nav_index=nav_index_job.hierarchy
			nav_index_build_usec=nav_index_job.build_usec
			print("TAMU_HPA_INDEX revision=",nav_revision," build_usec=",nav_index_build_usec," components=",nav_index.get("reps",PackedInt32Array()).size())
		nav_index_job=null
	# Never join an active thread during gameplay.
	for channel: String in nav_jobs.keys():
		var record: Dictionary=nav_jobs[channel]
		var job: NavSearch=record.job
		if job.thread.is_alive(): continue
		job.thread.wait_to_finish()
		nav_jobs.erase(channel)
		if job.revision==nav_revision and not job.is_cancelled() and not nav_pending.has(channel):
			nav_last_usec=job.elapsed_usec
			nav_last_expanded=job.expanded
			nav_last_abstract=job.abstract_expanded
			nav_last_first_usec=job.first_usec if job.first_usec>0 else job.elapsed_usec
			nav_last_mode=job.mode
			nav_results[channel]={"token":record.token,"path":job.result,"revision":job.revision,"from":record.from}
	if not dispatch: return
	# Keep player dispatch independent of the shared mob worker cap. At
	# most two non-player search threads are alive, including cancelled ones.
	var running_mobs := nav_jobs.size()-(1 if nav_jobs.has("player") else 0)
	for peer: Node in nav_peers:
		if is_instance_valid(peer) and peer!=self: running_mobs+=peer.nav_jobs.size()-int(peer.nav_jobs.has("player"))
	var channels := nav_pending.keys()
	if nav_pending.has("player"):
		channels.erase("player"); channels.push_front("player")
	for channel: String in channels:
		if nav_jobs.has(channel): continue
		if channel!="player" and running_mobs>=MobConfig.MAX_MOB_NAV_WORKERS: continue
		var request: Dictionary=nav_pending[channel]
		nav_pending.erase(channel)
		var job := NavSearch.new(request.snapshot,nav_index)
		var error := job.thread.start(job.solve.bind(request.from,request.targets,channel=="player"),Thread.PRIORITY_LOW)
		if error==OK:
			nav_jobs[channel]={"job":job,"token":request.token,"from":request.from}
			if channel!="player":
				running_mobs+=1; nav_peak_mob_workers=maxi(nav_peak_mob_workers,running_mobs)
		else:
			# Do not fall back to a blocking solve if the platform rejects a thread.
			push_warning("Navigation worker start failed: "+error_string(error))
			nav_results[channel]={"token":request.token,"path":PackedVector2Array(),"revision":nav_revision,"from":request.from}
	# Start warming after dispatching interactive work. On cold queries the old
	# lazy solver stays available off-thread, never blocking the game loop.
	var index_available := true
	for peer: Node in nav_peers:
		if is_instance_valid(peer) and peer!=self and peer.nav_index_job!=null: index_available=false; break
	if index_available and nav_index_job==null and nav_index_attempted!=nav_revision:
		nav_index_attempted=nav_revision
		var job := NavSearch.new(navigation_snapshot())
		if job.thread.start(job.build_hierarchy,Thread.PRIORITY_LOW)==OK:
			nav_index_job=job
		else: push_warning("HPA index worker start failed")

func take_path_prefix(channel: String, token: int) -> PackedVector2Array:
	if not nav_jobs.has(channel) or nav_pending.has(channel): return PackedVector2Array()
	var record: Dictionary=nav_jobs[channel]
	var job: NavSearch=record.job
	if record.token!=token or job.revision!=nav_revision or job.is_cancelled(): return PackedVector2Array()
	return job.take_prefix()

func take_path(channel: String, token: int) -> Dictionary:
	if not nav_results.has(channel): return {}
	var record: Dictionary=nav_results[channel]
	nav_results.erase(channel)
	return record if record.token==token and record.revision==nav_revision else {}

func _exit_tree() -> void:
	if nav_index_job!=null:
		nav_index_job.cancel()
		nav_index_job.thread.wait_to_finish()
		nav_index_job=null
	# Cancellation is checked every 32 expansions; the worker owns only data.
	for record: Dictionary in nav_jobs.values(): record.job.cancel()
	for record: Dictionary in nav_jobs.values(): record.job.thread.wait_to_finish()
	nav_jobs.clear()
	nav_pending.clear()
	nav_results.clear()

func adjacent_targets(to: Vector2i) -> Array[Vector2i]:
	return [to+Vector2i.LEFT,to+Vector2i.RIGHT,to+Vector2i.UP,to+Vector2i.DOWN]

# Synchronous entry point for headless correctness/benchmark tests only.
# Runtime input and AI use request_path / take_path.
func path(from: Vector2i,to: Vector2i) -> PackedVector2Array:
	var job := NavSearch.new(navigation_snapshot(),nav_index)
	var result := job.solve(from,[to])
	nav_last_expanded=job.expanded
	nav_last_usec=job.elapsed_usec
	return result

func adjacent_path(from: Vector2i,to: Vector2i) -> PackedVector2Array:
	var job := NavSearch.new(navigation_snapshot(),nav_index)
	return job.solve(from,adjacent_targets(to))

## One edit covers one 0.8m interaction patch, one 0.2m layer only.
## Native coordinates are never confused with navigation/world coordinates.
func edit(p: Vector2i,amount: int) -> bool:
	if not passable(p) or reserved.has(p) or mob_step_reservations.has(p) or p==player_cell or cave or absi(amount)!=1:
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
	rebuild_decor(p)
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
	root.collision_layer = 2 if pick_enabled else 0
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
			# Preserve resource positions, save IDs and occupancy; select four species deterministically.
			var former: String = ["oak","pine","autumn","young","old"][posmod(p.x*17+p.y*11,5)]
			if p==Vector2i(2,0): former="oak"
			if family_override in VoxelTrees.FAMILIES: former=family_override
			var family: String = {"pine":"pine","young":"pine","oak":"oak","autumn":"birch","old":"willow","willow":"willow","birch":"birch"}[former]
			var visual_family := VoxelTrees.Hybrid.variant(p,family)
			tree_canopies[id]=VoxelTrees.spawn(root,visual_family)
			var source_mesh: Mesh = VoxelTrees.source(visual_family)["full"]
			shape.size.y=source_mesh.get_aabb().end.y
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
	object_revision+=1
	if block:
		occupied[p] = id
	return root

# Resolve all wood columns against actual 20cm terrain, then build a shared
# 80cm navigation/pick footprint. Reject steep, wet, occupied and path sites.
func fallen_layout(p: Vector2i, columns: Dictionary, protected: Vector2i) -> Dictionary:
	if cave or columns.is_empty() or not inside(p): return {}
	var offset := p*S.NAV_VOXELS+Vector2i(2,2)
	var anchor := center(p)
	var footprint: Dictionary = {}
	var lift := -INF
	var low := INF
	var high := -INF
	for key: Vector2i in columns:
		var v := offset+key
		var q := S.nav_from_voxel(v)
		if not S.valid_voxel(v) or not inside(q) or q.length()<5.0 or q==protected or occupied.has(q) or reserved.has(q):
			return {}
		var h := voxel_height(v)
		if wet_voxel(v) or generator.surface_type(v,h)==7: return {}
		var ground := h*S.VOXEL_M-anchor.y
		low=minf(low,ground)
		high=maxf(high,ground)
		if high-low>0.41: return {}
		var span: Vector2 = columns[key]
		lift=maxf(lift,ground-span.x)
		if footprint.has(q):
			var prev: Vector2 = footprint[q]
			span=Vector2(minf(prev.x,span.x),maxf(prev.y,span.y))
		footprint[q]=span
	return {"lift":lift,"footprint":footprint}

func spawn_fallen(id: String, p: Vector2i, family: String, turn: int, layout: Dictionary) -> StaticBody3D:
	if layout.is_empty() or objects.has(id): return null
	var root := StaticBody3D.new()
	root.collision_layer=2 if pick_enabled else 0
	root.collision_mask=0
	root.set_meta("id",id)
	root.set_meta("kind","fallen_tree")
	root.set_meta("cell",p)
	var footprint: Dictionary = layout["footprint"]
	root.set_meta("fallen_cells",footprint.keys())
	objects_root.add_child(root)
	root.position=center(p)
	VoxelTrees.spawn_fallen(root,family,turn,float(layout["lift"]))
	for q: Vector2i in footprint:
		var span: Vector2 = footprint[q]
		var shape := BoxShape3D.new()
		shape.size=Vector3(S.NAV_M,maxf(0.10,span.y-span.x),S.NAV_M)
		var pick := CollisionShape3D.new()
		pick.shape=shape
		var xz := center(q)-root.position
		pick.position=Vector3(xz.x,float(layout["lift"])+(span.x+span.y)*0.5,xz.z)
		root.add_child(pick)
		occupied[q]=id
	objects[id]=root
	object_revision+=1
	return root

# Loose branches are pickable but do not block navigation. Reserve only their
# construction/terrain patch, so later editing cannot bury a collectible.
func branch_site(p: Vector2i) -> bool:
	if cave or not passable(p) or reserved.has(p) or not dry(p) or not flat_patch(p): return false
	if generator.surface_type(S.nav_sample(p),height_at(p))==7: return false
	for node: Node3D in objects.values():
		if node.get_meta("cell")==p: return false
	for z: int in range(S.NAV_VOXELS):
		for x: int in range(S.NAV_VOXELS):
			if wet_voxel(p*S.NAV_VOXELS+Vector2i(x,z)): return false
	return true

func spawn_branch(record: Dictionary) -> StaticBody3D:
	var id := str(record["id"])
	var p := Vector2i(int(record["x"]),int(record["z"]))
	if objects.has(id) or not branch_site(p): return null
	var family := str(record["family"])
	var data := VoxelTrees.branch_data(family,int(record["style"]))
	if data.is_empty(): return null
	var mesh: Mesh = data["mesh"]
	var pose := VoxelTrees.branch_pose(data,int(record["turn"]))
	var bounds := pose*mesh.get_aabb()
	if bounds.size.x>S.NAV_M-0.04 or bounds.size.z>S.NAV_M-0.04: return null
	var root := StaticBody3D.new()
	root.collision_layer=2 if pick_enabled else 0
	root.collision_mask=0
	root.set_meta("id",id)
	root.set_meta("kind","branch")
	root.set_meta("cell",p)
	root.set_meta("branch_source",family)
	root.set_meta("branch_parent",str(record["parent"]))
	root.set_meta("branch_style",int(record["style"]))
	root.set_meta("branch_turn",int(record["turn"]))
	objects_root.add_child(root)
	root.position=center(p)
	var visual := MeshInstance3D.new()
	visual.name="LooseBranch"
	visual.mesh=mesh
	visual.transform=pose
	root.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size=Vector3(maxf(bounds.size.x,0.24),maxf(bounds.size.y,0.16),maxf(bounds.size.z,0.24))
	var pick := CollisionShape3D.new()
	pick.shape=shape
	pick.position=bounds.get_center()
	root.add_child(pick)
	reserved[p]=id
	objects[id]=root
	object_revision+=1
	return root

func interaction_position(body: Node3D, actor: Vector3) -> Vector3:
	if not body.has_meta("fallen_cells"): return body.position
	var best := body.position
	var distance := INF
	for q: Vector2i in body.get_meta("fallen_cells"):
		var point := center(q)
		var d := actor.distance_squared_to(point)
		if d<distance:
			best=point
			distance=d
	return best

func interaction_targets(body: Node3D) -> Array[Vector2i]:
	if body.has_meta("branch_source"):
		var p: Vector2i = body.get_meta("cell")
		var targets := adjacent_targets(p)
		targets.append(p)
		return targets
	if not body.has_meta("fallen_cells"): return adjacent_targets(body.get_meta("cell"))
	var result: Array[Vector2i] = []
	for q: Vector2i in body.get_meta("fallen_cells"):
		for target: Vector2i in adjacent_targets(q):
			if passable(target) and not result.has(target): result.append(target)
	return result

func remove_object(id: String) -> void:
	var body: Node3D = objects.get(id)
	if body == null:
		return
	var p: Vector2i = body.get_meta("cell")
	if occupied.get(p) == id:
		occupied.erase(p)
	for q: Vector2i in body.get_meta("fallen_cells",[]):
		if occupied.get(q)==id: occupied.erase(q)
	if reserved.get(p)==id and body.has_meta("branch_source"): reserved.erase(p)
	objects.erase(id)
	object_revision+=1
	tree_canopies.erase(id)
	if body.has_meta("voxel_batched"):
		rebuild_tree_batches()
	var blocks_navigation := not body.has_meta("branch_source")
	body.queue_free()
	if blocks_navigation: rebuild_navigation()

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
			if not passable(q) or reserved.has(q) or mob_step_reservations.has(q) or q == player_cell or not dry(q) or height_at(q) != height_at(p) or not flat_patch(q):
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
	if not batch_static:
		rebuild_decor(p,1 if kind=="cabin" else 0)
		rebuild_navigation()

## Noninteractive ground detail is grouped into spatial batches. No physics or per-frame nodes.
func rebuild_decor(changed: Vector2i = Vector2i(999,999), extent: int = 0, incremental: bool=false) -> void:
	if cave: return
	if is_instance_valid(decor_root): decor_root.free()
	decor_root=Node3D.new()
	decor_root.name="GroundDetail"
	add_child(decor_root)
	decoration_count=0
	decor_build_batches={}
	decor_build_keys=[]
	decor_build_cursor=0; decor_publish_cursor=0
	decor_build_rng.seed=sector_seed+501
	decor_build_changed=changed; decor_build_extent=extent
	decor_build_pending=true
	if not incremental:
		while not advance_base_decor(1000000000,1900,1000): pass
		if is_instance_valid(vegetation):
			while not vegetation.advance_build(100,1000000000): pass
		decoration_count=decoration_base_count+(vegetation.plant_count if is_instance_valid(vegetation) else 0)

func sample_base_decor(attempt: int) -> void:
	var p:=Vector2i(decor_build_rng.randi_range(-39,39),decor_build_rng.randi_range(-39,39))
	if p.length()<2.5 or not passable(p) or reserved.has(p) or not dry(p): return
	var position_xz:=S.nav_center(p)+Vector2(decor_build_rng.randf_range(-0.27,0.27),decor_build_rng.randf_range(-0.27,0.27))
	var voxel:=S.voxel_at(Vector3(position_xz.x,0,position_xz.y))
	var h:=voxel_height(voxel)
	if not generator.surface_type(voxel,h) in [1,6,8]: return
	var kind: String="flowers" if attempt%11==0 else ("mushrooms" if attempt%31==0 else "grass")
	var tile:=Vector2i(floori(position_xz.x/12.8),floori(position_xz.y/12.8))
	var key: String=kind+":"+str(tile)
	var scale_value:=decor_build_rng.randf_range(0.7,1.15)
	var basis:=Basis(Vector3.UP,decor_build_rng.randf_range(0,TAU)).scaled(Vector3.ONE*scale_value)
	if kind=="grass" and not generator.legacy: return
	if not decor_build_batches.has(key): decor_build_batches[key]={"kind":kind,"transforms":[]}
	decor_build_batches[key].transforms.append(Transform3D(basis,Vector3(position_xz.x,h*S.VOXEL_M,position_xz.y)))
	decoration_count+=1

func publish_base_decor(data: Dictionary) -> void:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=Models.get_mesh(data.kind)
	mm.instance_count=data.transforms.size()
	for i: int in range(mm.instance_count): mm.set_instance_transform(i,data.transforms[i])
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	decor_root.add_child(node)

func advance_base_decor(budget_usec: int=2000,max_samples: int=128,max_batches: int=4) -> bool:
	if not decor_build_pending: return true
	var began := Time.get_ticks_usec()
	var count := 0
	while decor_build_cursor<1900 and count<max_samples and (count==0 or Time.get_ticks_usec()-began<budget_usec):
		sample_base_decor(decor_build_cursor)
		decor_build_cursor+=1; count+=1
	if decor_build_cursor<1900: return false
	if decor_build_keys.is_empty(): decor_build_keys=decor_build_batches.keys()
	count=0
	while decor_publish_cursor<decor_build_keys.size() and count<max_batches and (count==0 or Time.get_ticks_usec()-began<budget_usec):
		publish_base_decor(decor_build_batches[decor_build_keys[decor_publish_cursor]])
		decor_publish_cursor+=1; count+=1
	if decor_publish_cursor<decor_build_keys.size(): return false
	decoration_base_count=decoration_count
	decor_build_batches.clear(); decor_build_keys.clear()
	decor_build_pending=false
	if not generator.legacy:
		if decor_build_changed==Vector2i(999,999) or not is_instance_valid(vegetation):
			if is_instance_valid(vegetation): vegetation.free()
			vegetation=Vegetation.new()
			vegetation.name="VegetationB01B02B03"
			add_child(vegetation)
			vegetation.build(self,true)
		else:
			vegetation.rebuild_near(decor_build_changed,decor_build_extent)
	return true

func advance_decor_build() -> bool:
	if decor_build_pending:
		advance_base_decor()
		return false
	if not is_instance_valid(vegetation): return true
	var done := vegetation.advance_build(1,2000)
	decoration_count=decoration_base_count+vegetation.plant_count
	return done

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
