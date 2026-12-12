extends Node3D
## C02 medium defensive herbivore. Independent surface population and stable save ID.
const World = preload("res://voxel3d/world.gd")
const C = preload("res://voxel3d/mob_config.gd")
const Runtime = preload("res://voxel3d/mob_runtime.gd")
var runtime: Runtime
var group_index := 0
const Visual = preload("res://voxel3d/kabuk_sirti.gd")
const S = preload("res://voxel3d/scale.gd")
const DIRECTIONS = C.DIRECTIONS
const SPECIES := &"core:kabuk_sirti"
const POLICY := &"core:defensive_herbivore"
const MAX_HEALTH = C.KABUK_HEALTH
const PLATE_HEALTH = C.KABUK_PLATE_HEALTH
const SPEEDS = C.KABUK_SPEEDS
const TURN_RATE = C.KABUK_TURN
const ACCEL = C.KABUK_ACCEL
const BRAKE = C.KABUK_BRAKE
const MAX_SEGMENT = C.KABUK_SEGMENT
# Initial tuning, not canonical biological lifespan. Original TAMU policy:
# core:defensive_herbivore, herbivore, defensive, social=true, bravery=0.75.
const HERD_SIZE = C.KABUK_COUNT
const AGES = C.KABUK_AGES
const AGE_HEALTH = C.KABUK_AGE_HEALTH
const ALERT_RANGE = C.KABUK_ALERT
const PANIC_RANGE = C.KABUK_PANIC
const MEMORY_SECONDS = C.KABUK_MEMORY
const HERD_DISTANCE = C.KABUK_HERD_DISTANCE
const DEFENSE_RANGE = C.KABUK_DEFENSE
const SENSE_INTERVAL = C.HERD_SENSE
var sense_timer := 0.0
# One routine and one alarm for the entire herd, not a needs simulator.
var routine_time := 0.0
var alarm_time := 0.0
var threat_at := Vector3.ZERO
var threats: Dictionary = {}
var herd_home := Vector2i.ZERO
var has_herd_home := false
var world: World
var removed: Dictionary
var animals: Dictionary = {}
var carcasses: Dictionary = {}
var rng := RandomNumberGenerator.new()

func mob_species() -> String:
	return str(SPECIES)

func mob_group() -> String:
	return C.group_id(mob_species(),group_index)

func setup(target: World,consumed: Dictionary,protected: Vector2i,seed_value: int,group: int=0,saved: Variant=null) -> void:
	group_index=group
	if mob_group().is_empty(): return
	world=target; removed=consumed; rng.seed=seed_value
	if saved is Dictionary:
		for id: String in saved.keys():
			if C.instance_group(id)!=mob_group(): continue
			if not has_herd_home:
				herd_home=C.cell_value(saved[id]["home"]); has_herd_home=true
			if restore_live(id,saved[id]): saved.erase(id)
		return
	var id := C.group_member_id(mob_species(),group_index,0)
	var best := Vector2i(999,999); var best_score := -INF
	# Prefer nearby vegetation and water, but don't put the two-metre body
	# on a steep ledge, in water, or through an existing object.
	for radius: int in range(4,30):
		for z: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				if maxi(absi(x),absi(z))!=radius: continue
				var p := protected+Vector2i(x,z)
				if not site_ok(p,id): continue
				var exits := 0
				for direction: Vector2i in DIRECTIONS:
					var q := p+direction
					if site_ok(q,id) and travel(p,q) and world.height_at(q)==world.height_at(p): exits+=1
				if exits==0: continue
				var score := float(exits)*0.4 + -float(radius)*0.25 + (2.0 if food_at(p) else 0.0) + (3.0 if water_near(p) else 0.0)
				if score>best_score: best=p; best_score=score
		if best!=Vector2i(999,999) and radius>=12: break
	if best==Vector2i(999,999): return
	herd_home=best
	has_herd_home=true
	# Choose every slot before applying removed IDs: killing slot 0 must
	# not renumber or relocate the surviving members on the next load.
	var slots: Array[Vector2i]=[best]
	for radius: int in range(3,15):
		for z: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				if slots.size()>=HERD_SIZE: break
				if maxi(absi(x),absi(z))!=radius: continue
				var q := best+Vector2i(x,z)
				if not site_ok(q,id): continue
				var spaced := true
				for previous: Vector2i in slots:
					if maxi(absi(previous.x-q.x),absi(previous.y-q.y))<3: spaced=false; break
				if not spaced: continue
				var has_exit := false
				for d: Vector2i in DIRECTIONS:
					if site_ok(q+d,id) and travel(q,q+d) and world.height_at(q)==world.height_at(q+d):
						has_exit=true; break
				if has_exit: slots.append(q)
			if slots.size()>=HERD_SIZE: break
		if slots.size()>=HERD_SIZE: break
	for i: int in range(slots.size()):
		var member_id := C.group_member_id(mob_species(),group_index,i)
		if not removed.has(member_id): spawn(member_id,slots[i])

func site_ok(p: Vector2i,except: String) -> bool:
	if not Runtime.terrain_site(world,p,mob_species(),runtime if runtime!=null and runtime.initialized else null): return false
	if runtime!=null and runtime.initialized: return not runtime.mob_occupied(world,p,mob_species(),except)
	if not world.inside(p): return false
	# Reserve other living members' route footprints, not just their last
	# reached centers; movement remains on the existing validated grid.
	var ids: Array=runtime.nearby_ids(world.center(p),5.6,"prey") if runtime!=null and runtime.initialized else animals.keys()
	for other_id: Variant in ids:
		if other_id==except: continue
		var other: Dictionary=animals.get(other_id,{})
		if other.is_empty() and runtime!=null: other=runtime.records.get(other_id,{})
		if other.is_empty() or float(other.get("health",0.0))<=0.0: continue
		var target_cell: Vector2i=other.get("target",Vector2i(999,999))
		if maxi(absi(p.x-target_cell.x),absi(p.y-target_cell.y))<=1: return false
		for cell: Vector2i in other.get("route",[]):
			if maxi(absi(p.x-cell.x),absi(p.y-cell.y))<=1: return false
	var h := world.height_at(p)
	for z: int in range(-1,2):
		for x: int in range(-1,2):
			var q := p+Vector2i(x,z)
			if not world.passable(q) or not world.dry(q) or world.reserved.has(q) or q==world.player_cell or world.height_at(q)!=h or not flat(q): return false
	if runtime!=null and runtime.initialized: return not runtime.object_near(world,p,1,except)
	for key: Variant in world.objects:
		if key==except: continue
		var obj: Node3D=world.objects[key]
		if not is_instance_valid(obj): continue
		var q: Vector2i=obj.get_meta("cell",Vector2i(999,999))
		if maxi(absi(p.x-q.x),absi(p.y-q.y))<=1: return false
		if obj.has_meta("hunt_edge"):
			var edge: Vector2i=obj.get_meta("hunt_edge")
			if maxi(absi(p.x-edge.x),absi(p.y-edge.y))<=1: return false
	return true

func food_at(p: Vector2i) -> bool:
	return world.generator.surface_type(S.nav_sample(p),world.base_height_at(p)) in [1,6,8,22,24]

func water_near(p: Vector2i) -> bool:
	for direction: Vector2i in DIRECTIONS:
		var q := p+direction*2
		if world.inside(q) and not world.dry(q): return true
	return false

func spawn(id: String,p: Vector2i) -> void:
	if C.instance_group(id)!=mob_group() or animals.has(id) or world.objects.has(id): return
	if not Visual.load_source(): return
	var body := StaticBody3D.new(); body.name="KabukSirti"; body.collision_layer=2; body.collision_mask=0
	body.set_meta("id",id); body.set_meta("kind","kabuk_sirti"); body.set_meta("species_id",SPECIES); body.set_meta("cell",p)
	world.objects_root.add_child(body); body.position=world.center(p)
	var pick := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size=Vector3(1.05,1.02,2.0); pick.shape=box; pick.position.y=0.51; body.add_child(pick)
	var visual := Visual.new(); body.add_child(visual)
	var yaw := float(posmod(p.x*17+p.y*3,4))*PI*0.5
	visual.heading=yaw; visual.rotation.y=yaw; pick.rotation.y=yaw
	var age: String=AGES[posmod(id.get_slice(":",2).to_int(),AGES.size())]
	var max_health := MAX_HEALTH*float(AGE_HEALTH[age])
	body.set_meta("age_class",age)
	body.set_meta("herd_id",mob_group())
	var plates := PackedFloat32Array(); plates.resize(14); plates.fill(PLATE_HEALTH)
	world.objects[id]=body
	animals[id]={"body":body,"visual":visual,"pick":pick,"previous":body.position,"render_position":body.position,"yaw":yaw,"previous_yaw":yaw,"render_yaw":yaw,"velocity":0.0,"route":[],"cell":p,"target":p,"health":max_health,"age":age,"plates":plates,"state":"idle","clip":"idle","time":0.0,"decision":0.0,"speed":0.0,"death_alternative":rng.randi_range(1,2),"hit_cooldown":0.0}

func restore_live(id: String,record: Dictionary) -> bool:
	if animals.has(id) or C.instance_group(id)!=mob_group(): return false
	var home := C.cell_value(record["home"])
	if has_herd_home and home!=herd_home: return false
	var p := C.cell_value(record["cell"])
	if not site_ok(p,id): return false
	spawn(id,p)
	if not animals.has(id): return false
	herd_home=home; has_herd_home=true
	var a: Dictionary=animals[id]
	a["health"]=float(record["health"])
	var plates := PackedFloat32Array(record["plates"])
	a["plates"]=plates
	var visual: Visual=a["visual"]
	for index: int in range(plates.size()):
		if plates[index]<=0.0: visual.detach_plate(index)
	C.restore_life(id,a,record)
	return true

func capture_live_record(id: String) -> Dictionary:
	return C.capture_actor(id,animals[id],"surface",herd_home) if animals.has(id) else {}

func save_live_records() -> Dictionary:
	var result: Dictionary={}
	for id: String in animals:
		var record := capture_live_record(id)
		if not record.is_empty(): result[id]=record
	return result

func suspend_live(id: String) -> bool:
	if alarm_time>0.0: return false
	return Runtime.detach_live(world,animals,id)

func change(a: Dictionary,state: String,clip: String) -> void:
	if a["state"]!=state: a["time"]=0.0
	a["state"]=state; a["clip"]=clip

# A close encounter or a hit alerts the small herd as a whole.
func raise_alarm(at: Vector3) -> void:
	alarm_time=MEMORY_SECONDS
	threat_at=at
	for id: Variant in animals:
		var a: Dictionary=animals[id]
		if float(a["health"])<=0.0 or a["state"] in ["retreat","defend"]: continue
		var route: Array=a["route"]
		if route.size()>1: route.resize(1)

func perceive(player_at: Vector3,other_threats: Dictionary = {}) -> void:
	threats=other_threats.duplicate()
	threats["player"]=player_at
	for id: Variant in animals:
		var a: Dictionary=animals[id]
		if float(a["health"])<=0.0: continue
		var body: StaticBody3D=a["body"]
		# An active hunting predator is a herd-level warning before contact.
		# Preserve the existing close-player panic threshold and defense reach.
		var key := nearest_threat(body.position,PANIC_RANGE)
		if not key.is_empty():
			raise_alarm(threats[key])
			return
		for predator_id: String in other_threats:
			var predator_at: Vector3=other_threats[predator_id]
			if body.position.distance_squared_to(predator_at)<ALERT_RANGE*ALERT_RANGE:
				raise_alarm(predator_at)
				return

func nearest_threat(at: Vector3,limit: float) -> String:
	var result := ""
	var best := limit
	for key: String in threats:
		var pos: Vector3=threats[key]
		var distance := at.distance_to(pos)
		if distance<best: best=distance; result=key
	return result

# Local pressure, not a global average that could point into another hunter.
func danger(at: Vector3,fallback: Vector3) -> float:
	var result := 0.0
	for key: String in threats:
		var pos: Vector3=threats[key]
		var distance := at.distance_to(pos)
		if distance<8.0: result+=1.0/maxf(distance,0.35)
	if result==0.0 and alarm_time>0.0 and at.distance_to(fallback)<8.0:
		result=1.0/maxf(at.distance_to(fallback),0.35)
	return result

# Shared repeating routine replaces individual hunger, thirst and energy.
func routine() -> String:
	return C.herd_routine(routine_time)

func herd_anchor(id: String,a: Dictionary) -> Vector3:
	var body: StaticBody3D=a["body"]
	var center := Vector3.ZERO
	var count := 0
	var nearest := INF
	var adult_at := body.position
	var ids: Array=runtime.nearby_ids(body.position,HERD_DISTANCE*2.0,"prey") if runtime!=null and runtime.initialized else animals.keys()
	for other_id: Variant in ids:
		if other_id==id or not animals.has(other_id): continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0: continue
		var other_body: StaticBody3D=other["body"]
		var distance := body.position.distance_to(other_body.position)
		if distance<HERD_DISTANCE*2.0:
			center+=other_body.position; count+=1
		if other["age"]=="adult" and distance<nearest:
			nearest=distance; adult_at=other_body.position
	if a["age"]=="juvenile" and nearest<INF: return adult_at
	if count>0: return center/float(count)
	if runtime!=null:
		var group := runtime.group_snapshot(mob_group(),animals)
		if int(group["count"])>1: return group["center"]
	return adult_at

func juvenile_near(id: String,at: Vector3) -> bool:
	var ids: Array=runtime.nearby_ids(at,C.GUARD_RADIUS,"prey") if runtime!=null and runtime.initialized else animals.keys()
	for other_id: Variant in ids:
		if other_id==id or not animals.has(other_id): continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0 or other["age"]!="juvenile": continue
		var body: StaticBody3D=other["body"]
		if body.position.distance_to(at)<4.0: return true
	return false

# Lower remaining health (including age-specific starting health) means
# easier prey. One nearby adult protection rule, no weighted trait model.
func prey_vulnerability(id: String) -> float:
	if not animals.has(id): return -1.0
	var a: Dictionary=animals[id]
	if float(a["health"])<=0.0: return -1.0
	var body: StaticBody3D=a["body"]
	var score := 1.0-float(a["health"])/MAX_HEALTH
	var ids: Array=runtime.nearby_ids(body.position,C.GUARD_RADIUS,"prey") if runtime!=null and runtime.initialized else animals.keys()
	for other_id: Variant in ids:
		if other_id==id or not animals.has(other_id): continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0 or other["age"]!="adult": continue
		var guard: StaticBody3D=other["body"]
		if guard.position.distance_to(body.position)<4.0: return score
	return score+0.25

func choose_neighbor(id: String,a: Dictionary,player_at: Vector3,mode: String) -> Vector2i:
	var p: Vector2i=a["cell"]; var best := p; var score := -INF
	var anchor := herd_anchor(id,a)
	var origin := world.center(p)
	for d: Vector2i in DIRECTIONS:
		var q := p+d
		var macro := runtime.traversal_option(world,p,d,mob_species(),id) if runtime!=null and runtime.initialized else p
		if macro!=p: q=macro
		elif not site_ok(q,id) or not travel(p,q): continue
		var pos := world.center(q); var value := rng.randf()*0.25
		var wanted := atan2(float(d.x),float(d.y))
		value-=absf(angle_difference(float(a["yaw"]),wanted))*0.26
		if mode=="retreat":
			# Check every committed centre, not only the distant endpoint.
			if macro!=p:
				var prior := danger(origin,player_at); var safe := true
				var span := runtime.traversal_span(world,p,d,mob_species())
				for cell: Vector2i in span["route"]:
					if cell==p: continue
					var risk := danger(world.center(cell),player_at)
					if risk>=prior-0.0001: safe=false; break
					prior=risk
				if not safe: continue
			# Never plan a fleeing edge toward the remembered danger.
			if danger(pos,player_at)>=danger(origin,player_at)-0.0001: continue
			value-=danger(pos,player_at)*8.0
			value-=pos.distance_to(anchor)*0.35
		elif mode=="herd": value-=absf(pos.distance_to(anchor)-2.6)*2.0
		elif mode=="food": value+=3.0 if food_at(q) else 0.0
		elif mode=="water":
			value+=3.0 if water_near(q) else 0.0
			if runtime!=null and runtime.water_distance(q)>=0: value-=float(runtime.water_distance(q))*0.5
		elif mode=="home": value-=pos.distance_to(world.center(herd_home))
		if mode not in ["retreat","herd"]:
			value-=maxf(0.0,pos.distance_to(anchor)-HERD_DISTANCE)*0.65
		if value>score: score=value; best=q
	return best

func plan_segment(id: String,a: Dictionary,first: Vector2i,player_at: Vector3) -> void:
	var p: Vector2i=a["cell"]
	var route: Array[Vector2i]=[]
	var delta := first-p
	if maxi(absi(delta.x),absi(delta.y))>1:
		a["route"]=route; a["target"]=p
		if runtime!=null and runtime.begin_traversal(world,a,id,mob_species(),first,str(a["clip"])): a["target"]=first
		return
	if first!=p:
		var direction := first-p
		var from := p
		for i: int in range(MAX_SEGMENT):
			var q := from+direction
			if not site_ok(q,id) or not travel(from,q): break
			if a["state"]=="retreat" and danger(world.center(q),player_at)>=danger(world.center(from),player_at)-0.0001: break
			route.append(q); from=q
			if a["state"]=="food" and food_at(q): break
			if a["state"]=="water" and water_near(q): break
	a["route"]=route; a["target"]=route[0] if not route.is_empty() else p

func decide(id: String,a: Dictionary,player_at: Vector3) -> void:
	var body: StaticBody3D=a["body"]; var p: Vector2i=a["cell"]
	var nearby := nearest_threat(body.position,ALERT_RANGE)
	var focus: Vector3=threats[nearby] if not nearby.is_empty() else threat_at
	var distance := body.position.distance_to(focus)
	if alarm_time>0.0 and danger(body.position,focus)>0.0:
		var escape := choose_neighbor(id,a,focus,"retreat")
		var guarding := juvenile_near(id,body.position)
		var can_defend: bool=a["age"]=="adult" and not nearby.is_empty() and distance<=DEFENSE_RANGE and (nearby!="player" or escape==p or guarding)
		# Adults hold ground against a close predator, including during the
		# strike cooldown. The existing telegraph, facing and damage remain.
		if can_defend:
			change(a,"defend","threat"); return
		if escape!=p:
			change(a,"retreat","charge")
			plan_segment(id,a,escape,focus)
		else: change(a,"alert","threat" if a["age"]=="adult" else "idle")
		return
	if not nearby.is_empty():
		change(a,"alert","threat" if a["age"]=="adult" else "idle"); return
	var mode := routine()
	if body.position.distance_to(herd_anchor(id,a))>HERD_DISTANCE: mode="herd"
	elif body.position.distance_to(world.center(herd_home))>12.0: mode="home"
	elif mode=="rest": change(a,"rest","idle"); return
	elif mode=="food" and food_at(p): change(a,"graze","graze"); return
	elif mode=="water" and water_near(p): change(a,"drink","graze"); return
	elif mode=="water" and runtime!=null and runtime.water_ready() and runtime.water_distance(p)>8:
		if food_at(p): change(a,"graze","graze"); return
		mode="food"
	if mode=="wander" and a["state"]=="idle" and a["time"]<2.0: return
	a["target"]=choose_neighbor(id,a,player_at,mode)
	if a["target"]==p: change(a,"idle","idle"); a["time"]=0.0
	else:
		change(a,mode,"trot" if mode=="herd" else "walk")
		plan_segment(id,a,a["target"],player_at)

# Simulate authoritative root and heading at physics frequency. A segment
# contains up to three straight, validated cells: accelerate once, brake once.
# Turning is a genuine separate stepping gait, not a sliding idle rotation.
func tick(dt: float,player_at: Vector3,other_threats: Dictionary = {},hurt_predator: Callable = Callable()) -> float:
	var damage := 0.0
	routine_time=fposmod(routine_time+dt,60.0)
	alarm_time=maxf(0.0,alarm_time-dt)
	sense_timer-=dt
	if (runtime==null and sense_timer<=0.0) or (runtime!=null and runtime.take_sense(mob_group(),SENSE_INTERVAL)):
		sense_timer=SENSE_INTERVAL
		perceive(player_at,other_threats)
	var frame_dt := dt
	for id: Variant in animals:
		var a: Dictionary=animals[id]; var body: StaticBody3D=a["body"]
		a["previous"]=body.position; a["previous_yaw"]=a["yaw"]; a["speed"]=0.0
		if a["health"]<=0.0: continue
		dt=runtime.motion_delta(str(id),frame_dt,alarm_time>0.0) if runtime!=null else frame_dt
		if dt<=0.0: continue
		a["time"]+=dt; a["decision"]+=dt; a["hit_cooldown"]=maxf(0.0,a["hit_cooldown"]-dt)
		if runtime!=null and a.has("terrain_motion"):
			var gait_name: String=a["terrain_motion"]["gait"]
			runtime.advance_traversal(world,a,str(id),mob_species(),dt,float(SPEEDS.get(gait_name,0.45)),TURN_RATE,ACCEL)
			var terrain_pick: CollisionShape3D=a["pick"]; terrain_pick.rotation.y=float(a["yaw"])
			continue
		var route: Array=a["route"]
		var from: Vector2i=a["cell"]
		var to: Vector2i=a["target"]
		if to!=from and (not site_ok(to,id) or not travel(from,to)):
			# Abort blocked route without crossing the obstacle. Return to the
			# last safe centre, turning on the already validated flat footprint.
			route.clear(); route.append(from); a["target"]=from; to=from; a["velocity"]=0.0
		if not route.is_empty():
			var point := world.center(to)
			var direction := point-body.position; direction.y=0
			if direction.length_squared()>0.000001:
				var wanted := atan2(direction.x,direction.z)
				if absf(angle_difference(float(a["yaw"]),wanted))>0.00001:
					a["yaw"]=rotate_toward(float(a["yaw"]),wanted,dt*TURN_RATE)
					a["velocity"]=0.0
				else:
					var terminal := world.center(route[-1]); var remaining := Vector2(terminal.x-body.position.x,terminal.z-body.position.z).length()
					var cruise := float(SPEEDS.get(a["clip"],0.45))
					var desired := minf(cruise,sqrt(2.0*BRAKE*remaining))
					a["velocity"]=move_toward(float(a["velocity"]),desired,dt*(ACCEL if desired>float(a["velocity"]) else BRAKE))
					var travel := minf(float(a["velocity"])*dt,remaining)
					var before := body.position
					# Consume remaining distance across same-direction waypoints.
					while not route.is_empty() and travel>0.0000001:
						to=route[0]; point=world.center(to)
						if to!=a["cell"] and (not site_ok(to,id) or not travel(a["cell"],to)):
							route.clear(); a["target"]=a["cell"]; a["velocity"]=0.0; break
						var edge := Vector2(point.x-body.position.x,point.z-body.position.z).length()
						var step := minf(travel,edge)
						body.position=world.move_on_surface(body.position,point,step); travel-=step
						if edge-step<=0.000001:
							body.position=point; a["cell"]=to; body.set_meta("cell",to); route.pop_front()
							a["target"]=route[0] if not route.is_empty() else to
							if route.is_empty(): a["velocity"]=0.0; a["decision"]=C.HERB_DECISION
						else: break
					a["speed"]=Vector2(body.position.x-before.x,body.position.z-before.z).length()/maxf(dt,0.00001)
			else:
				# Recovery may already be at the centre.
				route.pop_front(); a["cell"]=to; a["target"]=route[0] if not route.is_empty() else to; a["decision"]=C.HERB_DECISION
		elif a["state"] in ["threat","alert","defend"]:
			var key := nearest_threat(body.position,ALERT_RANGE)
			var focus: Vector3=threats[key] if not key.is_empty() else threat_at
			var direction := focus-body.position; direction.y=0
			if direction.length_squared()>0.0001:
				var wanted := atan2(direction.x,direction.z)
				if absf(angle_difference(float(a["yaw"]),wanted))>0.01:
					a["yaw"]=rotate_toward(float(a["yaw"]),wanted,dt*TURN_RATE)
					a["time"]=maxf(0.0,float(a["time"])-dt)
		var pick: CollisionShape3D=a["pick"]; pick.rotation.y=float(a["yaw"])
		# A defensive strike is telegraphed and range/facing checked. A
		# fleeing animal does not damage the player merely by being nearby.
		if a["state"]=="defend" and float(a["time"])>=0.75 and a["hit_cooldown"]<=0.0:
			var target_id := nearest_threat(body.position,DEFENSE_RANGE)
			var guarding := juvenile_near(id,body.position)
			if not target_id.is_empty() and (target_id!="player" or guarding or choose_neighbor(id,a,threats[target_id],"retreat")==a["cell"]):
				var toward: Vector3=threats[target_id]-body.position
				if absf(angle_difference(float(a["yaw"]),atan2(toward.x,toward.z)))<0.5:
					if target_id=="player": damage+=C.KABUK_DEFENSE_DAMAGE
					elif hurt_predator.is_valid(): hurt_predator.call(target_id,C.KABUK_DEFENSE_DAMAGE,body.position)
					a["hit_cooldown"]=3.0
		if route.is_empty() and a["decision"]>=C.HERB_DECISION and (runtime==null or runtime.take_decision(str(id))):
			a["decision"]=0.0; decide(id,a,player_at)
			if runtime!=null: runtime.finish_decision()
	return damage

func render(dt: float,alpha: float,paused: bool) -> void:
	if paused: return
	for id: Variant in animals:
		var a: Dictionary=animals[id]; var body: StaticBody3D=a["body"]; var visual: Visual=a["visual"]
		var previous: Vector3=a["previous"]; var point := previous.lerp(body.position,alpha)
		var yaw := lerp_angle(float(a["previous_yaw"]),float(a["yaw"]),alpha)
		visual.position=point-body.position; visual.heading=yaw; visual.rotation.y=yaw
		var pose_dt := dt
		if runtime!=null:
			visual.visible=runtime.drawn(str(id))
			if runtime.consume_wake(str(id)) or not visual.visible:
				a["render_position"]=point; a["render_yaw"]=yaw
			pose_dt=runtime.pose_delta(str(id),dt,point)
		if visual.dead and visual.death_time>=1.8:
			a["visual_done"]=true; continue
		if pose_dt<=0.0: continue
		var old: Vector3=a["render_position"]
		var turn := angle_difference(float(a["render_yaw"]),yaw)
		var travel := Vector2(point.x-old.x,point.z-old.z).length()
		a["render_position"]=point; a["render_yaw"]=yaw
		var mode: String=a["clip"]
		if absf(turn)>0.00001 and travel<0.0001:
			mode="turn_right" if turn>0.0 else "turn_left"
		elif travel>0.000001:
			# The last interpolated root increment can occur after a decision
			# switched to a stationary clip. Preserve its existing gait.
			if mode not in SPEEDS: mode=visual.clip if visual.clip in SPEEDS else "walk"
		elif absf(angle_difference(float(a["previous_yaw"]),float(a["yaw"])))>0.00001 and visual.clip in ["turn_left","turn_right"]:
			mode=visual.clip
		elif mode in SPEEDS:
			# A duplicate render sample must not reset gait phase.
			if not a["route"].is_empty(): mode=visual.clip if visual.clip in SPEEDS or visual.clip in ["turn_left","turn_right"] else "idle"
			else: mode="idle"
		var terrain_draw := runtime!=null and runtime.draw_traversal(a,point)
		if not terrain_draw:
			if a.has("terrain_drawn") or a.has("terrain_exit"):
				a.erase("terrain_drawn"); a.erase("terrain_exit")
				if not visual.dead:
					# The terrain atlas is in lower-tread coordinates. Never
					# blend that absolute-height pose into a normal local pose.
					visual.clip=mode; visual.elapsed=0.0; visual.current=visual.sample(mode,0.0)
					visual.previous=visual.current; visual.blend_time=1.0
			visual.advance_motion(pose_dt,mode,travel,turn)
		if runtime!=null: runtime.finish_pose()

func hurt(id: String,damage: float,attacker: Vector3) -> Dictionary:
	if not animals.has(id) or damage<=0.0 or not is_finite(damage): return {"ok":false}
	var a: Dictionary=animals[id]
	if a["health"]<=0.0: return {"ok":false}
	var visual: Visual=a["visual"]; var body: StaticBody3D=a["body"]
	# Approximate directional armor selection (not weapon/triangle hit detection).
	var local := Basis(Vector3.UP,-float(a["yaw"]))*(attacker-body.position)
	var plates: PackedFloat32Array=a["plates"]
	var best := -1; var score := -INF
	for i: int in range(14):
		if plates[i]<=0.0: continue
		var name: String=Visual.data["plates"][i]
		var side := -1.0 if name.ends_with("left") else (1.0 if name.ends_with("right") else 0.0)
		var front := 1.0 if name=="armor_brow" else (-1.0 if name=="armor_tail" else 0.0)
		if name.begins_with("armor_flank"): front=1.0-float(name.get_slice("_",2).to_int()-1)*0.66
		var value := local.x*side+local.z*front
		if value>score: score=value; best=i
	if best>=0:
		plates[best]=maxf(0.0,plates[best]-damage); a["plates"]=plates
		if plates[best]<=0.0: visual.detach_plate(best)
		damage*=0.55
	a["health"]=maxf(0.0,a["health"]-damage)
	raise_alarm(attacker)
	if a["health"]<=0.0:
		expire_life(id)
		return {"ok":true,"dead":true}
	return {"ok":true,"dead":false}

func expire_life(id: String) -> bool:
	if not animals.has(id) or removed.has(id): return false
	var a: Dictionary=animals[id]
	a["health"]=0.0
	if runtime!=null: runtime.release_traversal(world,a,id)
	var body: StaticBody3D=a["body"]; var visual: Visual=a["visual"]
	change(a,"death","death_collapse"); a["route"].clear(); a["velocity"]=0.0; removed[id]=true; world.objects.erase(id); body.collision_layer=0
	var corpse_cell := world.cell_at(body.position)
	carcasses[id]={"cell":C.cell_data(corpse_cell),"portions":C.corpse_limit(id,"surface")}
	visual.die(int(a["death_alternative"]))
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
	visual.die(int(a["death_alternative"]))
	visual.advance_motion(2.0,"idle",0.0,0.0)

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

func mob_tick(dt: float,at: Vector3,_health: float,threats: Dictionary,defend: Callable) -> float:
	return tick(dt,at,threats,defend)
