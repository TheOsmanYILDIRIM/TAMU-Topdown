extends Node3D
## Shared hunting runtime. Species supply approved bodies, groups and stats.
const World = preload("res://voxel3d/world.gd")
const C = preload("res://voxel3d/mob_config.gd")
const Runtime = preload("res://voxel3d/mob_runtime.gd")
var runtime: Runtime
var pack_targets_cache: Dictionary = {}
const C05Visual = preload("res://voxel3d/iz_avcisi.gd")
const C05Tactics = preload("res://voxel3d/iz_avcisi_tactics.gd")
const C05_ID := "surface:iz_avcisi:0"
const C05_DIRS = C.DIRECTIONS
var c05_removed: Dictionary = {}
const DECISION = C.HUNT_DECISION
const SMELL = C.HUNT_SMELL
const HEARING = C.HUNT_HEARING
const SIGHT = C.HUNT_SIGHT
const REACH = C.HUNT_REACH
const MEAL = C.HUNT_MEAL
var world: World
var populations: Array[Node] = []
var group_providers: Dictionary = {}
var carcasses: Dictionary = {}
var hunters: Dictionary = {}
var noises: Array[Dictionary] = []
var elapsed := 0.0
var decision_timer := 0.0

func setup(target: World,sources: Array[Node],records: Dictionary) -> void:
	world=target; populations=sources; carcasses=records
	for population: Node in populations:
		population.carcasses=records
	group_providers.clear()
	for population: Node in populations:
		if population.has_method("mob_group"):
			var group: String=population.mob_group()
			if not group.is_empty(): group_providers[group]=population
	for id: String in records:
		var provider := population_for(id)
		if is_instance_valid(provider): provider.restore_carcass(id,records[id])

func population_for(id: String) -> Node:
	return group_providers.get(C.instance_group(id))

# Existing non-biological enemies are not eaters.
func register(id: String,body: Node3D,pack: String,scavenger: bool,health: float,speed: float,damage: float) -> bool:
	if id.is_empty() or hunters.has(id) or not is_instance_valid(body) or not is_finite(health) or not is_finite(speed) or not is_finite(damage) or health<=0.0 or speed<=0.0 or damage<=0.0: return false
	if world.objects.has(id) and world.objects[id]!=body: return false
	var cell := world.cell_at(body.position)
	if not world.passable(cell) or not world.dry(cell): return false
	body.position=world.center(cell)
	body.set_meta("kind","hunter"); body.set_meta("id",id); body.set_meta("cell",cell)
	world.objects[id]=body
	hunters[id]={"body":body,"pack":pack,"scavenger":scavenger,"health":health,"speed":speed,"damage":damage,"sated_until":0.0,"ready_at":0.0,"mode":"idle","target":"","goal":cell,"cell":cell,"route":PackedVector2Array(),"token":-1,"requested":Vector2i(999,999),"nav_revision":-1}
	return true

func noise(at: Vector3) -> void:
	if noises.size()>=C.NOISE_CAP: noises.pop_front()
	noises.append({"at":at,"expires":elapsed+C.NOISE_LIFETIME})
	if runtime!=null and runtime.initialized: runtime.signal_threat(at,C.HUNT_HEARING)

func threats() -> Dictionary:
	var result: Dictionary={}
	for id: String in hunters:
		var a: Dictionary=hunters[id]
		if float(a["health"])<=0.0 or not is_instance_valid(a["body"]): continue
		if a["mode"] in ["chase","intercept","strike","contest","drive","aim","stalk"]: result[id]=a["body"].position
	return result

func prey(at: Vector3=Vector3.INF) -> Dictionary:
	var result: Dictionary={}
	var local := runtime!=null and runtime.initialized and at.is_finite()
	var nearby: Array[String]=[]
	if local: nearby=runtime.nearby_ids(at,SIGHT+C.GUARD_RADIUS,"prey")
	for population: Node in populations:
		var ids: Array=nearby if local else population.animals.keys()
		for id: String in ids:
			if not population.animals.has(id): continue
			var a: Dictionary=population.animals[id]
			if float(a["health"])<=0.0: continue
			var body: Node3D=a["body"]
			var vulnerability: float=population.prey_vulnerability(id) if population.has_method("prey_vulnerability") else 1.0-float(a["health"])/float(C.SPECIES[population.mob_species()]["health"])
			result[id]={"body":body,"health":float(a["health"]),"vulnerability":vulnerability,"population":population,"age":str(body.get_meta("age_class","adult")),"herd":str(body.get_meta("herd_id",""))}
	return result

func corpse_at(id: String) -> Vector3:
	if hunters.has(id) and is_instance_valid(hunters[id]["body"]): return hunters[id]["body"].position
	for population: Node in populations:
		if population.animals.has(id): return population.animals[id]["body"].position
	var record: Dictionary=carcasses[id]
	return world.center(Vector2i(int(record["cell"][0]),int(record["cell"][1])))

func same_pack(a: Dictionary,other: Dictionary) -> bool:
	return not String(a["pack"]).is_empty() and a["pack"]==other["pack"]

func choose_prey(at: Vector3,live: Dictionary) -> String:
	var best := -INF
	var result := ""
	for id: String in live:
		var pos: Vector3=live[id]["body"].position
		var distance := at.distance_to(pos)
		if distance>SIGHT or not C.nearby_guard(id,live).is_empty(): continue
		var score := float(live[id]["vulnerability"])-distance/SIGHT*0.5
		if score>best: best=score; result=id
	return result

# Calendar sweep once per day. Corpses decay after three days even if
# no scavenger finds them, and the permanent removed ID is preserved.
var decayed_portions := 0
func decay_carcasses(day: int) -> void:
	for id: String in carcasses.keys():
		var record: Dictionary=carcasses[id]
		if not record.has("decay_day"): record["decay_day"]=mini(2147483647,day+3)
		if day<int(record["decay_day"]): continue
		decayed_portions+=int(record["portions"])
		for population: Node in populations:
			if not population.animals.has(id): continue
			var a: Dictionary=population.animals[id]
			if float(a["health"])>0.0: continue
			if is_instance_valid(a["body"]): a["body"].queue_free()
			population.animals.erase(id)
		if hunters.has(id) and float(hunters[id]["health"])<=0.0:
			if is_instance_valid(hunters[id]["body"]): hunters[id]["body"].queue_free()
			hunters.erase(id)
		carcasses.erase(id)

func nearest_carcass(at: Vector3) -> String:
	var best := INF
	var result := ""
	var ids: Array=carcasses.keys()
	for id: String in hunters:
		if C.instance_species(id,"surface").is_empty() and float(hunters[id]["health"])<=0.0 and int(hunters[id].get("portions",0))>0 and not ids.has(id): ids.append(id)
	for id: String in ids:
		if carcasses.has(id) and int(carcasses[id].get("portions",0))<=0: continue
		var pos := corpse_at(id)
		var distance := at.distance_to(pos)
		if distance>=best or distance>SMELL: continue
		best=distance; result=id
	return result

func nearest_noise(at: Vector3) -> Vector3:
	var best := HEARING
	var result := at
	for event: Dictionary in noises:
		var pos: Vector3=event["at"]
		var distance := at.distance_to(pos)
		if distance<best: best=distance; result=pos
	return result

func goal_near(at: Vector3) -> Vector2i:
	var p := world.cell_at(at)
	if world.passable(p) and world.dry(p): return p
	for radius: int in range(1,4):
		for z: int in range(-radius,radius+1):
			for x: int in range(-radius,radius+1):
				var q := p+Vector2i(x,z)
				if world.passable(q) and world.dry(q): return q
	return p

func actor_cell_taken(p: Vector2i,body: Node3D) -> bool:
	if p==world.player_cell: return true
	var indexed := runtime!=null and runtime.initialized
	var near_prey: Array[String]=[]
	if indexed: near_prey=runtime.nearby_ids(world.center(p),4.8,"prey")
	for population: Node in populations:
		var ids: Array=near_prey if indexed else population.animals.keys()
		for id: String in ids:
			if not population.animals.has(id): continue
			var animal: Dictionary=population.animals[id]
			if float(animal["health"])>0.0:
				if animal["cell"]==p: return true
				if is_instance_valid(body) and body.get_meta("species_id",&"")==&"core:iz_avcisi" and (animal.get("target")==p or p in animal.get("route",[])): return true
	var hunter_ids: Array=runtime.nearby_ids(world.center(p),2.4,"hunter") if indexed else hunters.keys()
	for id: String in hunter_ids:
		if not hunters.has(id): continue
		var other: Dictionary=hunters[id]
		if float(other["health"])>0.0 and other["body"]!=body and (other["cell"]==p or other.get("edge")==p): return true
	return false

func approach_cell(at: Vector3,body: Node3D) -> Vector2i:
	var p := world.cell_at(at)
	var result := world.cell_at(body.position)
	var best := INF
	for z: int in range(-2,3):
		for x: int in range(-2,3):
			var q := p+Vector2i(x,z)
			var pos := world.center(q)
			var gap := pos.distance_to(at)
			if gap<0.65 or gap>REACH: continue
			if str(body.get_meta("species_id",""))=="core:iz_avcisi":
				if not c05_open(q,body): continue
			elif not world.passable(q) or not world.dry(q) or actor_cell_taken(q,body): continue
			var score := pos.distance_to(body.position)
			if score<best: best=score; result=q
	return result

func order(a: Dictionary,mode: String,target: String,at: Vector3) -> void:
	a["mode"]=mode; a["target"]=target
	var body: Node3D=a["body"]
	a["goal"]=approach_cell(at,body) if mode in ["chase","contest","scavenge"] else goal_near(at)

func stop(a: Dictionary,mode: String,target: String="") -> void:
	if runtime!=null and a.has("detour"): runtime.cancel_detour(world,str(a["body"].get_meta("id","")),a)
	a["mode"]=mode; a["target"]=target; a["goal"]=a["cell"]

func away(at: Vector3,origin: Vector3,distance: float) -> Vector3:
	var direction := at-origin; direction.y=0.0
	if direction.length_squared()<0.001: direction=Vector3.RIGHT
	return at+direction.normalized()*distance

# Nearest pack member drives; others aim ahead of the prey.
func plan(id: String,live: Dictionary,pack_targets: Dictionary,player_at: Vector3,player_health: float) -> void:
	var a: Dictionary=hunters[id]
	if float(a["health"])<=0.0 or not is_instance_valid(a["body"]): return
	var at: Vector3=a["body"].position
	if bool(a.get("c05",false)):
		# A defensive adult is dangerous even when the intended prey is a calf.
		# Reuse the existing local snapshot and decision grant; no new scan per frame.
		var danger_id := C05Tactics.close_armored(at,live)
		if not danger_id.is_empty():
			var danger: Node3D=live[danger_id]["body"]
			var previous_target := str(a["locked"])
			if not previous_target.is_empty():
				a["avoid_target"]=previous_target; a["avoid_until"]=elapsed+45.0
			a["locked"]=""; a["pressure_since"]=-1.0; a.erase("pursuit_since")
			a["event_at"]=INF; a["recover_until"]=maxf(float(a["recover_until"]),elapsed+C05Tactics.RECOVERY)
			c05_order(a,"withdraw","",away(at,danger.position,C.C05_ARMOR_RETREAT)); return
		if elapsed<float(a["anim_until"]) or elapsed<float(a["recover_until"]): return
	if float(a["sated_until"])>elapsed:
		var nearby := nearest_carcass(at)
		if not nearby.is_empty() and at.distance_to(corpse_at(nearby))<3.0: order(a,"sated","",away(at,corpse_at(nearby),3.0))
		else: stop(a,"sated")
		return
	var corpse := nearest_carcass(at)
	if not corpse.is_empty():
		var pos := corpse_at(corpse)
		var rival := ""
		var strength := -1.0
		var rival_at := pos
		for other_id: String in hunters:
			if id==other_id: continue
			var other: Dictionary=hunters[other_id]
			if float(other["health"])<=0.0 or same_pack(a,other) or float(other["sated_until"])>elapsed: continue
			var other_at: Vector3=other["body"].position
			if other_at.distance_to(pos)>3.0 or at.distance_to(other_at)>6.0: continue
			if float(other["health"])>strength: strength=other["health"]; rival=other_id; rival_at=other_at
		if player_health>0.0 and player_at.distance_to(pos)<2.0 and at.distance_to(player_at)<6.0 and player_health>strength:
			strength=player_health; rival="player"; rival_at=player_at
		if not rival.is_empty():
			if float(a["health"])>strength or (float(a["health"])==strength and rival!="player" and id<rival):
				order(a,"contest",rival,rival_at)
			elif at.distance_to(pos)<4.0: order(a,"watch",corpse,away(at,pos,4.0))
			else: stop(a,"watch",corpse)
			return
		if at.distance_to(pos)<=REACH: stop(a,"eat",corpse)
		else: order(a,"scavenge",corpse,pos)
		return
	if bool(a.get("c05",false)) and not bool(a["scavenger"]) and a.get("age","adult")!="juvenile" and float(a.get("hunger",C.HUNT_INITIAL_HUNGER))>=C.HUNT_BREED_HUNGER and c05_plan(id,a,live): return
	if not bool(a["scavenger"]) and not bool(a.get("c05",false)):
		var pack: String=a["pack"]
		var target: String=pack_targets.get(pack,"") if not pack.is_empty() else ""
		if not live.has(target) or at.distance_to(live[target]["body"].position)>SIGHT or not C.nearby_guard(target,live).is_empty(): target=choose_prey(at,live)
		if not target.is_empty():
			if not pack.is_empty(): pack_targets[pack]=target
			var pos: Vector3=live[target]["body"].position
			if at.distance_to(pos)<=REACH: stop(a,"strike",target); return
			var driver := id
			var best := at.distance_to(pos)
			for other_id: String in hunters:
				if other_id==id: continue
				var other: Dictionary=hunters[other_id]
				if not same_pack(a,other) or bool(other["scavenger"]) or float(other["health"])<=0.0 or float(other["sated_until"])>elapsed: continue
				var distance: float=other["body"].position.distance_to(pos)
				if distance<best or (is_equal_approx(distance,best) and other_id<driver): best=distance; driver=other_id
			if driver==id: order(a,"chase",target,pos)
			else:
				var drive_at: Vector3=hunters[driver]["body"].position
				order(a,"intercept",target,away(pos,drive_at,2.4))
			return
	var heard := nearest_noise(at)
	if heard.distance_to(at)>0.5: order(a,"investigate","",heard)
	elif bool(a.get("c05",false)):
		# Search instead of remaining stationary forever. Keep a short patrol
		# goal until reached; the normal four-edge planner owns movement.
		if a["mode"]=="patrol" and a["goal"]!=a["cell"] and elapsed<float(a.get("patrol_until",0.0)): return
		var cell: Vector2i=a["cell"]
		# A persistent heading covers territory instead of reselecting an
		# unrelated short direction every decision. Local scent uses the
		# same already bounded prey snapshot; no whole-map query.
		var scent := ""
		var scent_gap := SMELL*SMELL
		if float(a.get("hunger",C.HUNT_INITIAL_HUNGER))>=C.HUNT_BREED_HUNGER and a.get("age","adult")!="juvenile":
			for prey_id: String in live:
				var victim: Dictionary=live[prey_id]
				if C05Tactics.healthy_deer(victim) or C05Tactics.armored_adult(victim) or not C05Tactics.guard(prey_id,live).is_empty(): continue
				if prey_id==str(a.get("avoid_target","")) and elapsed<float(a.get("avoid_until",0.0)): continue
				var distance := at.distance_squared_to(victim["body"].position)
				if distance<scent_gap: scent_gap=distance; scent=prey_id
		if not scent.is_empty():
			var hint: Vector3=live[scent]["body"].position
			var destination := approach_cell(hint,a["body"])
			if destination!=cell:
				c05_order(a,"patrol","",world.center(destination)); a["patrol_until"]=elapsed+15.0; return
		var offset := posmod(int(a.get("patrol_heading",0)),4)
		for j: int in range(4):
			var d: Vector2i=C.DIRECTIONS[posmod(offset+j,4)]
			var q := cell+d*8
			if not world.inside(q) or not c05_open(cell+d,a["body"]): continue
			c05_order(a,"patrol","",world.center(q)); a["patrol_heading"]=posmod(offset+j+1,4); a["patrol_until"]=elapsed+20.0; return
		stop(a,"idle")
	else: stop(a,"idle")

func hurt(id: String,damage: float,attacker: Vector3) -> bool:
	if not hunters.has(id) or damage<=0.0 or not is_finite(damage): return false
	var a: Dictionary=hunters[id]
	if float(a["health"])<=0.0: return false
	a["health"]=maxf(0.0,float(a["health"])-damage)
	noise(attacker)
	if float(a["health"])<=0.0:
		expire_life(id)
	elif bool(a.get("c05",false)):
		a["event_at"]=INF; a["serial"]=int(a["serial"])+1; a["anim_clip"]="hit_left" if int(a["serial"])%2==0 else "hit_right"; a["anim_until"]=elapsed+0.8
		a["recover_until"]=elapsed+3.0; a["pressure_since"]=-1.0; a["locked"]=""
		c05_order(a,"withdraw","",away(a["body"].position,attacker,C.C05_ARMOR_RETREAT))
	return true

func expire_life(id: String) -> bool:
	if not hunters.has(id): return false
	var a: Dictionary=hunters[id]
	if a.get("mode")=="death": return false
	a["health"]=0.0
	world.cancel_path("hunt:"+id)
	if runtime!=null: runtime.release_traversal(world,a,id)
	a.erase("detour")
	world.objects.erase(id)
	var body: Node3D=a["body"]
	if body is CollisionObject3D: body.collision_layer=0
	a["mode"]="death"
	body.set_meta("hunting_dead",true)
	a["portions"]=2
	if bool(a.get("c05",false)):
		a["event_at"]=INF; a["serial"]=int(a["serial"])+1; a["anim_clip"]="death"; a["anim_until"]=INF
	var species := C.instance_species(id,"surface")
	if not species.is_empty() and C.SPECIES[species]["category"]=="hunter":
		c05_removed[id]=true
		var portions := C.corpse_limit(id,"surface")
		a["portions"]=portions
		if portions>0:
			var p := world.cell_at(body.position)
			carcasses[id]={"cell":[p.x,p.y],"portions":portions}
	return true

func eat(id: String,corpse: String) -> bool:
	if not hunters.has(id) or id==corpse: return false
	if not carcasses.has(corpse) and (not C.instance_species(corpse,"surface").is_empty() or not hunters.has(corpse) or int(hunters[corpse].get("portions",0))<=0): return false
	var a: Dictionary=hunters[id]
	if float(a["health"])<=0.0 or not is_instance_valid(a["body"]) or float(a["sated_until"])>elapsed or a["body"].position.distance_to(corpse_at(corpse))>REACH: return false
	if hunters.has(corpse):
		var remains: Dictionary=hunters[corpse]
		if float(remains["health"])>0.0: return false
		if carcasses.has(corpse):
			if not C.take_corpse_portion(carcasses,corpse): return false
			remains["portions"]=int(carcasses[corpse]["portions"]) if carcasses.has(corpse) else 0
		else: remains["portions"]=int(remains["portions"])-1
		if int(remains["portions"])==0:
			var body: Node3D=remains["body"]
			if is_instance_valid(body): body.queue_free()
		feed_reserve(a)
		stop(a,"sated")
		return true
	for population: Node in populations:
		if population.consume_carcass(corpse):
			feed_reserve(a)
			stop(a,"sated")
			return true
	return false

func feed_reserve(a: Dictionary) -> void:
	a["sated_until"]=elapsed+MEAL
	if bool(a.get("c05",false)):
		var relief := C.HUNT_MEAL_RELIEF
		# Share only the consumed portion, not invented food. One nearby cub
		# can receive a fraction; this runs only on a successful meal.
		if a.get("age","adult")=="adult":
			for child: Dictionary in hunters.values():
				if child==a or not bool(child.get("c05",false)) or child.get("age","adult")!="juvenile" or float(child["health"])<=0.0 or not is_instance_valid(child["body"]): continue
				if child["body"].position.distance_squared_to(a["body"].position)>16.0: continue
				var share := minf(0.2,float(child.get("hunger",C.HUNT_INITIAL_HUNGER)))
				child["hunger"]=maxf(0.0,float(child.get("hunger",C.HUNT_INITIAL_HUNGER))-share)
				relief-=share
				break
		a["hunger"]=maxf(0.0,float(a.get("hunger",C.HUNT_INITIAL_HUNGER))-relief)
		a.erase("hunt_window_until"); a.erase("hunt_rest_until")

func advance_hunter_need(id: String,a: Dictionary,dt: float) -> void:
	if not bool(a.get("c05",false)) or float(a["health"])<=0.0: return
	var hunger := minf(1.0,float(a.get("hunger",C.HUNT_INITIAL_HUNGER))+dt*C.HUNT_HUNGER_RATE)
	a["hunger"]=hunger
	if hunger>=1.0:
		a["health"]=maxf(0.0,float(a["health"])-dt*C.HUNT_STARVE_DAMAGE)
		if float(a["health"])<=0.0:
			a["death_cause"]="starvation"
			expire_life(id)

# Asynchronous existing navigation; no synchronous whole-map searches.
func move_agent(id: String,a: Dictionary,dt: float) -> void:
	var body: Node3D=a["body"]
	var cell: Vector2i=a["cell"]
	var goal: Vector2i=a["goal"]
	var route: PackedVector2Array=a["route"]
	var channel := "hunt:"+id
	var centered := body.position.distance_to(world.center(cell))<0.001
	if centered:
		if goal==cell:
			if int(a["token"])>=0: world.cancel_path(channel)
			a["token"]=-1; a["route"]=PackedVector2Array(); a["requested"]=Vector2i(999,999); return
		if a["requested"]!=goal or int(a["nav_revision"])!=world.nav_revision:
			if runtime!=null and not runtime.take_path(): return
			if int(a["token"])>=0: world.cancel_path(channel)
			a["token"]=world.request_path(channel,cell,[goal])
			a["requested"]=goal; a["nav_revision"]=world.nav_revision
			route.clear()
		if int(a["token"])>=0:
			var response := world.take_path(channel,int(a["token"]))
			if response.is_empty(): a["route"]=route; return
			a["token"]=-1
			if response.from==cell:
				route=response.path
				if not route.is_empty(): route.remove_at(0)
		if route.is_empty(): a["route"]=route; return
	if route.is_empty(): return
	var next := Vector2i(route[0])
	if centered and actor_cell_taken(next,body):
		var alternate := cell
		var best := INF
		for direction: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
			var q := cell+direction
			if not travel(cell,q) or not world.dry(q) or actor_cell_taken(q,body): continue
			var distance: float=float(q.distance_squared_to(goal))
			if distance<best: best=distance; alternate=q
		a["requested"]=Vector2i(999,999)
		route.clear()
		if alternate==cell: a["route"]=route; return
		route.append(Vector2(alternate)); next=alternate
	if not travel(cell,next) or not world.dry(next):
		body.position=world.center(cell); a["route"]=PackedVector2Array(); a["requested"]=Vector2i(999,999); return
	var point := world.center(next)
	var direction := point-body.position; direction.y=0.0
	if direction.length_squared()>0.000001: body.rotation.y=atan2(direction.x,direction.z)
	body.position=world.move_on_surface(body.position,point,minf(body.position.distance_to(point),float(a["speed"])*dt))
	if body.position.distance_to(point)<0.001:
		body.position=point; a["cell"]=next; body.set_meta("cell",next); route.remove_at(0)
	a["route"]=route

func tick(dt: float,player_at: Vector3,player_health: float) -> float:
	elapsed+=dt
	for i: int in range(noises.size()-1,-1,-1):
		if float(noises[i]["expires"])<=elapsed: noises.remove_at(i)
	if hunters.is_empty(): return 0.0
	decision_timer-=dt
	var damage := 0.0
	var due: Array[String]=[]
	if runtime==null:
		if decision_timer<=0.0:
			decision_timer=DECISION
			for id: String in hunters: due.append(id)
			pack_targets_cache.clear()
	else:
		for id: String in hunters:
			if runtime.granted.has(id): due.append(id)
	if not due.is_empty():
		var live_by_id: Dictionary={}
		for id: String in due:
			var a: Dictionary=hunters[id]
			if float(a["health"])<=0.0 or not is_instance_valid(a["body"]) or a.has("terrain_motion"): continue
			if runtime!=null and not runtime.take_decision(id): continue
			var live := prey(a["body"].position)
			live_by_id[id]=live
			plan(id,live,pack_targets_cache,player_at,player_health)
			if runtime!=null: runtime.finish_decision()
		for id: String in due:
			if not live_by_id.has(id): continue
			var live: Dictionary=live_by_id[id]
			var a: Dictionary=hunters[id]
			if float(a["health"])<=0.0 or elapsed<float(a["ready_at"]): continue
			if bool(a.get("c05",false)):
				if elapsed>=float(a["anim_until"]) and a["body"].position.distance_to(world.center(a["cell"]))<0.001:
					var c05_target: String=a["target"]
					if a["mode"]=="eat": c05_event(a,"feed",c05_target,C.C05_FEED_IMPACT,C.C05_FEED_DURATION)
					elif a["mode"]=="contest":
						var rival_at: Vector3=player_at if c05_target=="player" else (hunters[c05_target]["body"].position if hunters.has(c05_target) and is_instance_valid(hunters[c05_target]["body"]) else Vector3(INF,INF,INF))
						if a["body"].position.distance_to(rival_at)<=REACH: c05_event(a,"bite",c05_target,C.C05_BITE_IMPACT,C.C05_BITE_DURATION)
				continue
			var at: Vector3=a["body"].position
			var target: String=a["target"]
			if a["mode"]=="eat":
				if eat(id,target): a["ready_at"]=elapsed+1.0
			elif a["mode"]=="strike" and live.has(target):
				var fresh := prey(at)
				if not fresh.has(target) or not C.nearby_guard(target,fresh).is_empty(): continue
				var victim: Dictionary=fresh[target]
				if at.distance_to(victim["body"].position)<=REACH and victim["population"].hurt(target,float(a["damage"]),at).get("ok",false):
					a["ready_at"]=elapsed+1.0; noise(at)
			elif a["mode"]=="contest":
				if target=="player" and at.distance_to(player_at)<=REACH:
					damage+=float(a["damage"]); a["ready_at"]=elapsed+1.0; noise(at)
				elif hunters.has(target) and at.distance_to(hunters[target]["body"].position)<=REACH and hurt(target,float(a["damage"]),at):
					a["ready_at"]=elapsed+1.0
	for id: String in hunters:
		var a: Dictionary=hunters[id]
		if bool(a.get("c05",false)):
			if not is_instance_valid(a["body"]): continue
			a["previous"]=a["body"].position; a["previous_yaw"]=a["yaw"]
			if float(a["health"])>0.0:
				advance_hunter_need(id,a,dt)
				if float(a["health"])<=0.0: continue
				damage+=c05_apply_event(id,a,player_at)
				c05_move(a,dt)
		elif float(a["health"])>0.0: move_agent(id,a,dt)
	return damage

# All C05 instances share one bounded local planner and hunting authority.
# The original slot zero remains the default for older worlds.
func spawn_c05(removed: Dictionary,protected: Vector2i,slot: int=0,live_record: Dictionary={},birth: String="") -> bool:
	var id := C.instance_id("core:iz_avcisi",slot) if birth.is_empty() else birth
	if not birth.is_empty() and (not C.is_birth_id(birth) or C.instance_species(birth,"surface")!="core:iz_avcisi" or (live_record.is_empty() and not carcasses.has(birth))): return false
	if id.is_empty() or hunters.has(id) or world.objects.has(id): return false
	c05_removed=removed
	if not C05Visual.load_source(): return false
	if removed.has(id) and not carcasses.has(id): return false
	var p := Vector2i(999,999)
	if carcasses.has(id):
		var record: Dictionary=carcasses[id]
		p=Vector2i(int(record["cell"][0]),int(record["cell"][1]))
	elif not live_record.is_empty():
		p=C.cell_value(live_record["cell"])
		if not c05_open(p) or not c05_spawn_clear(p): return false
	else:
		var live := prey(); var focus := Vector3.ZERO; var found := false
		for key: String in live:
			if not found or live[key]["age"]=="juvenile":
				focus=live[key]["body"].position; found=true
				if live[key]["age"]=="juvenile": break
		if not found: return false
		var origin := world.cell_at(focus); var best := -INF
		for radius: int in range(6,13):
			for x: int in range(-radius,radius+1):
				for z: int in range(-radius,radius+1):
					if maxi(absi(x),absi(z))!=radius: continue
					var q := origin+Vector2i(x,z)
					if q.distance_squared_to(protected)<25 or not c05_open(q) or not c05_spawn_clear(q): continue
					var exits := 0
					for d: Vector2i in C05_DIRS:
						if c05_open(q+d) and travel(q,q+d) and world.height_at(q)==world.height_at(q+d): exits+=1
					if exits==0: continue
					var score := float(exits)*2.0-absf(world.center(q).distance_to(focus)-6.0)
					if score>best: best=score; p=q
			if p!=Vector2i(999,999): break
	if not world.inside(p): return false
	var body := StaticBody3D.new(); body.name="IzAvcisi"; body.collision_layer=2; body.collision_mask=0
	world.objects_root.add_child(body); body.position=world.center(p)
	if not register(id,body,"",false,C.C05_HEALTH,C.C05_RUN,C.C05_DAMAGE): body.queue_free(); return false
	body.set_meta("species_id",&"core:iz_avcisi")
	var pick := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size=Vector3(0.74,1.25,1.55)
	pick.shape=box; pick.position=Vector3(0,0.62,0.12); body.add_child(pick)
	var visual := C05Visual.new(); body.add_child(visual); visual.reset_motion(body.position,0.0)
	var a: Dictionary=hunters[id]
	a.merge({"c05":true,"visual":visual,"previous":body.position,"previous_yaw":0.0,"yaw":0.0,"velocity":0.0,"edge":p,"last_cell":p,"edge_revision":world.nav_revision,"locked":"","pressure_since":-1.0,"recover_until":0.0,"serial":0,"anim_clip":"","anim_until":0.0,"event_at":INF,"event_target":"","event_kind":"","edge_checks":0,"decision_count":0},true)
	if carcasses.has(id):
		a["health"]=0.0; a["mode"]="death"; a["portions"]=int(carcasses[id]["portions"]); a["anim_clip"]="death"; a["anim_until"]=INF
		body.collision_layer=0; body.set_meta("hunting_dead",true); world.objects.erase(id)
		visual.clip="death"; visual.time=2.5; visual.event_serial=0; visual.blend=1.0; visual.pose=C05Visual.sample("death",2.5); visual.publish()
	elif not live_record.is_empty():
		a["health"]=float(live_record["health"])
		a["sated_until"]=elapsed+float(live_record["satiety"])
		if live_record.has("hunger"): a["hunger"]=float(live_record["hunger"])
		C.restore_life(id,a,live_record)
	else: a["hunger"]=C.HUNT_INITIAL_HUNGER
	return true

# One shared hunter source. New native hunters register a constructor
# in the catalog and retain this common lifecycle/corpse authority.
func spawn_catalog(species: String,removed: Dictionary,protected: Vector2i,slot: int,record: Dictionary={}) -> bool:
	var entry: Dictionary=C.SPECIES.get(species,{})
	if entry.get("category")!="hunter": return false
	var method := str(entry.get("spawn_method",""))
	if method.is_empty() or not has_method(method): return false
	return bool(call(method,removed,protected,slot,record))

func restore_live(id: String,record: Dictionary) -> bool:
	var species := C.instance_species(id,"surface")
	if C.is_birth_id(id):
		return species=="core:iz_avcisi" and spawn_c05(c05_removed,world.player_cell,0,record,id)
	return spawn_catalog(species,c05_removed,world.player_cell,int(id.get_slice(":",2)),record)

func capture_live_record(id: String) -> Dictionary:
	return C.capture_actor(id,hunters[id],"surface",Vector2i.ZERO,elapsed) if hunters.has(id) else {}

func save_live_records() -> Dictionary:
	var result: Dictionary={}
	for id: String in hunters:
		var record := capture_live_record(id)
		if not record.is_empty(): result[id]=record
	return result

func suspend_live(id: String) -> bool:
	if not hunters.has(id): return false
	var a: Dictionary=hunters[id]
	if bool(a.get("c05",false)) and (elapsed<float(a["anim_until"]) or is_finite(float(a["event_at"]))): return false
	if int(a.get("token",-1))>=0 or a.has("detour"): return false
	if not Runtime.safe_to_suspend(world,a): return false
	world.cancel_path("hunt:"+id)
	return Runtime.detach_live(world,hunters,id)

# Spawn may occur between index rebuilds; check current hunter reservations
# once at creation, not on each movement edge.
func c05_spawn_clear(p: Vector2i) -> bool:
	for a: Dictionary in hunters.values():
		if float(a["health"])>0.0 and (a["cell"]==p or a.get("edge")==p): return false
	return true

func c05_open(p: Vector2i,body: Node3D=null) -> bool:
	if not Runtime.terrain_site(world,p,"core:iz_avcisi",runtime if runtime!=null and runtime.initialized else null): return false
	if runtime!=null and runtime.initialized:
		var except := str(body.get_meta("id","")) if is_instance_valid(body) else ""
		return not runtime.mob_occupied(world,p,"core:iz_avcisi",except)
	return not actor_cell_taken(p,body)

func c05_order(a: Dictionary,mode: String,target: String,point: Vector3) -> void:
	a["mode"]=mode; a["target"]=target; a["goal"]=world.cell_at(point)

func c05_plan(_id: String,a: Dictionary,live: Dictionary) -> bool:
	# False lets the shared noise/idle fallback run; carcass/contest is shared.
	var body: Node3D=a["body"]; var at := body.position
	a["decision_count"]=int(a["decision_count"])+1
	if elapsed<float(a["recover_until"]):
		if a["mode"]!="withdraw": stop(a,"withdraw")
		return true
	# A failed hunt must not restart indefinitely by switching prey IDs.
	# During this calm interval the shared carcass/feeding path remains available.
	if elapsed<float(a.get("hunt_rest_until",0.0)):
		if a["mode"]=="withdraw" and a["goal"]!=a["cell"] and elapsed<float(a.get("hunt_rest_started",0.0))+3.0: return true
		return false
	var avoided := str(a.get("avoid_target",""))
	var target := C05Tactics.select(at,live,str(a["locked"]),avoided if elapsed<float(a.get("avoid_until",0.0)) else "")
	if target.is_empty(): a["locked"]=""; a["pressure_since"]=-1.0; a.erase("pursuit_since"); return false
	var victim_at: Vector3=live[target]["body"].position
	if not a.has("hunt_window_until"):
		a["hunt_window_until"]=elapsed+lerpf(C.C05_HUNT_WINDOW,C.C05_HUNGRY_WINDOW,clampf((float(a.get("hunger",C.HUNT_INITIAL_HUNGER))-0.65)/0.35,0.0,1.0))
	if elapsed>=float(a["hunt_window_until"]):
		a.erase("hunt_window_until"); a["hunt_rest_started"]=elapsed; a["hunt_rest_until"]=elapsed+lerpf(C.C05_HUNT_REST,12.0,clampf((float(a.get("hunger",C.HUNT_INITIAL_HUNGER))-0.65)/0.35,0.0,1.0))
		a["locked"]=""; a["pressure_since"]=-1.0; a.erase("pursuit_since")
		a["event_at"]=INF
		c05_order(a,"withdraw","",away(at,victim_at,C.C05_ARMOR_RETREAT)); return true
	if target!=str(a["locked"]) or not a.has("pursuit_since"):
		a["pursuit_since"]=elapsed
	a["locked"]=target
	var victim: Node3D=live[target]["body"]; var pos := victim.position
	var guard := C05Tactics.guard(target,live)
	if not guard.is_empty():
		var adult: Node3D=live[guard]["body"]
		if float(a["pressure_since"])<0.0: a["pressure_since"]=elapsed
		var duration := elapsed-float(a["pressure_since"])
		if duration>=C05Tactics.PRESSURE_TIME:
			a["recover_until"]=elapsed+C05Tactics.RECOVERY; a["pressure_since"]=-1.0; a["locked"]=""
			a["avoid_target"]=target; a["avoid_until"]=elapsed+45.0
			c05_order(a,"withdraw","",away(at,adult.position,C.C05_ARMOR_RETREAT if C05Tactics.armored_adult(live[guard]) else 3.0)); return true
		var side := 1.0 if int(duration/2.0)%2==0 else -1.0
		var armored := C05Tactics.armored_adult(live[guard])
		var flank := C05Tactics.flank(at,adult.position,pos,side,armored)
		# After the first pressure burst try the gap between calf and guard.
		# A failed separation is abandoned by the same six-second timer.
		if not armored and duration>=2.0 and duration<4.0:
			var axis := adult.position-pos; axis.y=0.0
			if axis.length_squared()>0.01:
				axis=axis.normalized()
				flank=(adult.position+pos)*0.5+Vector3(-axis.z,0,axis.x)*side*1.2
		c05_order(a,"stalk" if at.distance_to(adult.position)>3.6 else "drive",target,flank)
		return true
	a["pressure_since"]=-1.0
	var gap := at.distance_to(pos)
	# A healthy deer that escaped the ambush is allowed to get away. Other
	# prey still have a longer, bounded pursuit window. Close successful
	# attacks reset the window; the calf-pressure timer is separate.
	var pursuit_limit := 5.0 if C05Tactics.healthy_deer(live[target]) else 14.0
	# Stalking is an approach, not the sprint itself. Start the bounded
	# pursuit clock when the prey detects the hunter and the chase begins.
	if a["mode"]=="stalk" and gap>C.C05_STALK_DETECT: a["pursuit_since"]=elapsed
	if gap>REACH and elapsed-float(a.get("pursuit_since",elapsed))>=pursuit_limit:
		a["avoid_target"]=target; a["avoid_until"]=elapsed+45.0; a["locked"]=""; a.erase("pursuit_since")
		a["recover_until"]=elapsed+C05Tactics.RECOVERY
		c05_order(a,"withdraw","",away(at,pos,3.0)); return true
	if gap<=REACH and body.position.distance_to(world.center(a["cell"]))<0.001:
		if c05_aligned(a,pos):
			stop(a,"strike",target); c05_event(a,"bite",target,C.C05_BITE_IMPACT,C.C05_BITE_DURATION)
		else: stop(a,"aim",target)
	else:
		c05_order(a,"stalk" if gap>C.C05_STALK_DETECT else "chase",target,pos)
		# The prey owns its cell. Choose a legal attack position instead of
		# asking the local planner or HPA to enter an occupied destination.
		if gap<=6.0:
			var approach := approach_cell(pos,body)
			if approach!=a["cell"]: a["goal"]=approach
	return true

func c05_event(a: Dictionary,clip: String,target: String,impact: float,duration: float) -> void:
	a["serial"]=int(a["serial"])+1; a["anim_clip"]=clip; a["anim_until"]=elapsed+duration
	a["event_kind"]=clip; a["event_target"]=target; a["event_at"]=elapsed+impact
	if clip=="bite": a["bite_attempts"]=int(a.get("bite_attempts",0))+1

func c05_apply_event(id: String,a: Dictionary,player_at: Vector3) -> float:
	if elapsed<float(a["event_at"]): return 0.0
	a["event_at"]=INF
	var target: String=a["event_target"]; var at: Vector3=a["body"].position
	if a["event_kind"]=="feed": eat(id,target); return 0.0
	if a["event_kind"]!="bite": return 0.0
	if a["mode"]=="contest":
		if target=="player" and at.distance_to(player_at)<=REACH: noise(at); return float(a["damage"])
		if hunters.has(target) and is_instance_valid(hunters[target]["body"]) and at.distance_to(hunters[target]["body"].position)<=REACH: hurt(target,float(a["damage"]),at)
		return 0.0
	# One fresh bounded snapshot at impact: a returning adult cancels the bite.
	var live := prey(at)
	if live.has(target) and C05Tactics.guard(target,live).is_empty():
		var victim: Dictionary=live[target]
		if at.distance_to(victim["body"].position)<=REACH and c05_aligned(a,victim["body"].position) and victim["population"].hurt(target,float(a["damage"]),at).get("ok",false):
			a["pursuit_since"]=elapsed
			a["successful_bites"]=int(a.get("successful_bites",0))+1
			noise(at)
	return 0.0

func c05_choose_edge(a: Dictionary) -> Vector2i:
	var cell: Vector2i=a["cell"]; var goal: Vector2i=a["goal"]
	var body: Node3D=a["body"]; var best := INF; var result := cell
	if cell==goal: return cell
	var id := str(body.get_meta("id",""))
	if runtime!=null and a.has("detour"):
		var guided := runtime.detour_next(world,id,a,"core:iz_avcisi",goal)
		if guided!=cell or a.has("detour"): return guided
	for d: Vector2i in C05_DIRS:
		var q := cell+d
		# Four bounded neighbor checks per completed edge, no A*/HPA requests.
		a["edge_checks"]=int(a["edge_checks"])+1
		var macro := runtime.traversal_option(world,cell,d,"core:iz_avcisi",id) if runtime!=null and runtime.initialized else cell
		var route_distance := float(q.distance_squared_to(goal))
		if macro!=cell:
			var projection := (goal.x-cell.x)*d.x+(goal.y-cell.y)*d.y
			if projection>=int(C.movement_profile("core:iz_avcisi")["step_lead"]):
				var along := clampi(projection,1,(macro.x-cell.x)*d.x+(macro.y-cell.y)*d.y)
				var nearest := cell+d*along
				var approach := float(nearest.distance_squared_to(goal))
				if approach<route_distance: q=macro; route_distance=approach
		if q!=macro and (not c05_open(q,body) or not Runtime.terrain_edge(world,cell,q,"core:iz_avcisi",runtime if runtime!=null and runtime.initialized else null)): continue
		var score := route_distance+(1.5 if q==a["last_cell"] else 0.0)+absf(angle_difference(float(a["yaw"]),atan2(float(d.x),float(d.y))))*0.3
		if score<best: best=score; result=q
	# Local four-neighbour choices remain the default. Only repeated failure
	# to get closer unlocks one globally budgeted async detour.
	if result==cell or result.distance_squared_to(goal)>=cell.distance_squared_to(goal):
		a["stall_edges"]=int(a.get("stall_edges",0))+1
	else: a["stall_edges"]=0
	if runtime!=null and int(a["stall_edges"])>=3:
		var guided := runtime.detour_next(world,id,a,"core:iz_avcisi",goal)
		if guided!=cell or a.has("detour"):
			a["stall_edges"]=0
			return guided
	return result

func c05_aligned(a: Dictionary,target: Vector3) -> bool:
	var delta: Vector3=target-a["body"].position
	return Vector2(delta.x,delta.z).length_squared()<0.000001 or absf(angle_difference(float(a["yaw"]),atan2(delta.x,delta.z)))<0.32

func c05_face(a: Dictionary,target: Vector3,dt: float) -> float:
	var body: Node3D=a["body"]; var diff := target-body.position; diff.y=0.0
	if diff.length_squared()<0.000001: return 0.0
	var wanted := atan2(diff.x,diff.z); var angle := angle_difference(float(a["yaw"]),wanted)
	a["yaw"]=wrapf(float(a["yaw"])+clampf(angle,-C.C05_TURN*dt,C.C05_TURN*dt),-PI,PI)
	# Rotate the pick shape, not the separately animated visual/root.
	var pick := body.get_child(0) as CollisionShape3D
	if pick!=null: pick.rotation.y=float(a["yaw"]); pick.position=Basis(Vector3.UP,float(a["yaw"]))*Vector3(0,0.62,0.12)
	return absf(angle)

func c05_move(a: Dictionary,dt: float) -> void:
	var body: Node3D=a["body"]; var cell: Vector2i=a["cell"]
	var id := str(body.get_meta("id",""))
	if runtime!=null and a.has("terrain_motion"):
		var gait_name: String=a["terrain_motion"]["gait"]
		var cruise := C.C05_RUN if gait_name=="gallop" else (C.C05_TROT if gait_name=="trot" else C.C05_WALK)
		runtime.advance_traversal(world,a,id,"core:iz_avcisi",dt,cruise,C.C05_TURN,C.C05_ACCEL)
		var terrain_pick := body.get_child(0) as CollisionShape3D
		if terrain_pick!=null:
			terrain_pick.rotation.y=float(a["yaw"]); terrain_pick.position=Basis(Vector3.UP,float(a["yaw"]))*Vector3(0,0.62,0.12)
		return
	var edge: Vector2i=a["edge"]; var centered := body.position.distance_to(world.center(cell))<0.001
	if centered:
		if a["mode"] in ["idle","strike","eat","death"] or elapsed<float(a["anim_until"]) or a["goal"]==cell:
			if runtime!=null: runtime.cancel_detour(world,str(body.get_meta("id","")),a)
			a["velocity"]=0.0; a["edge"]=cell; body.set_meta("hunt_edge",cell)
			var target: String=a["target"]
			if world.objects.has(target): c05_face(a,world.objects[target].position,dt)
			elif carcasses.has(target): c05_face(a,corpse_at(target),dt)
			return
		# Reuse the chosen edge while turning. A changed navigation revision
		# invalidates only that edge. No repeated scan while blocked.
		if edge==cell or int(a["edge_revision"])!=world.nav_revision:
			if elapsed<float(a.get("next_edge_at",0.0)): return
			edge=c05_choose_edge(a); a["edge"]=edge; body.set_meta("hunt_edge",edge); a["edge_revision"]=world.nav_revision
			if edge==cell: a["velocity"]=0.0; a["next_edge_at"]=elapsed+DECISION; return
	if edge==cell: return
	var delta := edge-cell
	if centered and maxi(absi(delta.x),absi(delta.y))>1:
		var gait_name := "gallop" if a["mode"] in ["chase","drive","withdraw"] else ("trot" if a["mode"] in ["contest","scavenge"] else "walk")
		if runtime!=null and runtime.begin_traversal(world,a,id,"core:iz_avcisi",edge,gait_name): return
		a["edge"]=cell; body.set_meta("hunt_edge",cell); a["next_edge_at"]=elapsed+DECISION
		return
	if int(a["edge_revision"])!=world.nav_revision and not Runtime.terrain_edge(world,cell,edge,"core:iz_avcisi",runtime if runtime!=null and runtime.initialized else null):
		body.position=world.center(cell); a["edge"]=cell; body.set_meta("hunt_edge",cell); a["velocity"]=0.0; return
	if centered:
		var clear := c05_open(edge,body)
		if clear and runtime!=null and runtime.initialized:
			clear=runtime.mob_edge_clear(world,cell,edge,"core:iz_avcisi",str(body.get_meta("id","")))
		if not clear:
			a["edge"]=cell; body.set_meta("hunt_edge",cell); a["next_edge_at"]=elapsed+DECISION
			return
	var point := world.center(edge); var angle := c05_face(a,point,dt)
	var speed := C.C05_RUN if a["mode"] in ["chase","drive","withdraw"] else (C.C05_TROT if a["mode"] in ["contest","scavenge"] else (C.C05_STALK if a["mode"]=="stalk" else C.C05_WALK))
	if angle>0.32: speed*=clampf(1.0-angle/1.0,0.0,1.0)
	if centered and angle>0.65: speed=0.0
	a["velocity"]=move_toward(float(a["velocity"]),speed,dt*C.C05_ACCEL)
	body.position=world.move_on_surface(body.position,point,minf(body.position.distance_to(point),float(a["velocity"])*dt))
	if body.position.distance_to(point)<0.001:
		body.position=point; a["last_cell"]=cell; a["cell"]=edge; body.set_meta("cell",edge)
		a["edge_revision"]=world.nav_revision

func render_c05(dt: float,alpha: float,paused: bool) -> void:
	render_catalog(dt,alpha,paused)

func render_catalog(dt: float,alpha: float,paused: bool) -> void:
	if paused: return
	for id: String in hunters:
		var a: Dictionary=hunters[id]
		if bool(a.get("c05",false)): render_c05_instance(id,a,dt,alpha)
		else:
			var draw: Callable=a.get("render_callback",Callable())
			if draw.is_valid(): draw.call(id,a,dt,alpha)

func render_c05_instance(id: String,a: Dictionary,dt: float,alpha: float) -> void:
	var body: Node3D=a["body"]
	if not is_instance_valid(body): return
	var v: C05Visual=a["visual"]
	if not is_instance_valid(v): return
	var at: Vector3=a["previous"].lerp(body.position,alpha)
	var yaw := lerp_angle(float(a["previous_yaw"]),float(a["yaw"]),alpha)
	v.position=at-body.position
	var requested := "idle"
	if a["mode"]=="death": requested="death"
	elif elapsed<float(a["anim_until"]): requested=str(a["anim_clip"])
	else:
		var speed := float(a["velocity"])
		if speed>1.5: requested="gallop"
		elif speed>0.93: requested="trot"
		elif speed>0.08: requested="stalk" if a["mode"]=="stalk" else "walk"
		elif absf(angle_difference(v.heading,yaw))>0.004: requested="walk"
		elif a["mode"]=="drive": requested="threat"
		elif a["mode"]=="watch" or a["mode"]=="investigate": requested="listen"
	var pose_dt := dt
	if runtime!=null:
		v.visible=runtime.drawn(id)
		if float(a["health"])>0.0 and runtime.consume_wake(id): v.reset_motion(at,yaw)
		pose_dt=runtime.pose_delta(id,dt,at)
	else:
		v.visible=true
	if requested=="death" and v.clip=="death" and v.time>=2.5:
		a["visual_done"]=true; return
	if pose_dt<=0.0: return
	var terrain_draw := runtime!=null and runtime.draw_traversal(a,at)
	if not terrain_draw:
		if a.has("terrain_drawn") or a.has("terrain_exit"):
			a.erase("terrain_drawn"); a.erase("terrain_exit"); v.reset_motion(at,yaw)
		var precise := runtime==null or not runtime.simplified_pose(id)
		v.advance(at,yaw,pose_dt,requested,int(a["serial"]),Callable(world,"surface_y_at"),precise)
	if runtime!=null: runtime.finish_pose()

func travel(a: Vector2i,b: Vector2i) -> bool:
	return runtime.travel(world,a,b) if runtime!=null and runtime.initialized else world.can_travel(a,b)

func flat(p: Vector2i) -> bool:
	return runtime.flat(world,p) if runtime!=null and runtime.initialized else world.flat_patch(p)

func mob_tick(dt: float,at: Vector3,health: float,_threats: Dictionary,_defend: Callable) -> float:
	return tick(dt,at,health)
