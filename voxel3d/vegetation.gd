extends Node3D
## B01–B03. Immutable ground cards, sparse swept-contact index, bounded shared
## curved mesh pool. No physics, per-plant nodes, save entries or dynamic shadows.
const S = preload("res://voxel3d/scale.gd")
const ATLAS = preload("res://voxel3d/vegetation_atlas.png")
const STEP := 0.4
const REGION_CELLS := 16
const RECOVERY := 4.0
const TICK := 1.0 / 12.0
const POOL_LIMIT := 128
const ASPECTS := [1.53,1.18,1.57,1.41,1.41,0.66,0.68,0.67,0.68,0.69,0.96,1.05,1.03,1.07,0.96]
var records: Dictionary = {}
var batches: Dictionary = {}
var active: Dictionary = {}
var active_keys: Array[Vector2i] = []
var previous: Dictionary = {}
var plant_count := 0
var family_counts := [0,0,0]
var peak_active := 0
var checked_last := 0
var static_mesh: ArrayMesh
var curved_mesh: ArrayMesh
var pool: MultiMesh
var pool_node: MultiMeshInstance3D
var shadow_mesh: PlaneMesh
var elapsed := 0.0
var tick_accum := 0.0
var patches := FastNoiseLite.new()
var palettes := FastNoiseLite.new()
var world_ref: Variant
var build_cursor := 100

static func card_mesh(segments: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane: int in range(2):
		var across := Vector3.RIGHT if plane == 0 else Vector3.BACK
		var normal := Vector3.BACK if plane == 0 else Vector3.LEFT
		for j: int in range(segments):
			var lo := float(j)/float(segments)
			var hi := float(j+1)/float(segments)
			for uv: Vector2 in [Vector2(0,1-lo),Vector2(1,1-lo),Vector2(1,1-hi),Vector2(0,1-lo),Vector2(1,1-hi),Vector2(0,1-hi)]:
				st.set_uv(uv)
				st.set_normal(normal)
				st.add_vertex(across*(uv.x-0.5)+Vector3.UP*(1.0-uv.y))
	return st.commit()

func build(world: Variant,incremental: bool=false) -> void:
	world_ref = world
	var material := ShaderMaterial.new()
	material.shader = preload("res://voxel3d/vegetation.gdshader")
	material.set_shader_parameter("atlas", ATLAS)
	static_mesh = card_mesh(1)
	static_mesh.surface_set_material(0,material)
	curved_mesh = card_mesh(4)
	curved_mesh.surface_set_material(0,material)
	shadow_mesh = PlaneMesh.new()
	shadow_mesh.size=Vector2.ONE
	var shadow_material := ShaderMaterial.new()
	shadow_material.shader=preload("res://voxel3d/vegetation_shadow.gdshader")
	shadow_mesh.material=shadow_material
	pool_node=make_batch(curved_mesh,POOL_LIMIT,true)
	pool_node.name="TemporaryBentPlants"
	pool=pool_node.multimesh
	pool.visible_instance_count=0
	# Pool is visible only when it contains visible contacts. Conservative bounds.
	pool.custom_aabb=AABB(Vector3(-33,-1,-33),Vector3(66,60,66))
	patches.seed=world.seed_value+271
	patches.frequency=0.19
	palettes.seed=world.seed_value+272
	palettes.frequency=0.075
	build_cursor=0
	if not incremental:
		while not advance_build(100,1000000000): pass

# Spatial batches are published under a small per-frame budget. A single
# region is the minimum work unit and no expensive loop is run on activation.
func advance_build(max_regions: int=3,budget_usec: int=2500) -> bool:
	var began := Time.get_ticks_usec()
	var built := 0
	while build_cursor<100 and built<max_regions and (built==0 or Time.get_ticks_usec()-began<budget_usec):
		var p := Vector2i(build_cursor%10-5,int(build_cursor/10)-5)
		build_region(p)
		build_cursor+=1; built+=1
	return build_cursor>=100

func reset_contacts() -> void:
	for key: Vector2i in active_keys.duplicate(): release(key)
	previous.clear()

func make_batch(mesh: Mesh, count: int, custom: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=custom
	mm.mesh=mesh
	mm.instance_count=count
	var node := MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

static func custom_data(id: int, palette: int, direction: float = 0.0, amount: float = 0.0) -> Color:
	# Compatibility packs per-instance custom values to 8 bits per channel.
	return Color(float(id)/255.0,float(palette)/255.0,fposmod(direction,TAU)/TAU,clampf(amount,0,1))

func build_region(region: Vector2i) -> void:
	var world: Variant=world_ref
	var rng := RandomNumberGenerator.new()
	rng.seed=world.sector_seed+region.x*73856093+region.y*19349663+789
	var keys: Array[Vector2i]=[]
	var data: Array[Dictionary]=[]
	for z: int in range(REGION_CELLS):
		for x: int in range(REGION_CELLS):
			var key := region*REGION_CELLS+Vector2i(x,z)
			var xz := (Vector2(key)+Vector2(0.5,0.5))*STEP+Vector2(rng.randf_range(-0.11,0.11),rng.randf_range(-0.11,0.11))
			var chance := rng.randf()
			var variant := rng.randi_range(0,4)
			var yaw := rng.randf_range(0,TAU)
			var size := rng.randf_range(0.82,1.18)
			var fern_chance := rng.randf()
			var p := Vector3(xz.x,0,xz.y)
			var nav := S.nav_at(p)
			var voxel := S.voxel_at(p)
			if not world.passable(nav) or world.reserved.has(nav) or world.wet_voxel(voxel): continue
			var h: int=world.voxel_height(voxel)
			if not world.generator.surface_type(voxel,h) in [1,6,8]: continue
			var global_xz: Vector2=xz+Vector2(world.sector)*S.SECTOR_METRES
			var field := patches.get_noise_2d(global_xz.x,global_xz.y)
			var family := 0
			if field>0.14 and chance<clampf((field-0.10)*3.1,0.0,0.9): family=1
			elif field< -0.10 and fern_chance<0.035: family=2
			elif chance>0.93: continue
			var id := family*5+variant
			var height := float([0.33,1.06,0.76][family])*size
			var width := height*float(ASPECTS[id])
			p.y=float(h)*S.VOXEL_M+0.004
			var palette := clampi(floori((palettes.get_noise_2d(global_xz.x,global_xz.y)*1.65+1.0)*2.5),0,4)
			var basis := Basis(Vector3.UP,yaw)*Basis.from_scale(Vector3(width,height,width))
			var tr := Transform3D(basis,p)
			keys.append(key)
			data.append({"transform":tr,"id":id,"family":family,"palette":palette,"yaw":yaw,"width":width,"height":height,"region":region,"slot":keys.size()-1})
			family_counts[family]+=1
	if keys.is_empty(): return
	var cards := make_batch(static_mesh,keys.size(),true)
	var shadows := make_batch(shadow_mesh,keys.size(),false)
	cards.name="Plants_%d_%d" % [region.x,region.y]
	shadows.name="PlantShadows_%d_%d" % [region.x,region.y]
	batches[region]={"cards":cards,"shadows":shadows,"keys":keys}
	for i: int in range(keys.size()):
		var item: Dictionary=data[i]
		var tr: Transform3D=item.transform
		records[keys[i]]=item
		cards.multimesh.set_instance_transform(i,tr)
		cards.multimesh.set_instance_custom_data(i,custom_data(item.id,item.palette))
		var diameter: float=clampf(float(item.width)*0.76,0.08,0.34)
		# Keep the baked contact spot within its own 20cm terrain column.
		var vx := S.voxel_at(tr.origin)
		var vcenter := (Vector2(vx)+Vector2(0.5,0.5))*S.VOXEL_M
		var shadow_pos := Vector3(vcenter.x,tr.origin.y+0.003,vcenter.y)
		shadows.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(minf(diameter,0.18),1,minf(diameter,0.18))),shadow_pos))
	plant_count+=keys.size()

func rebuild_near(nav: Vector2i, extent: int) -> void:
	var first := Vector2(nav-Vector2i.ONE*extent)*S.NAV_M
	var last := Vector2(nav+Vector2i.ONE*(extent+1))*S.NAV_M
	var a := Vector2i(floori(first.x/(STEP*REGION_CELLS)),floori(first.y/(STEP*REGION_CELLS)))
	var b := Vector2i(floori((last.x-0.001)/(STEP*REGION_CELLS)),floori((last.y-0.001)/(STEP*REGION_CELLS)))
	for z: int in range(a.y,b.y+1):
		for x: int in range(a.x,b.x+1):
			var region := Vector2i(x,z)
			if batches.has(region):
				var batch: Dictionary=batches[region]
				for key: Vector2i in batch["keys"]:
					if active.has(key): release(key)
					family_counts[records[key].family]-=1
					records.erase(key)
					plant_count-=1
				batch.cards.free()
				batch.shadows.free()
				batches.erase(region)
			if absi(x)<=5 and absi(z)<=5 and x<5 and z<5: build_region(region)

func visible_plant(item: Dictionary, camera: Camera3D) -> bool:
	if camera==null: return true
	var tr: Transform3D=item.transform
	return camera.is_position_in_frustum(tr.origin+Vector3.UP*float(item.height)*0.5)

func activate(key: Vector2i, direction: Vector2, strength: float) -> void:
	var item: Dictionary=records[key]
	if not active.has(key):
		if active_keys.size()>=POOL_LIMIT: return
		var index := active_keys.size()
		active_keys.append(key)
		active[key]={"slot":index,"until":elapsed+RECOVERY,"strength":strength,"angle":0.0}
		var cards: MultiMesh=batches[item.region].cards.multimesh
		var tr: Transform3D=item.transform
		cards.set_instance_transform(item.slot,Transform3D(Basis.from_scale(Vector3.ONE*0.00001),tr.origin))
		pool.set_instance_transform(index,tr)
		pool.visible_instance_count=active_keys.size()
	var entry: Dictionary=active[key]
	entry.until=elapsed+RECOVERY
	entry.strength=maxf(float(entry.strength),strength)
	# Convert a world-space outward heading to the card's local yaw frame.
	entry.angle=atan2(direction.y,direction.x)+float(item.yaw)
	peak_active=maxi(peak_active,active_keys.size())

func release(key: Vector2i) -> void:
	var item: Dictionary=records[key]
	var cards: MultiMesh=batches[item.region].cards.multimesh
	cards.set_instance_transform(item.slot,item.transform)
	var index: int=active[key].slot
	var last: Vector2i=active_keys.pop_back()
	active.erase(key)
	if last!=key:
		active_keys[index]=last
		active[last].slot=index
		var other: Dictionary=records[last]
		pool.set_instance_transform(index,other.transform)
		var other_entry: Dictionary=active[last]
		var amount := float(other_entry.strength)*smoothstep(0.0,RECOVERY,float(other_entry.until)-elapsed)
		pool.set_instance_custom_data(index,custom_data(other.id,other.palette,other_entry.angle,amount))
	pool.visible_instance_count=active_keys.size()

func contact_segment(from: Vector3, to: Vector3, camera: Camera3D) -> void:
	var a := Vector2(from.x,from.z)
	var b := Vector2(to.x,to.z)
	var motion := b-a
	if motion.length_squared()<0.000225: return
	# Teleports/region switches are not swept across the world.
	if motion.length_squared()>4.0: return
	var lo := a.min(b)-Vector2.ONE*0.95
	var hi := a.max(b)+Vector2.ONE*0.95
	for z: int in range(floori(lo.y/STEP),floori(hi.y/STEP)+1):
		for x: int in range(floori(lo.x/STEP),floori(hi.x/STEP)+1):
			var key := Vector2i(x,z)
			if not records.has(key): continue
			var item: Dictionary=records[key]
			if not visible_plant(item,camera): continue
			checked_last+=1
			var tr: Transform3D=item.transform
			var t := clampf((Vector2(tr.origin.x,tr.origin.z)-a).dot(motion)/motion.length_squared(),0,1)
			if absf(tr.origin.y-lerpf(from.y,to.y,t))>0.45: continue
			var outward := Vector2(tr.origin.x,tr.origin.z)-(a+motion*t)
			var distance := outward.length()
			var reach := 0.30+float(item.width)*0.55
			if distance>=reach: continue
			if distance<0.001: outward=Vector2(-motion.y,motion.x).normalized() if posmod(x+z,2)==0 else Vector2(motion.y,-motion.x).normalized()
			else: outward/=distance
			var strength := clampf(1.0-distance/reach,0.25,1.0)
			# Tall grass opens laterally and never lies flat; short grass squashes more.
			activate(key,outward,strength)

func tick(delta: float, actors: Dictionary, camera: Camera3D) -> void:
	elapsed+=delta
	tick_accum+=delta
	if tick_accum<TICK: return
	tick_accum=0.0
	checked_last=0
	for id: Variant in previous.keys():
		if not actors.has(id): previous.erase(id)
	for id: Variant in actors:
		var pose: Vector3=actors[id]
		if previous.has(id): contact_segment(previous[id],pose,camera)
		previous[id]=pose
	for key: Vector2i in active_keys.duplicate():
		var item: Dictionary=records[key]
		var entry: Dictionary=active[key]
		var time_left: float=float(entry.until)-elapsed
		if time_left<=0.0 or not visible_plant(item,camera):
			release(key)
			continue
		var amount := float(entry.strength)*smoothstep(0.0,RECOVERY,time_left)
		pool.set_instance_custom_data(entry.slot,custom_data(item.id,item.palette,entry.angle,amount))
