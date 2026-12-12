extends RefCounted
const C = preload("res://voxel3d/mob_config.gd")
## C05 only. A single retained prey ID, one nearby adult, and a pressure timer.
## No search tree, flock simulation, physics queries or navigation requests.
const GUARD_RADIUS = C.GUARD_RADIUS
const SIGHT = C.HUNT_SIGHT
const PRESSURE_TIME = C.PRESSURE_TIME
const RECOVERY = C.RECOVERY

# A healthy adult deer is a faster animal, not a profitable long chase.
# Close ambushes remain possible and injured adults remain vulnerable.
static func healthy_deer(victim: Dictionary) -> bool:
	var body: Node3D=victim["body"]
	return str(body.get_meta("species_id",""))=="core:woodland_deer" and victim["age"]=="adult" and float(victim.get("health",C.DEER_HEALTH))>=C.DEER_HEALTH*0.75

static func eligible(id: String,victim: Dictionary,at: Vector3,live: Dictionary,avoided: String,locked: bool) -> bool:
	var body: Node3D=victim["body"]
	var distance := at.distance_squared_to(body.position)
	if distance>SIGHT*SIGHT: return false
	if id==avoided and (victim["age"]!="juvenile" or not guard(id,live).is_empty()): return false
	if healthy_deer(victim) and distance>pow(4.5 if locked else 2.8,2): return false
	# A strong armored adult is not a substitute for an isolated calf.
	if str(body.get_meta("species_id",""))=="core:kabuk_sirti" and victim["age"]!="juvenile" and float(victim.get("health",C.KABUK_HEALTH))>C.KABUK_HEALTH*0.45: return false
	return true

static func select(at: Vector3,live: Dictionary,locked: String,avoided: String="") -> String:
	if live.has(locked) and eligible(locked,live[locked],at,live,avoided,true): return locked
	var best := -INF; var result := ""
	for id: String in live:
		var victim: Dictionary=live[id]; var body: Node3D=victim["body"]
		if not eligible(id,victim,at,live,avoided,false): continue
		var d := at.distance_squared_to(body.position)
		var score := float(victim["vulnerability"])+(0.9 if victim["age"]=="juvenile" else (0.45 if victim["age"]=="old" else 0.0))-d/(SIGHT*SIGHT)*0.5
		var defender := guard(id,live)
		if not defender.is_empty() and armored_adult(live[defender]): score-=1.35
		if healthy_deer(victim): score-=0.8
		if str(body.get_meta("species_id",""))=="core:kabuk_sirti" and victim["age"]!="juvenile": score-=1.1
		if score>best or (is_equal_approx(score,best) and id<result): best=score; result=id
	return result

static func guard(target: String,live: Dictionary) -> String:
	return C.nearby_guard(target,live)

static func armored_adult(victim: Dictionary) -> bool:
	var body: Node3D=victim["body"]
	return victim["age"]=="adult" and str(body.get_meta("species_id",""))=="core:kabuk_sirti"

static func close_armored(at: Vector3,live: Dictionary) -> String:
	var best := C.C05_ARMOR_STANDOFF*C.C05_ARMOR_STANDOFF
	var result := ""
	for id: String in live:
		var victim: Dictionary=live[id]
		if not armored_adult(victim): continue
		var body: Node3D=victim["body"]
		var gap := at.distance_squared_to(body.position)
		if gap<best: best=gap; result=id
	return result

static func flank(at: Vector3,adult: Vector3,young: Vector3,side: float,armored: bool=false) -> Vector3:
	var axis := adult-young; axis.y=0.0
	if axis.length_squared()<0.01: axis=at-adult; axis.y=0.0
	if axis.length_squared()<0.01: axis=Vector3.RIGHT
	axis=axis.normalized()
	return adult+axis*(C.C05_ARMOR_STANDOFF+0.5 if armored else 1.6)+Vector3(-axis.z,0,axis.x)*side*1.15
