extends RefCounted
const C = preload("res://voxel3d/mob_config.gd")
## C05 only. A single retained prey ID, one nearby adult, and a pressure timer.
## No search tree, flock simulation, physics queries or navigation requests.
const GUARD_RADIUS = C.GUARD_RADIUS
const SIGHT = C.HUNT_SIGHT
const PRESSURE_TIME = C.PRESSURE_TIME
const RECOVERY = C.RECOVERY

static func select(at: Vector3,live: Dictionary,locked: String,avoided: String="") -> String:
	if live.has(locked) and at.distance_squared_to(live[locked]["body"].position)<=SIGHT*SIGHT: return locked
	var best := -INF; var result := ""
	for id: String in live:
		var victim: Dictionary=live[id]; var body: Node3D=victim["body"]
		if id==avoided and not guard(id,live).is_empty(): continue
		var d := at.distance_squared_to(body.position)
		if d>SIGHT*SIGHT: continue
		var score := float(victim["vulnerability"])+(0.9 if victim["age"]=="juvenile" else 0.0)-d/(SIGHT*SIGHT)*0.5
		# Do not substitute an uninjured armored adult for a failed calf.
		if is_instance_valid(victim.get("population")) and victim["population"].has_method("mob_species") and victim["population"].mob_species()=="core:kabuk_sirti" and victim["age"]!="juvenile":
			score-=1.1
			if float(victim.get("health",C.KABUK_HEALTH))>C.KABUK_HEALTH*0.45: continue
		if score>best or (is_equal_approx(score,best) and id<result): best=score; result=id
	return result

static func guard(target: String,live: Dictionary) -> String:
	return C.nearby_guard(target,live)

static func flank(at: Vector3,adult: Vector3,young: Vector3,side: float) -> Vector3:
	var axis := adult-young; axis.y=0.0
	if axis.length_squared()<0.01: axis=at-adult; axis.y=0.0
	if axis.length_squared()<0.01: axis=Vector3.RIGHT
	axis=axis.normalized()
	return adult+axis*1.6+Vector3(-axis.z,0,axis.x)*side*1.15
