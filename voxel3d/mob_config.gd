extends RefCounted
## Single mobile tuning source. Metres, seconds, HP; animation geometry is separate.
const DECISIONS_PER_TICK := 4
const PATH_REQUESTS_PER_TICK := 1
const MAX_MOB_NAV_WORKERS := 2
const EDGE_CACHE_LIMIT := 2048
const FLAT_CACHE_LIMIT := 1024
const POSES_PER_FRAME := 16
const NEAR_DISTANCE := 24.0
const MID_DISTANCE := 30.0
const HIDE_DISTANCE := 38.0
const SHOW_DISTANCE := 35.0
const MID_POSE_INTERVAL := 0.05
const FAR_POSE_INTERVAL := 0.125
const MID_DECISION_INTERVAL := 0.70
const FAR_DECISION_INTERVAL := 1.40
const SPATIAL_METRES := 8.0
const OBJECT_BUCKET_CELLS := 4
const MAX_POSE_DT := 0.25
const HERB_DECISION := 0.20
const HERD_SENSE := 0.35
const HUNT_DECISION := 0.35
const ACTIVE_STATES := ["flee","retreat","defend","hit","chase","intercept","strike","contest","drive","aim","stalk","eat","scavenge","withdraw","investigate","windup"]
const DIRECTIONS := [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]
# Shared hunter policy.
const HUNT_SMELL := 12.0
const HUNT_HEARING := 18.0
const HUNT_SIGHT := 10.0
const HUNT_REACH := 1.8
const HUNT_MEAL := 30.0
const GUARD_RADIUS := 4.0
const PRESSURE_TIME := 6.0
const RECOVERY := 3.0
const NOISE_CAP := 16
const NOISE_LIFETIME := 6.0
# C05.
const C05_HEALTH := 85.0
const C05_DAMAGE := 22.0
const C05_RUN := 2.2
const C05_TROT := 1.25
const C05_STALK := 0.58
const C05_WALK := 0.85
const C05_TURN := 1.5
const C05_ACCEL := 2.4
const C05_BITE_IMPACT := 0.43
const C05_BITE_DURATION := 1.2
const C05_FEED_IMPACT := 1.1
const C05_FEED_DURATION := 2.8
# Kabuk Sirti.
const KABUK_HEALTH := 120.0
const KABUK_PLATE_HEALTH := 24.0
const KABUK_SPEEDS := {"walk":0.45,"trot":0.8,"charge":1.25}
const KABUK_TURN := 1.0
const KABUK_ACCEL := 1.4
const KABUK_BRAKE := 1.8
const KABUK_SEGMENT := 3
const KABUK_COUNT := 5
const KABUK_AGES := ["adult","juvenile","old","adult","adult"]
const KABUK_AGE_HEALTH := {"juvenile":0.60,"adult":1.0,"old":0.75}
const KABUK_ALERT := 5.5
const KABUK_PANIC := 3.0
const KABUK_MEMORY := 8.0
const KABUK_HERD_DISTANCE := 5.0
const KABUK_DEFENSE := 1.65
const KABUK_DEFENSE_DAMAGE := 12.0
# Woodland deer.
const DEER_HEALTH := 45.0
const DEER_WALK := 0.30
const DEER_TROT := 0.62
const DEER_RUN := 1.15
const DEER_ALERT := 6.5
const DEER_PANIC := 3.25
const DEER_SAFE := 11.5
const DEER_MEMORY := 7.0
const DEER_HOME := 27.5
const DEER_HERD_DISTANCE := 5.5
const DEER_HUNGER := 0.0015
const DEER_THIRST := 0.0022
const DEER_COUNT := 2
# Existing non-biological enemy.
const ENEMY_HEALTH := 30
const ENEMY_SPEED := 2.0
const ENEMY_DAMAGE := 8
const ENEMY_ALERT := 7.0
const ENEMY_ATTACK := 1.8
const ENEMY_HIT_REACH := 2.2
const ENEMY_WINDUP := 0.6
const ENEMY_RECOVER := 1.2
const ENEMY_REPATH := 0.25

# ECS-Lite mobile simulation budgets. Time limits are soft (one atomic job
# can finish over budget); hard operation counts remain the safety ceiling.
const AI_BUDGET_USEC := 750
const POSE_BUDGET_USEC := 1800
const MIN_AI_QUOTA := 2
const MIN_POSE_QUOTA := 4
const FRAME_PRESSURE := 0.022
const FRAME_RECOVERY := 0.0175
const ADAPT_INTERVAL := 0.5
const COARSE_ENTER := 42.0
const COARSE_EXIT := 39.0
const COARSE_STEP := 0.20
const INTERACTION_RADIUS := 15.0
const PRIORITY_RADIUS := 10.0
const FRUSTUM_MARGIN := 3.0
const PRIORITY_STATES := ["alert","flee","retreat","defend","hit","chase","intercept","strike","contest","drive","aim","stalk","eat","scavenge","withdraw","investigate","windup"]

# Stable species catalog. Only confirmed current gameplay tuning; no invented
# lifespan, breeding, biome or population-growth data. Initial slots are not
# ecological carrying capacities. Preserve existing V3/V4 save IDs.
const SPECIES := {
	"core:woodland_deer": {"key":"woodland_deer","region":"surface","initial_slots":DEER_COUNT,"slot_limit":DEER_COUNT*2,"group_size":DEER_COUNT,"corpse_portions":2,"profile":"herbivore","category":"prey","health":DEER_HEALTH,"policy":"core:herd_herbivore"},
	"core:kabuk_sirti": {"key":"kabuk_sirti","region":"surface","initial_slots":KABUK_COUNT,"slot_limit":KABUK_COUNT*2,"group_size":KABUK_COUNT,"corpse_portions":3,"profile":"herbivore","category":"prey","health":KABUK_HEALTH,"policy":"core:defensive_herbivore"},
	"core:iz_avcisi": {"key":"iz_avcisi","region":"surface","initial_slots":1,"slot_limit":2,"corpse_portions":2,"profile":"hunter","category":"hunter","health":C05_HEALTH},
	"core:legacy_enemy": {"key":"enemy","region":"","initial_slots":1,"corpse_portions":0,"profile":"enemy","category":"enemy","health":ENEMY_HEALTH}
}

static func initial_id(species: String,slot: int,region: String="surface") -> String:
	var entry: Dictionary=SPECIES.get(species,{})
	if entry.is_empty() or slot<0 or slot>=int(entry["initial_slots"]): return ""
	return instance_id(species,slot,region)

static func instance_id(species: String,slot: int,region: String="surface") -> String:
	var entry: Dictionary=SPECIES.get(species,{})
	if entry.is_empty() or slot<0 or slot>=int(entry.get("slot_limit",entry["initial_slots"])): return ""
	if region not in ["surface","cave"]: return ""
	if species=="core:legacy_enemy": return region+":enemy"
	if entry["region"]!=region: return ""
	return "%s:%s:%d"%[region,entry["key"],slot]

static func instance_species(id: String,region: String) -> String:
	var parts := id.split(":")
	if parts.size()==2 and id==initial_id("core:legacy_enemy",0,region): return "core:legacy_enemy"
	if parts.size()!=3 or parts[0]!=region or not parts[2].is_valid_int(): return ""
	var species := "core:"+parts[1]
	var canonical := instance_id(species,int(parts[2]),region)
	return species if not canonical.is_empty() and canonical==id else ""

static func corpse_limit(id: String,region: String) -> int:
	var species := instance_species(id,region)
	if species.is_empty(): return 0
	return int(SPECIES[species]["corpse_portions"])

static func initial_corpse_capacity(region: String) -> int:
	var count := 0
	for entry: Dictionary in SPECIES.values():
		if entry["region"]==region and int(entry["corpse_portions"])>0:
			count+=int(entry["initial_slots"])
	return count

# Optional regional configuration, not a second live population authority.
# Old V3/V4 saves have no map and retain the original starting population.
static func configured_slots(species: String,counts: Dictionary) -> int:
	var entry: Dictionary=SPECIES.get(species,{})
	return int(counts.get(species,entry.get("initial_slots",0)))

static func valid_counts(value: Variant,region: String) -> bool:
	if not value is Dictionary: return false
	for key: Variant in value:
		if not key is String or not SPECIES.has(key): return false
		var entry: Dictionary=SPECIES[key]
		if entry["region"]!=region or not entry.has("slot_limit"): return false
		var amount: Variant=value[key]
		if not (amount is int or amount is float) or not is_finite(float(amount)): return false
		if float(amount)<float(entry["initial_slots"]) or float(amount)>float(entry["slot_limit"]) or floorf(float(amount))!=float(amount): return false
		if int(amount)%int(entry.get("group_size",1))!=0: return false
	return true

static func configured_corpse_limit(id: String,region: String,counts: Dictionary) -> int:
	var species := instance_species(id,region)
	if species.is_empty() or species=="core:legacy_enemy": return 0
	if int(id.get_slice(":",2))>=configured_slots(species,counts): return 0
	return corpse_limit(id,region)

static func configured_corpse_capacity(region: String,counts: Dictionary) -> int:
	var total := 0
	for species: String in SPECIES:
		var entry: Dictionary=SPECIES[species]
		if entry["region"]==region and int(entry["corpse_portions"])>0:
			total+=configured_slots(species,counts)
	return total

static func group_id(species: String,slot: int,region: String="surface") -> String:
	var entry: Dictionary=SPECIES.get(species,{})
	if entry.is_empty() or entry["region"]!=region or not entry.has("group_size") or slot<0: return ""
	if slot*int(entry["group_size"])>=int(entry["slot_limit"]): return ""
	return "%s:%s:herd:%d"%[region,entry["key"],slot]

static func group_member_id(species: String,group: int,member: int,region: String="surface") -> String:
	var key := group_id(species,group,region)
	if key.is_empty(): return ""
	var size := int(SPECIES[species]["group_size"])
	if member<0 or member>=size: return ""
	return instance_id(species,group*size+member,region)

static func instance_group(id: String,region: String="surface") -> String:
	var species := instance_species(id,region)
	if species.is_empty() or not SPECIES[species].has("group_size"): return ""
	return group_id(species,floori(float(int(id.get_slice(":",2)))/float(SPECIES[species]["group_size"])),region)

static func configured_groups(species: String,counts: Dictionary) -> int:
	var entry: Dictionary=SPECIES.get(species,{})
	if not entry.has("group_size"): return 0
	return floori(float(configured_slots(species,counts))/float(entry["group_size"]))
