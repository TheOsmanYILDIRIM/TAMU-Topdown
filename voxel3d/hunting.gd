extends Node3D
## Shared hunting runtime. Species supply approved bodies, groups and stats.
const World = preload("res://voxel3d/world.gd")
const DECISION := 0.35
const SMELL := 12.0
const HEARING := 18.0
const SIGHT := 10.0
const REACH := 1.8
const MEAL := 30.0
var world: World
var populations: Array[Node] = []
var carcasses: Dictionary = {}
var hunters: Dictionary = {}
var noises: Array[Dictionary] = []
var elapsed := 0.0
var decision_timer := 0.0

func setup(target: World,sources: Array[Node],records: Dictionary) -> void:
	world=target; populations=sources; carcasses=records
	for population: Node in populations:
		population.carcasses=records
	for id: String in records:
		for population: Node in populations:
			if (id.begins_with("surface:kabuk_sirti:") and population.name=="KabukSirtiPopulation") or (id.begins_with("surface:woodland_deer:") and population.name=="WoodlandDeerPopulation"):
				population.restore_carcass(id,records[id])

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
	if noises.size()>=16: noises.pop_front()
	noises.append({"at":at,"expires":elapsed+6.0})

func threats() -> Dictionary:
	var result: Dictionary={}
	for id: String in hunters:
		var a: Dictionary=hunters[id]
		if float(a["health"])<=0.0 or not is_instance_valid(a["body"]): continue
		if a["mode"] in ["chase","intercept","strike","contest"]: result[id]=a["body"].position
	return result

func prey() -> Dictionary:
	var result: Dictionary={}
	for population: Node in populations:
		for id: String in population.animals:
			var a: Dictionary=population.animals[id]
			if float(a["health"])<=0.0: continue
			var body: Node3D=a["body"]
			var vulnerability: float=population.prey_vulnerability(id) if population.has_method("prey_vulnerability") else 1.0-float(a["health"])/45.0
			result[id]={"body":body,"vulnerability":vulnerability,"population":population}
	return result

func corpse_at(id: String) -> Vector3:
	if hunters.has(id): return hunters[id]["body"].position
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
		if distance>SIGHT: continue
		var score := float(live[id]["vulnerability"])-distance/SIGHT*0.5
		if score>best: best=score; result=id
	return result

func nearest_carcass(at: Vector3) -> String:
	var best := INF
	var result := ""
	var ids: Array=carcasses.keys()
	for id: String in hunters:
		if int(hunters[id].get("portions",0))>0: ids.append(id)
	for id: String in ids:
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
	for population: Node in populations:
		for id: String in population.animals:
			var animal: Dictionary=population.animals[id]
			if float(animal["health"])>0.0 and animal["cell"]==p: return true
	for id: String in hunters:
		var other: Dictionary=hunters[id]
		if float(other["health"])>0.0 and other["body"]!=body and other["cell"]==p: return true
	return false

func approach_cell(at: Vector3,body: Node3D) -> Vector2i:
	var p := world.cell_at(at)
	var result := world.cell_at(body.position)
	var best := INF
	for z: int in range(-2,3):
		for x: int in range(-2,3):
			var q := p+Vector2i(x,z)
			if not world.passable(q) or not world.dry(q) or actor_cell_taken(q,body): continue
			var pos := world.center(q)
			var gap := pos.distance_to(at)
			if gap<1.0 or gap>REACH: continue
			var score := pos.distance_to(body.position)
			if score<best: best=score; result=q
	return result

func order(a: Dictionary,mode: String,target: String,at: Vector3) -> void:
	a["mode"]=mode; a["target"]=target
	var body: Node3D=a["body"]
	a["goal"]=approach_cell(at,body) if mode in ["chase","contest","scavenge"] else goal_near(at)

func stop(a: Dictionary,mode: String,target: String="") -> void:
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
	if not bool(a["scavenger"]):
		var pack: String=a["pack"]
		var target: String=pack_targets.get(pack,"") if not pack.is_empty() else ""
		if not live.has(target) or at.distance_to(live[target]["body"].position)>SIGHT: target=choose_prey(at,live)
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
	else: stop(a,"idle")

func hurt(id: String,damage: float,attacker: Vector3) -> bool:
	if not hunters.has(id) or damage<=0.0 or not is_finite(damage): return false
	var a: Dictionary=hunters[id]
	if float(a["health"])<=0.0: return false
	a["health"]=maxf(0.0,float(a["health"])-damage)
	noise(attacker)
	if float(a["health"])<=0.0:
		world.cancel_path("hunt:"+id)
		world.objects.erase(id)
		var body: Node3D=a["body"]
		if body is CollisionObject3D: body.collision_layer=0
		a["mode"]="death"
		body.set_meta("hunting_dead",true)
		a["portions"]=2
	return true

func eat(id: String,corpse: String) -> bool:
	if not hunters.has(id): return false
	if not carcasses.has(corpse) and (not hunters.has(corpse) or int(hunters[corpse].get("portions",0))<=0): return false
	var a: Dictionary=hunters[id]
	if float(a["health"])<=0.0 or float(a["sated_until"])>elapsed or a["body"].position.distance_to(corpse_at(corpse))>REACH: return false
	if hunters.has(corpse):
		var remains: Dictionary=hunters[corpse]
		remains["portions"]=int(remains["portions"])-1
		if int(remains["portions"])==0:
			var body: Node3D=remains["body"]
			body.queue_free()
		a["sated_until"]=elapsed+MEAL
		stop(a,"sated")
		return true
	for population: Node in populations:
		if population.consume_carcass(corpse):
			a["sated_until"]=elapsed+MEAL
			stop(a,"sated")
			return true
	return false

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
			if not world.can_travel(cell,q) or not world.dry(q) or actor_cell_taken(q,body): continue
			var distance: float=float(q.distance_squared_to(goal))
			if distance<best: best=distance; alternate=q
		a["requested"]=Vector2i(999,999)
		route.clear()
		if alternate==cell: a["route"]=route; return
		route.append(Vector2(alternate)); next=alternate
	if not world.can_travel(cell,next) or not world.dry(next):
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
	if decision_timer<=0.0:
		decision_timer=DECISION
		var live := prey()
		var pack_targets: Dictionary={}
		for id: String in hunters:
			plan(id,live,pack_targets,player_at,player_health)
		for id: String in hunters:
			var a: Dictionary=hunters[id]
			if float(a["health"])<=0.0 or elapsed<float(a["ready_at"]): continue
			var at: Vector3=a["body"].position
			var target: String=a["target"]
			if a["mode"]=="eat":
				if eat(id,target): a["ready_at"]=elapsed+1.0
			elif a["mode"]=="strike" and live.has(target):
				var victim: Dictionary=live[target]
				if at.distance_to(victim["body"].position)<=REACH and victim["population"].hurt(target,float(a["damage"]),at).get("ok",false):
					a["ready_at"]=elapsed+1.0; noise(at)
			elif a["mode"]=="contest":
				if target=="player" and at.distance_to(player_at)<=REACH:
					damage+=float(a["damage"]); a["ready_at"]=elapsed+1.0; noise(at)
				elif hunters.has(target) and at.distance_to(hunters[target]["body"].position)<=REACH and hurt(target,float(a["damage"]),at):
					a["ready_at"]=elapsed+1.0
	for id: String in hunters:
		var a: Dictionary=hunters[id]
		if float(a["health"])>0.0: move_agent(id,a,dt)
	return damage
