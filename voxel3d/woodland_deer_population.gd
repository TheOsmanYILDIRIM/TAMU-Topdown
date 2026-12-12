extends Node3D
## Surface-only wildlife. Owns stable instance IDs, perception and movement;
## rendering is separate. No second player/enemy authority or save schema.
const World = preload("res://voxel3d/world.gd")
const C = preload("res://voxel3d/mob_config.gd")
const Runtime = preload("res://voxel3d/mob_runtime.gd")
var runtime: Runtime
var group_index := 0
const Visual = preload("res://voxel3d/woodland_deer.gd")
const Definition = preload("res://voxel3d/woodland_deer_definition.gd")
const S = preload("res://voxel3d/scale.gd")
const DIRECTIONS = C.DIRECTIONS
var definition := Definition.new()
var world: World
var removed: Dictionary
var animals: Dictionary = {}
var carcasses: Dictionary = {}
var rng := RandomNumberGenerator.new()
var herd_alarm := 0.0
var herd_danger := Vector3.ZERO

func gait_speed(a: Dictionary,gait: String) -> float:
	if gait=="run" and a["state"] in ["flee","hit"]:
		return C.deer_escape_speed(str(a.get("age","adult")),float(a["energy"]))
	return definition.run_speed if gait=="run" else (definition.trot_speed if gait=="trot" else definition.walk_speed)

func nearest_danger(body: Node3D,player_at: Vector3,other_threats: Dictionary) -> Vector3:
	var nearest := player_at
	var best := body.position.distance_squared_to(nearest)
	for key: String in other_threats:
		var p: Vector3=other_threats[key]
		var d := body.position.distance_squared_to(p)
		# A creeping predator is detected at short range; a charge, attack,
		# player or already remembered alarm still uses normal perception.
		if runtime!=null and d>C.C05_STALK_DETECT*C.C05_STALK_DETECT:
			var threat: Dictionary=runtime.records.get(key,{})
			if bool(threat.get("c05",false)) and threat.get("mode")=="stalk": continue
		if d<best: best=d; nearest=p
	return nearest

func raise_flight(a: Dictionary,at: Vector3) -> void:
	herd_alarm=definition.memory_seconds; herd_danger=at
	a["threat_memory"]=definition.memory_seconds; a["threat_at"]=at
	change(a,"flee","run")


func mob_species() -> String:
	return str(definition.id)

func mob_group() -> String:
	return C.group_id(mob_species(),group_index)

func setup(target: World,consumed: Dictionary,protected: Vector2i,seed_value: int,group: int=0,saved: Variant=null) -> void:
	group_index=group
	if mob_group().is_empty(): return
	world=target; removed=consumed; rng.seed=seed_value
	if saved is Dictionary:
		for id: String in saved.keys():
			if C.instance_group(id)!=mob_group(): continue
			if restore_live(id,saved[id]): saved.erase(id)
		return
	var candidates: Array[Vector2i] = []
	for radius: int in range(2,13):
		for z: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				if maxi(absi(x),absi(z))!=radius: continue
				var p := protected+Vector2i(x,z)
				if site_ok(p) and flat(p) and food_at(p): candidates.append(p)
		if candidates.size()>=definition.spawn_count*3: break
	for i: int in range(mini(definition.spawn_count,candidates.size())):
		var id := C.group_member_id(mob_species(),group_index,i)
		if removed.has(id): continue
		var p := candidates[i*2] if i*2<candidates.size() else candidates[i]
		spawn(id,p)

func site_ok(p: Vector2i, except: String = "") -> bool:
	if not Runtime.terrain_site(world,p,mob_species(),runtime if runtime!=null and runtime.initialized else null): return false
	if runtime!=null and runtime.initialized: return not runtime.mob_occupied(world,p,mob_species(),except)
	if not world.passable(p) or not world.dry(p) or world.reserved.has(p) or p==world.player_cell: return false
	var ids: Array=runtime.nearby_ids(world.center(p),3.2,"prey") if runtime!=null and runtime.initialized else animals.keys()
	for id: Variant in ids:
		if id==except: continue
		var a: Dictionary=animals.get(id,{})
		if a.is_empty() and runtime!=null: a=runtime.records.get(id,{})
		if a.is_empty() or float(a.get("health",0.0))<=0.0: continue
		if a.get("cell")==p or a.get("target")==p or p in a.get("route",[]): return false
	if runtime!=null and runtime.initialized: return not runtime.object_near(world,p,0,except)
	for id: Variant in world.objects:
		if id==except: continue
		var o: Node3D = world.objects[id]
		if is_instance_valid(o) and (o.get_meta("cell",Vector2i(999,999))==p or o.get_meta("hunt_edge",Vector2i(999,999))==p): return false
	return true

func food_at(p: Vector2i) -> bool:
	return world.generator.surface_type(S.nav_sample(p),world.base_height_at(p)) in [1,6,8,22,24]

func water_at(p: Vector2i) -> bool:
	for d: Vector2i in DIRECTIONS:
		if world.inside(p+d) and not world.dry(p+d): return true
	return false

func spawn(id: String,p: Vector2i) -> void:
	if C.instance_group(id)!=mob_group() or animals.has(id) or world.objects.has(id): return
	var body := StaticBody3D.new()
	body.name="WoodlandDeer_%s"%id.get_slice(":",2)
	body.collision_layer=2; body.collision_mask=0
	body.set_meta("id",id); body.set_meta("kind","woodland_deer"); body.set_meta("cell",p)
	body.set_meta("species_id",definition.id)
	body.set_meta("herd_id",mob_group())
	world.objects_root.add_child(body); body.position=world.center(p)
	var pick := CollisionShape3D.new()
	var shape := BoxShape3D.new(); shape.size=Vector3(0.45,1.20,1.25)
	pick.shape=shape; pick.position=Vector3(0,0.60,0.12); body.add_child(pick)
	var visual := Visual.new(); body.add_child(visual)
	visual.heading=float(posmod(p.x*17+p.y*3,4))*PI*0.5; visual.rotation.y=visual.heading
	visual.reset_motion(body.position,Callable(world,"surface_y_at"))
	world.objects[id]=body
	animals[id]={"body":body,"visual":visual,"pick":pick,"previous":body.position,"cell":p,"target":p,"home":p,"health":definition.max_health,"hunger":rng.randf_range(0.28,0.65),"thirst":rng.randf_range(0.15,0.48),"energy":1.0,"state":"idle","clip":"idle","time":0.0,"threat_memory":0.0,"decision":0.0,"threat_at":Vector3.ZERO,"speed":0.0}

# Restore only a valid, unoccupied cell. Failed materialization remains in
# the region snapshot, with the original ID and health, for the next load.
func restore_live(id: String,record: Dictionary) -> bool:
	var p := C.cell_value(record["cell"])
	if not site_ok(p,id) or not flat(p): return false
	spawn(id,p)
	if not animals.has(id): return false
	var a: Dictionary=animals[id]
	a["health"]=float(record["health"])
	a["home"]=C.cell_value(record["home"])
	for key: String in ["hunger","thirst","energy"]: a[key]=float(record[key])
	C.restore_life(id,a,record)
	return true

func capture_live_record(id: String) -> Dictionary:
	return C.capture_actor(id,animals[id],"surface") if animals.has(id) else {}

func save_live_records() -> Dictionary:
	var result: Dictionary={}
	for id: String in animals:
		var record := capture_live_record(id)
		if not record.is_empty(): result[id]=record
	return result

func suspend_live(id: String) -> bool:
	if not animals.has(id) or float(animals[id].get("threat_memory",0.0))>0.0: return false
	return Runtime.detach_live(world,animals,id)

func change(a: Dictionary,state: String,clip: String) -> void:
	if a["state"]!=state: a["time"]=0.0
	a["state"]=state; a["clip"]=clip

func choose_neighbor(id: String,a: Dictionary,mode: String,player_at: Vector3) -> Vector2i:
	var p: Vector2i = a["cell"]
	var best := p; var score := -INF
	var herd_center: Vector3=a["body"].position
	var herd_count := 0
	if mode=="flee" and runtime!=null:
		var group := runtime.group_snapshot(mob_group(),animals)
		herd_count=int(group["count"])
		if herd_count>1: herd_center=(group["center"]*float(herd_count)-a["body"].position)/float(herd_count-1)
	for d: Vector2i in DIRECTIONS:
		var q := p+d
		var macro := runtime.traversal_option(world,p,d,mob_species(),id) if runtime!=null and runtime.initialized else p
		if macro!=p: q=macro
		elif not site_ok(q,id) or not travel(p,q): continue
		var target := world.center(q)
		var value := rng.randf()*0.2
		match mode:
			"flee":
				value+=target.distance_to(player_at)*3.0
				# Cohesion is secondary to gaining distance. Do not pull the
				# escaping adult toward a hunter to follow a calf.
				if herd_count>1: value-=maxf(0.0,target.distance_to(herd_center)-definition.herd_distance*0.65)*0.45
				if q==a.get("last_cell",p): value-=0.65
				# Prefer an exit with another legal direction, rather than a
				# dead end. One shallow lookahead only at a scheduled decision.
				if macro==p:
					var escape := -INF
					for next_dir: Vector2i in DIRECTIONS:
						var next := q+next_dir
						if next==p or not travel(q,next) or not site_ok(next,id): continue
						escape=maxf(escape,world.center(next).distance_to(player_at))
					value+=clampf(escape-target.distance_to(player_at),-1.0,1.6)*1.5

			"food": value+=3.0 if food_at(q) else 0.0
			"water":
				value+=4.0 if water_at(q) else 0.0
				if runtime!=null and runtime.water_distance(q)>=0: value-=float(runtime.water_distance(q))*0.8
			"home": value-=target.distance_to(world.center(a["home"]))
			"herd":
				if runtime!=null:
					var group := runtime.group_snapshot(mob_group(),animals)
					var count := int(group["count"])
					if count>1:
						var center: Vector3=(group["center"]*float(count)-a["body"].position)/float(count-1)
						value-=target.distance_to(center)*float(count-1)
				else:
					for other: Variant in animals:
						if other==id or animals[other]["health"]<=0.0: continue
						value-=target.distance_to(animals[other]["body"].position)
			_:
				value+=rng.randf()
		if value>score: score=value; best=q
	# Only if immediate choices cannot gain distance, try a small bounded
	# escape lookahead. This is not a global search or a per-frame path job.
	if mode=="flee" and (best==p or world.center(best).distance_to(player_at)<=world.center(p).distance_to(player_at)+0.15):
		var exit := escape_exit(id,p,player_at)
		if exit!=p: return exit
	return best

func escape_exit(id: String,start: Vector2i,danger: Vector3) -> Vector2i:
	var queue: Array[Vector2i]=[start]
	var first: Dictionary={start:start}
	var depth: Dictionary={start:0}
	var result := start
	var best := world.center(start).distance_to(danger)
	var cursor := 0
	while cursor<queue.size() and cursor<24:
		var p := queue[cursor]; cursor+=1
		var level := int(depth[p])
		if level>=4: continue
		for d: Vector2i in DIRECTIONS:
			var q := p+d
			if first.has(q) or not travel(p,q) or not site_ok(q,id): continue
			if queue.size()>=24: break
			first[q]=q if p==start else first[p]
			depth[q]=level+1; queue.append(q)
			var score := world.center(q).distance_to(danger)-float(level+1)*0.12
			if score>best: best=score; result=first[q]
	return result

# Port the original data/behavior split: real-second hunger, thirst, energy,
# timid threat memory, graze/drink, home and herd. Local bounded movement only.
func decide(id: String,a: Dictionary,player_at: Vector3) -> void:
	var body: StaticBody3D = a["body"]
	var p: Vector2i = a["cell"]
	var distance := body.position.distance_to(player_at)
	if distance<definition.alert_range:
		raise_flight(a,player_at)
	elif herd_alarm>0.0 and body.position.distance_to(herd_danger)<definition.safe_range:
		a["threat_memory"]=maxf(float(a["threat_memory"]),herd_alarm)
		a["threat_at"]=herd_danger
	if a["threat_memory"]>0.0 and body.position.distance_to(a["threat_at"])<definition.safe_range:
		change(a,"flee","run")
		a["target"]=choose_neighbor(id,a,"flee",a["threat_at"])
		if a["target"]==p: change(a,"alert","idle")
		return
	if body.position.distance_to(a["threat_at"])>=definition.safe_range: a["threat_memory"]=0.0
	if a["state"] in ["graze","drink"] and a["time"]<5.0 and ((a["state"]=="graze" and a["hunger"]>0.18 and food_at(p)) or (a["state"]=="drink" and a["thirst"]>0.12 and water_at(p))): return
	if a["thirst"]>0.55 and water_at(p): change(a,"drink","drink"); return
	if a["hunger"]>0.45 and food_at(p): change(a,"graze","graze"); return
	if a["energy"]<0.25: change(a,"rest","idle"); return
	var mode := C.grazer_need(a)
	# If water is distant or trapped behind a locally impassable shoreline,
	# prefer moist forage. Do not spend the whole day wandering thirsty.
	if mode=="water" and runtime!=null and runtime.water_ready():
		var d := runtime.water_distance(p)
		var candidate := choose_neighbor(id,a,"water",player_at)
		if d<0 or d>8 or candidate==p or runtime.water_distance(candidate)>=d:
			if food_at(p): change(a,"graze","graze"); return
			mode="food"
	if body.position.distance_to(world.center(a["home"]))>definition.home_radius: mode="home"
	elif mode=="wander":
		if runtime!=null:
			var group := runtime.group_snapshot(mob_group(),animals)
			var count := int(group["count"])
			if count>1:
				var center: Vector3=(group["center"]*float(count)-body.position)/float(count-1)
				if body.position.distance_to(center)>definition.herd_distance: mode="herd"
		else:
			for other: Variant in animals:
				if other!=id and animals[other]["health"]>0.0 and body.position.distance_to(animals[other]["body"].position)>definition.herd_distance: mode="herd"
	if mode=="wander" and a["state"]=="idle" and a["time"]<2.5: return
	if mode=="wander" and rng.randf()<0.3: change(a,"idle","idle"); a["time"]=0.0; return
	a["target"]=choose_neighbor(id,a,mode,player_at)
	if a["target"]==p: change(a,"idle","idle")
	else: change(a,mode,"trot" if mode=="herd" else "walk")

func tick(dt: float,player_at: Vector3,other_threats: Dictionary = {}) -> void:
	var frame_dt := dt
	herd_alarm=maxf(0.0,herd_alarm-frame_dt)
	for id: Variant in animals:
		var a: Dictionary = animals[id]
		var body: StaticBody3D = a["body"]
		a["previous"]=body.position
		if a["health"]<=0.0: continue
		dt=runtime.motion_delta(str(id),frame_dt,float(a["threat_memory"])>0.0) if runtime!=null else frame_dt
		if dt<=0.0: continue
		a["time"]+=dt; a["decision"]+=dt
		C.advance_grazer_needs(a,dt,definition.hunger_rate,definition.thirst_rate)
		a["threat_memory"]=maxf(0,a["threat_memory"]-dt)
		# A scheduled danger decision can interrupt a walking edge; never
		# wait 2.7 seconds to reach its endpoint before running.
		if not a.has("terrain_motion") and a["target"]!=a["cell"] and a["decision"]>=C.HERB_DECISION and (runtime==null or runtime.take_decision(str(id))):
			a["decision"]=0.0
			var danger := nearest_danger(body,player_at,other_threats)
			if body.position.distance_to(danger)<definition.alert_range:
				raise_flight(a,danger)
				var toward: Vector3=world.center(a["target"])-body.position
				if toward.dot(danger-body.position)>0.0 and maxi(absi(a["target"].x-a["cell"].x),absi(a["target"].y-a["cell"].y))<=1:
					a["escape_return"]=true
			if runtime!=null: runtime.finish_decision()
		if runtime!=null and not a.has("terrain_motion") and a["target"]!=a["cell"]:
			var delta: Vector2i=a["target"]-a["cell"]
			if maxi(absi(delta.x),absi(delta.y))>1 and not runtime.begin_traversal(world,a,str(id),mob_species(),a["target"],str(a["clip"])):
				a["target"]=a["cell"]
		if runtime!=null and a.has("terrain_motion"):
			var gait_name: String=a["terrain_motion"]["gait"]
			var cruise := gait_speed(a,gait_name)
			runtime.advance_traversal(world,a,str(id),mob_species(),dt,cruise,5.5,C.DEER_ESCAPE_ACCEL if a["state"]=="flee" else 1.6)
			continue
		if a["target"]!=a["cell"]:
			var from: Vector2i = a["cell"]; var to: Vector2i = a["target"]
			if bool(a.get("escape_return",false)) or not travel(from,to) or not site_ok(to,id):
				# Return smoothly to the last reached valid center.
				to=from
			var target := world.center(to)
			var speed := gait_speed(a,str(a["clip"]))
			a["speed"]=move_toward(float(a["speed"]),speed,dt*(C.DEER_ESCAPE_ACCEL if a["state"]=="flee" else 1.6))
			body.position=world.move_on_surface(body.position,target,float(a["speed"])*dt)
			if body.position.distance_to(target)<0.001:
				if to!=from: a["last_cell"]=from
				a.erase("escape_return")
				body.position=target; a["cell"]=to; a["target"]=to; body.set_meta("cell",to)
				a["decision"]=C.HERB_DECISION
		if a["cell"]==a["target"]:
			a["speed"]=move_toward(float(a["speed"]),0.0,dt*2.0)
		if a["cell"]==a["target"] and a["decision"]>=C.HERB_DECISION and (runtime==null or runtime.take_decision(str(id))):
			a["decision"]=0.0
			decide(id,a,nearest_danger(body,player_at,other_threats))
			if runtime!=null: runtime.finish_decision()

func render(dt: float,alpha: float,paused: bool) -> void:
	if paused: return
	for id: Variant in animals:
		var a: Dictionary = animals[id]
		var body: StaticBody3D = a["body"]; var visual: Visual = a["visual"]
		var previous: Vector3 = a["previous"]
		var pose := previous.lerp(body.position,alpha)
		visual.position=pose-body.position
		var pose_dt := dt
		if runtime!=null:
			visual.visible=runtime.drawn(str(id))
			if a["health"]>0.0 and runtime.consume_wake(str(id)): visual.reset_motion(pose,Callable(world,"surface_y_at"))
			pose_dt=runtime.pose_delta(str(id),dt,pose)
		if a["health"]<=0.0 and visual.death_time>=1.8:
			a["visual_done"]=true; continue
		if pose_dt<=0.0: continue
		var terrain_draw := runtime!=null and runtime.draw_traversal(a,pose)
		if not terrain_draw:
			if a.has("terrain_drawn") or a.has("terrain_exit"):
				a.erase("terrain_drawn"); a.erase("terrain_exit")
				visual.precise_ground=true; visual.reset_motion(pose,Callable(world,"surface_y_at"))
			var precise := runtime==null or not runtime.simplified_pose(str(id))
			visual.advance(pose,pose_dt,a["clip"],Callable(world,"surface_y_at"),precise)
		if runtime!=null: runtime.finish_pose()
		# Rotate only the pick shape with the visual, not the actor/nav root.
		var pick: CollisionShape3D = a["pick"]
		pick.rotation.y=visual.heading
		pick.position=Basis(Vector3.UP,visual.heading)*Vector3(0,0.60,0.12)

func hurt(id: String,damage: float,attacker: Vector3) -> Dictionary:
	if not animals.has(id) or damage<=0.0 or not is_finite(damage): return {"ok":false}
	var a: Dictionary = animals[id]
	if a["health"]<=0.0: return {"ok":false}
	a["health"]=maxf(0.0,a["health"]-damage)
	a["threat_memory"]=definition.memory_seconds; a["threat_at"]=attacker
	if a["health"]<=0.0:
		expire_life(id)
		return {"ok":true,"dead":true}
	raise_flight(a,attacker)
	a["decision"]=C.HERB_DECISION
	if runtime!=null: runtime.signal_threat(attacker)
	return {"ok":true,"dead":false}

func expire_life(id: String) -> bool:
	if not animals.has(id) or removed.has(id): return false
	var a: Dictionary=animals[id]
	a["health"]=0.0
	change(a,"death","death")
	if runtime!=null: runtime.release_traversal(world,a,id)
	removed[id]=true; world.objects.erase(id)
	var body: StaticBody3D=a["body"]; body.collision_layer=0
	var corpse_cell := world.cell_at(body.position)
	carcasses[id]={"cell":C.cell_data(corpse_cell),"portions":C.corpse_limit(id,"surface")}
	var visual: Visual=a["visual"]; visual.die()
	return true

# A dead body is not a harvestable object. Restore only its pose and food.
func restore_carcass(id: String,record: Dictionary) -> void:
	if animals.has(id): return
	var p := Vector2i(int(record["cell"][0]),int(record["cell"][1]))
	spawn(id,p)
	if not animals.has(id): return
	var a: Dictionary=animals[id]
	var body: StaticBody3D=a["body"]
	var visual: Visual=a["visual"]
	a["health"]=0.0
	a["state"]="death"
	body.collision_layer=0
	world.objects.erase(id)
	visual.die()
	visual.advance(body.position,2.0,"death",Callable(world,"surface_y_at"))

func consume_carcass(id: String) -> bool:
	if not carcasses.has(id) or not animals.has(id): return false
	var a: Dictionary=animals[id]
	if float(a["health"])>0.0: return false
	if not C.take_corpse_portion(carcasses,id): return false
	if not carcasses.has(id):
		var body: StaticBody3D=a["body"]
		if is_instance_valid(body): body.queue_free()
		animals.erase(id)
	return true

func travel(a: Vector2i,b: Vector2i) -> bool:
	return Runtime.terrain_edge(world,a,b,mob_species(),runtime if runtime!=null and runtime.initialized else null)

func flat(p: Vector2i) -> bool:
	return runtime.flat(world,p) if runtime!=null and runtime.initialized else world.flat_patch(p)

func mob_tick(dt: float,at: Vector3,_health: float,threats: Dictionary,_defend: Callable) -> float:
	tick(dt,at,threats)
	return 0.0
