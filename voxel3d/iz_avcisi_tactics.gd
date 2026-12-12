extends RefCounted
const C = preload("res://voxel3d/mob_config.gd")
## C05 only. A single retained prey ID, one nearby adult, and a pressure timer.
## No search tree, flock simulation, physics queries or navigation requests.
const GUARD_RADIUS = C.GUARD_RADIUS
const SIGHT = C.HUNT_SIGHT
const PRESSURE_TIME = C.PRESSURE_TIME
const RECOVERY = C.RECOVERY

static func select(at: Vector3,live: Dictionary,locked: String) -> String:
	if live.has(locked) and at.distance_squared_to(live[locked]["body"].position)<=SIGHT*SIGHT: return locked
	var best := -INF; var result := ""
	for id: String in live:
		var victim: Dictionary=live[id]; var body: Node3D=victim["body"]
		var d := at.distance_squared_to(body.position)
		if d>SIGHT*SIGHT: continue
		var score := float(victim["vulnerability"])+(0.9 if victim["age"]=="juvenile" else 0.0)-d/(SIGHT*SIGHT)*0.5
		if score>best or (is_equal_approx(score,best) and id<result): best=score; result=id
	return result

static func guard(target: String,live: Dictionary) -> String:
	if not live.has(target) or live[target]["age"]!="juvenile": return ""
	var victim: Dictionary=live[target]; var body: Node3D=victim["body"]
	if String(victim["herd"]).is_empty(): return ""
	var best := GUARD_RADIUS*GUARD_RADIUS; var result := ""
	for id: String in live:
		var other: Dictionary=live[id]
		if id==target or other["age"]!="adult" or other["herd"]!=victim["herd"]: continue
		var adult: Node3D=other["body"]; var d := body.position.distance_squared_to(adult.position)
		if d<best or (is_equal_approx(d,best) and not result.is_empty() and id<result): best=d; result=id
	return result

static func flank(at: Vector3,adult: Vector3,young: Vector3,side: float) -> Vector3:
	var axis := adult-young; axis.y=0.0
	if axis.length_squared()<0.01: axis=at-adult; axis.y=0.0
	if axis.length_squared()<0.01: axis=Vector3.RIGHT
	axis=axis.normalized()
	return adult+axis*1.6+Vector3(-axis.z,0,axis.x)*side*1.15
