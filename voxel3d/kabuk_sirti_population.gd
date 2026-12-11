extends Node3D
## C02 medium defensive herbivore. Independent surface population and stable save ID.
const World = preload("res://voxel3d/world.gd")
const Visual = preload("res://voxel3d/kabuk_sirti.gd")
const S = preload("res://voxel3d/scale.gd")
const DIRECTIONS := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
const SPECIES := &"core:kabuk_sirti"
const POLICY := &"core:defensive_herbivore"
const MAX_HEALTH := 120.0
const PLATE_HEALTH := 24.0
const SPEEDS := {"walk":0.45,"trot":0.8,"charge":1.25}
const TURN_RATE := 1.0
const ACCEL := 1.4
const BRAKE := 1.8
const MAX_SEGMENT := 3
# Initial tuning, not canonical biological lifespan. Original TAMU policy:
# core:defensive_herbivore, herbivore, defensive, social=true, bravery=0.75.
const HERD_SIZE := 5
const AGES := ["adult","juvenile","old","adult","adult"]
const AGE_HEALTH := {"juvenile":0.60,"adult":1.0,"old":0.75}
const AGE_BRAVERY := {"juvenile":0.30,"adult":0.75,"old":0.50}
const ALARM_RANGE := 7.0
const ALERT_RANGE := 5.5
const PANIC_RANGE := 3.0
const MEMORY_SECONDS := 8.0
const HERD_DISTANCE := 5.0
const DEFENSE_RANGE := 1.65
const SENSE_INTERVAL := 0.35
var sense_timer := 0.0
var world: World
var removed: Dictionary
var animals: Dictionary = {}
var rng := RandomNumberGenerator.new()

func setup(target: World,consumed: Dictionary,protected: Vector2i,seed_value: int) -> void:
	world=target; removed=consumed; rng.seed=seed_value
	var id := "surface:kabuk_sirti:0"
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
					if site_ok(q,id) and world.can_travel(p,q) and world.height_at(q)==world.height_at(p): exits+=1
				if exits==0: continue
				var score := float(exits)*0.4 + -float(radius)*0.25 + (2.0 if food_at(p) else 0.0) + (3.0 if water_near(p) else 0.0)
				if score>best_score: best=p; best_score=score
		if best!=Vector2i(999,999) and radius>=12: break
	if best==Vector2i(999,999): return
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
					if site_ok(q+d,id) and world.can_travel(q,q+d) and world.height_at(q)==world.height_at(q+d):
						has_exit=true; break
				if has_exit: slots.append(q)
			if slots.size()>=HERD_SIZE: break
		if slots.size()>=HERD_SIZE: break
	for i: int in range(slots.size()):
		var member_id := "surface:kabuk_sirti:%d"%i
		if not removed.has(member_id): spawn(member_id,slots[i])

func site_ok(p: Vector2i,except: String) -> bool:
	if not world.inside(p): return false
	# Reserve other living members' route footprints, not just their last
	# reached centers; movement remains on the existing validated grid.
	for other_id: Variant in animals:
		if other_id==except: continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0: continue
		for cell: Vector2i in other["route"]:
			if maxi(absi(p.x-cell.x),absi(p.y-cell.y))<=1: return false
	var h := world.height_at(p)
	for z: int in range(-1,2):
		for x: int in range(-1,2):
			var q := p+Vector2i(x,z)
			if not world.passable(q) or not world.dry(q) or world.reserved.has(q) or q==world.player_cell or world.height_at(q)!=h or not world.flat_patch(q): return false
	for key: Variant in world.objects:
		if key==except: continue
		var obj: Node3D=world.objects[key]
		if not is_instance_valid(obj): continue
		var q: Vector2i=obj.get_meta("cell",Vector2i(999,999))
		if maxi(absi(p.x-q.x),absi(p.y-q.y))<=1: return false
	return true

func food_at(p: Vector2i) -> bool:
	return world.generator.surface_type(S.nav_sample(p),world.base_height_at(p)) in [1,6,8,22,24]

func water_near(p: Vector2i) -> bool:
	for direction: Vector2i in DIRECTIONS:
		var q := p+direction*2
		if world.inside(q) and not world.dry(q): return true
	return false

func spawn(id: String,p: Vector2i) -> void:
	if not Visual.load_source(): return
	var body := StaticBody3D.new(); body.name="KabukSirti"; body.collision_layer=2; body.collision_mask=0
	body.set_meta("id",id); body.set_meta("kind","kabuk_sirti"); body.set_meta("species_id",SPECIES); body.set_meta("cell",p)
	world.objects_root.add_child(body); body.position=world.center(p)
	var pick := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size=Vector3(1.05,1.02,2.0); pick.shape=box; pick.position.y=0.51; body.add_child(pick)
	var visual := Visual.new(); body.add_child(visual)
	var yaw := float(posmod(p.x*17+p.y*3,4))*PI*0.5
	visual.heading=yaw; visual.rotation.y=yaw; pick.rotation.y=yaw
	var age: String=AGES[clampi(id.get_slice(":",2).to_int(),0,AGES.size()-1)]
	var max_health := MAX_HEALTH*float(AGE_HEALTH[age])
	body.set_meta("age_class",age)
	body.set_meta("herd_id","surface:kabuk_sirti:herd:0")
	var plates := PackedFloat32Array(); plates.resize(14); plates.fill(PLATE_HEALTH)
	world.objects[id]=body
	animals[id]={"body":body,"visual":visual,"pick":pick,"previous":body.position,"render_position":body.position,"yaw":yaw,"previous_yaw":yaw,"render_yaw":yaw,"velocity":0.0,"route":[],"cell":p,"target":p,"home":p,"health":max_health,"max_health":max_health,"age":age,"bravery":float(AGE_BRAVERY[age]),"memory":0.0,"threat_at":Vector3.ZERO,"defense_cooldown":0.0,"plates":plates,"hunger":rng.randf_range(0.42,0.68),"thirst":rng.randf_range(0.22,0.48),"energy":1.0,"state":"idle","clip":"idle","time":0.0,"decision":0.0,"speed":0.0,"provoked":0.0,"death_alternative":rng.randi_range(1,2),"hit_cooldown":0.0}

func change(a: Dictionary,state: String,clip: String) -> void:
	if a["state"]!=state: a["time"]=0.0
	a["state"]=state; a["clip"]=clip

# Perception is staggered from movement. Share only actual close encounters
# or damage reports, never global player position with distant herds.
func perceive(player_at: Vector3) -> void:
	var reports: Array[Dictionary]=[]
	for id: Variant in animals:
		var a: Dictionary=animals[id]
		if float(a["health"])<=0.0: continue
		var body: StaticBody3D=a["body"]
		if body.position.distance_to(player_at)<PANIC_RANGE:
			a["memory"]=MEMORY_SECONDS; a["threat_at"]=player_at
			reports.append({"at":body.position,"threat":player_at})
		elif float(a["provoked"])>0.0 and float(a["memory"])>0.0:
			reports.append({"at":body.position,"threat":a["threat_at"]})
	for id: Variant in animals:
		var a: Dictionary=animals[id]
		if float(a["health"])<=0.0: continue
		var body: StaticBody3D=a["body"]
		var nearest := ALARM_RANGE
		for report: Dictionary in reports:
			var distance := body.position.distance_to(report["at"])
			if distance>=nearest: continue
			nearest=distance
			a["memory"]=MEMORY_SECONDS; a["threat_at"]=report["threat"]
		if float(a["memory"])>0.0 and a["state"] not in ["retreat","defend"]:
			# Finish the currently committed edge; don't snap or reverse
			# midway through a planted gait. Drop its later waypoints.
			var route: Array=a["route"]
			if route.size()>1: route.resize(1)

func herd_anchor(id: String,a: Dictionary) -> Vector3:
	var body: StaticBody3D=a["body"]
	var center := Vector3.ZERO
	var count := 0
	var nearest := INF
	var adult_at := body.position
	for other_id: Variant in animals:
		if other_id==id: continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0: continue
		var other_body: StaticBody3D=other["body"]
		center+=other_body.position; count+=1
		var d := body.position.distance_to(other_body.position)
		if other["age"]=="adult" and d<nearest:
			nearest=d; adult_at=other_body.position
	if a["age"]=="juvenile" and nearest<INF: return adult_at
	return center/float(count) if count>0 else body.position

func juvenile_near(id: String,at: Vector3) -> bool:
	for other_id: Variant in animals:
		if other_id==id: continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0 or other["age"]!="juvenile": continue
		var body: StaticBody3D=other["body"]
		if body.position.distance_to(at)<4.0: return true
	return false

# Future predator can rank *perceived* live prey without owning a second
# health/age state. Age matters, but an exposed wounded adult can outrank
# a healthy protected youngster. No predator is spawned by this API.
func prey_vulnerability(id: String) -> float:
	if not animals.has(id): return -1.0
	var a: Dictionary=animals[id]
	if float(a["health"])<=0.0: return -1.0
	var body: StaticBody3D=a["body"]
	var score := 0.45 if a["age"]=="juvenile" else (0.35 if a["age"]=="old" else 0.0)
	score+=(1.0-float(a["health"])/float(a["max_health"]))*0.65
	score+=(1.0-float(a["energy"]))*0.35
	var guards := 0
	for other_id: Variant in animals:
		if other_id==id: continue
		var other: Dictionary=animals[other_id]
		if float(other["health"])<=0.0 or other["age"]!="adult": continue
		var guard: StaticBody3D=other["body"]
		if guard.position.distance_to(body.position)<4.0: guards+=1
	score+=0.30 if guards==0 else -minf(0.35,float(guards)*0.15)
	return score

func choose_neighbor(id: String,a: Dictionary,player_at: Vector3,mode: String) -> Vector2i:
	var p: Vector2i=a["cell"]; var best := p; var score := -INF
	var anchor := herd_anchor(id,a)
	var origin := world.center(p)
	for d: Vector2i in DIRECTIONS:
		var q := p+d
		if not site_ok(q,id) or not world.can_travel(p,q) or world.height_at(p)!=world.height_at(q): continue
		var pos := world.center(q); var value := rng.randf()*0.25
		var wanted := atan2(float(d.x),float(d.y))
		value-=absf(angle_difference(float(a["yaw"]),wanted))*0.26
		if mode=="retreat":
			# Never plan a fleeing edge toward the remembered danger.
			if pos.distance_to(player_at)<=origin.distance_to(player_at)+0.01: continue
			value+=pos.distance_to(player_at)*3.0
			value-=pos.distance_to(anchor)*0.35
		elif mode=="herd": value-=absf(pos.distance_to(anchor)-2.6)*2.0
		elif mode=="food": value+=3.0 if food_at(q) else 0.0
		elif mode=="water": value+=3.0 if water_near(q) else 0.0
		elif mode=="home": value-=pos.distance_to(world.center(a["home"]))
		if mode not in ["retreat","herd"]:
			value-=maxf(0.0,pos.distance_to(anchor)-HERD_DISTANCE)*0.65
		if value>score: score=value; best=q
	return best

func plan_segment(id: String,a: Dictionary,first: Vector2i,player_at: Vector3) -> void:
	var p: Vector2i=a["cell"]
	var route: Array[Vector2i]=[]
	if first!=p:
		var direction := first-p
		var from := p
		for i: int in range(MAX_SEGMENT):
			var q := from+direction
			if not site_ok(q,id) or not world.can_travel(from,q) or world.height_at(q)!=world.height_at(p): break
			if a["state"]=="retreat" and world.center(q).distance_to(player_at)<world.center(from).distance_to(player_at): break
			route.append(q); from=q
			if a["state"]=="food" and food_at(q): break
			if a["state"]=="water" and water_near(q): break
	a["route"]=route; a["target"]=route[0] if not route.is_empty() else p

func decide(id: String,a: Dictionary,player_at: Vector3) -> void:
	var body: StaticBody3D=a["body"]; var p: Vector2i=a["cell"]
	var distance := body.position.distance_to(player_at)
	var alarm := float(a["memory"])>0.0
	var danger: Vector3=a["threat_at"] if alarm else player_at
	var danger_distance := body.position.distance_to(danger)
	if a["state"]=="defend" and float(a["time"])<1.4: return
	if alarm:
		var escape := choose_neighbor(id,a,danger,"retreat")
		var guarding: bool = a["age"]=="adult" and juvenile_near(id,body.position)
		var can_defend := float(a["bravery"])>=0.7 and float(a["energy"])>0.25 and float(a["defense_cooldown"])<=0.0
		if can_defend and danger_distance<=DEFENSE_RANGE and (guarding or escape==p or float(a["provoked"])>0.0):
			change(a,"defend","threat"); a["defense_cooldown"]=3.0; return
		if escape!=p:
			change(a,"retreat","charge" if float(a["energy"])>0.25 else "trot")
			plan_segment(id,a,escape,danger)
		else: change(a,"alert","threat" if a["age"]=="adult" else "idle")
		return
	if distance<ALERT_RANGE:
		change(a,"alert","threat" if distance<3.8 and a["age"]=="adult" else "idle"); return
	if a["state"] in ["graze","drink"] and a["time"]<4.1: return
	if a["state"]=="rest" and a["time"]<2.0: return
	if a["energy"]<0.25: change(a,"rest","idle"); return
	var anchor := herd_anchor(id,a)
	var mode := "wander"
	if body.position.distance_to(anchor)>HERD_DISTANCE: mode="herd"
	elif a["thirst"]>0.55 and water_near(p): change(a,"drink","graze"); return
	elif a["hunger"]>0.45 and food_at(p): change(a,"graze","graze"); return
	elif body.position.distance_to(world.center(a["home"]))>12.0: mode="home"
	elif a["thirst"]>0.55: mode="water"
	elif a["hunger"]>0.45: mode="food"
	if mode=="wander" and a["state"]=="idle" and a["time"]<2.0: return
	a["target"]=choose_neighbor(id,a,player_at,mode)
	if a["target"]==p: change(a,"idle","idle"); a["time"]=0.0
	else:
		change(a,mode,"trot" if mode=="herd" else "walk")
		plan_segment(id,a,a["target"],player_at)

# Simulate authoritative root and heading at physics frequency. A segment
# contains up to three straight, validated cells: accelerate once, brake once.
# Turning is a genuine separate stepping gait, not a sliding idle rotation.
func tick(dt: float,player_at: Vector3) -> float:
	var damage := 0.0
	sense_timer-=dt
	if sense_timer<=0.0:
		sense_timer=SENSE_INTERVAL
		perceive(player_at)
	for id: Variant in animals:
		var a: Dictionary=animals[id]; var body: StaticBody3D=a["body"]
		a["previous"]=body.position; a["previous_yaw"]=a["yaw"]; a["speed"]=0.0
		if a["health"]<=0.0: continue
		a["time"]+=dt; a["decision"]+=dt; a["provoked"]=maxf(0.0,a["provoked"]-dt); a["hit_cooldown"]=maxf(0.0,a["hit_cooldown"]-dt)
		a["memory"]=maxf(0.0,float(a["memory"])-dt)
		a["defense_cooldown"]=maxf(0.0,float(a["defense_cooldown"])-dt)
		a["hunger"]=clampf(a["hunger"]+(.0015-0.09 if a["state"]=="graze" else .0015)*dt,0,1)
		a["thirst"]=clampf(a["thirst"]+(.0022-0.12 if a["state"]=="drink" else .0022)*dt,0,1)
		a["energy"]=clampf(a["energy"]+(-0.045 if a["clip"]=="charge" else 0.012)*dt,0,1)
		var route: Array=a["route"]
		var from: Vector2i=a["cell"]
		var to: Vector2i=a["target"]
		if to!=from and (not site_ok(to,id) or not world.can_travel(from,to) or world.height_at(from)!=world.height_at(to)):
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
						if to!=a["cell"] and (not site_ok(to,id) or not world.can_travel(a["cell"],to) or world.height_at(a["cell"])!=world.height_at(to)):
							route.clear(); a["target"]=a["cell"]; a["velocity"]=0.0; break
						var edge := Vector2(point.x-body.position.x,point.z-body.position.z).length()
						var step := minf(travel,edge)
						body.position=world.move_on_surface(body.position,point,step); travel-=step
						if edge-step<=0.000001:
							body.position=point; a["cell"]=to; body.set_meta("cell",to); route.pop_front()
							a["target"]=route[0] if not route.is_empty() else to
							if route.is_empty(): a["velocity"]=0.0; a["decision"]=0.2
						else: break
					a["speed"]=Vector2(body.position.x-before.x,body.position.z-before.z).length()/maxf(dt,0.00001)
			else:
				# Recovery may already be at the centre.
				route.pop_front(); a["cell"]=to; a["target"]=route[0] if not route.is_empty() else to; a["decision"]=0.2
		elif a["state"] in ["threat","alert","defend"]:
			var focus: Vector3=a["threat_at"] if float(a["memory"])>0.0 else player_at
			var direction := focus-body.position; direction.y=0
			if direction.length_squared()>0.0001:
				var wanted := atan2(direction.x,direction.z)
				if absf(angle_difference(float(a["yaw"]),wanted))>0.01:
					a["yaw"]=rotate_toward(float(a["yaw"]),wanted,dt*TURN_RATE)
					a["time"]=maxf(0.0,float(a["time"])-dt)
		var pick: CollisionShape3D=a["pick"]; pick.rotation.y=float(a["yaw"])
		# A defensive strike is telegraphed and range/facing checked. A
		# fleeing animal does not damage the player merely by being nearby.
		if a["state"]=="defend" and float(a["time"])>=0.75 and a["hit_cooldown"]<=0.0 and body.position.distance_to(player_at)<DEFENSE_RANGE:
			var toward := player_at-body.position
			if absf(angle_difference(float(a["yaw"]),atan2(toward.x,toward.z)))<0.5:
				damage+=12.0; a["hit_cooldown"]=3.0
		if route.is_empty() and a["decision"]>=0.2:
			a["decision"]=0.0; decide(id,a,player_at)
	return damage

func render(dt: float,alpha: float,paused: bool) -> void:
	if paused: return
	for id: Variant in animals:
		var a: Dictionary=animals[id]; var body: StaticBody3D=a["body"]; var visual: Visual=a["visual"]
		if visual.dead and visual.death_time>=1.8: continue
		var previous: Vector3=a["previous"]; var point := previous.lerp(body.position,alpha)
		var old: Vector3=a["render_position"]
		var yaw := lerp_angle(float(a["previous_yaw"]),float(a["yaw"]),alpha)
		var turn := angle_difference(float(a["render_yaw"]),yaw)
		var travel := Vector2(point.x-old.x,point.z-old.z).length()
		visual.position=point-body.position; visual.heading=yaw; visual.rotation.y=yaw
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
		visual.advance_motion(dt,mode,travel,turn)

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
	a["health"]=maxf(0.0,a["health"]-damage); a["provoked"]=MEMORY_SECONDS
	a["memory"]=MEMORY_SECONDS; a["threat_at"]=attacker
	if a["health"]<=0.0:
		change(a,"death","death_collapse"); a["route"].clear(); a["velocity"]=0.0; removed[id]=true; world.objects.erase(id); body.collision_layer=0
		visual.die(int(a["death_alternative"])); return {"ok":true,"dead":true}
	return {"ok":true,"dead":false}
