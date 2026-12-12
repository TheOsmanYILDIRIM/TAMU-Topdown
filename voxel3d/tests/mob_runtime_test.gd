extends SceneTree
const R = preload("res://voxel3d/mob_runtime.gd")
const C = preload("res://voxel3d/mob_config.gd")
const Step = preload("res://voxel3d/mob_step.gd")
const World = preload("res://voxel3d/world.gd")
const DeerProvider = preload("res://voxel3d/woodland_deer_population.gd")
const KabukProvider = preload("res://voxel3d/kabuk_sirti_population.gd")
const Hunting = preload("res://voxel3d/hunting.gd")
const DT := 1.0/60.0
var failures := 0
class FixtureWorld extends Node:
	var objects: Dictionary={}
	var object_revision := 0
	var nav_revision := 0
	var travel_calls := 0
	var flat_calls := 0
	var allowed := true
	var player_cell := Vector2i(99,99)
	var reserved: Dictionary={}
	var mob_step_reservations: Dictionary={}
	var heights: Dictionary={}
	var blocked: Dictionary={}
	var wet: Dictionary={}
	var requests := 0
	var cancelled := 0
	var response: Dictionary={}
	func request_path(_channel: String,_from: Vector2i,_targets: Array[Vector2i]) -> int:
		requests+=1
		return requests
	func take_path(_channel: String,_token: int) -> Dictionary:
		var result := response
		response={}
		return result
	func cancel_path(_channel: String) -> void:
		cancelled+=1
	func inside(p: Vector2i) -> bool:
		return absi(p.x)<20 and absi(p.y)<20
	func passable(p: Vector2i) -> bool:
		return inside(p) and not blocked.has(p)
	func dry(p: Vector2i) -> bool:
		return not wet.has(p)
	func height_at(p: Vector2i) -> int:
		return int(heights.get(p,0))
	func center(p: Vector2i) -> Vector3:
		return Vector3((float(p.x)+0.5)*C.S.NAV_M,float(height_at(p))*C.S.VOXEL_M,(float(p.y)+0.5)*C.S.NAV_M)
	func can_travel(_a: Vector2i,_b: Vector2i) -> bool:
		travel_calls+=1
		return allowed
	func flat_patch(_p: Vector2i) -> bool:
		flat_calls+=1
		return allowed
# Actual provider/renderer integration on deterministic World geometry.
# Inherits real World center/cell/surface/motion/edit/placement behavior.
class StepWorld extends World:
	var riser_cell := 2
	func voxel_height(p: Vector2i) -> int:
		return 9 if C.S.nav_from_voxel(p).x>=riser_cell else 8
	func wet_voxel(_p: Vector2i) -> bool:
		return false
	func lava_voxel(_p: Vector2i) -> bool:
		return false
	func can_travel(p: Vector2i,q: Vector2i) -> bool:
		return inside(p) and inside(q) and not occupied.has(q) and maxi(absi(p.x-q.x),absi(p.y-q.y))==1 and absi(height_at(p)-height_at(q))<=1

func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func actor(at: Vector3,cell: Vector2i) -> Dictionary:
	var body := Node3D.new(); root.add_child(body); body.position=at; body.set_meta("cell",cell)
	return {"body":body,"health":100.0,"cell":cell,"target":cell,"state":"idle","route":[]}
func exercise_provider(species: String) -> void:
	var w := StepWorld.new(); root.add_child(w)
	w.objects_root=Node3D.new(); w.add_child(w.objects_root)
	w.player_cell=Vector2i(-9,0)
	var coordinator := R.new()
	var mp := C.movement_profile(species)
	var lead := int(mp["step_lead"])
	w.riser_cell=lead
	var start := Vector2i.ZERO; var end := Vector2i(lead*2-1,0)
	var id := C.initial_id(species,0)
	var provider: Variant
	var a: Dictionary={}
	if species=="core:iz_avcisi":
		provider=Hunting.new(); w.add_child(provider)
		provider.world=w; provider.runtime=coordinator
		check(provider.spawn_c05({},Vector2i(-10,0),0,{"cell":[0,0],"health":C.C05_HEALTH,"satiety":0.0}),"live hunter spawned on deterministic world")
		if not provider.hunters.has(id): w.free(); return
		a=provider.hunters[id]
		coordinator.register_source(provider.hunters,"hunter","hunter")
	else:
		provider=DeerProvider.new() if species=="core:woodland_deer" else KabukProvider.new()
		w.add_child(provider); provider.world=w; provider.runtime=coordinator; provider.removed={}
		provider.spawn(id,start)
		check(provider.animals.has(id),"actual provider spawned "+species)
		if not provider.animals.has(id): w.free(); return
		a=provider.animals[id]
		coordinator.register_source(provider.animals,"herbivore","prey")
	var body: Node3D=a["body"]
	for descending: bool in [false,true]:
		var target := start if descending else end
		var direction := Vector2i.LEFT if descending else Vector2i.RIGHT
		var yaw := -PI*0.5 if descending else PI*0.5
		a["visual"].heading=yaw
		if a.has("yaw"): a["yaw"]=yaw; a["previous_yaw"]=yaw
		var focus := w.center(a["cell"]-direction*4)
		w.player_cell=w.cell_at(focus)
		coordinator.begin_step(0.0,body.position)
		if species=="core:iz_avcisi":
			a["goal"]=target; a["mode"]="chase"; a["edge"]=a["cell"]
			a["next_edge_at"]=0.0
			check(provider.c05_choose_edge(a)==target,"actual hunter planner selects ledge "+str(descending))
		elif species=="core:woodland_deer":
			provider.change(a,"flee","run")
			a["target"]=provider.choose_neighbor(id,a,"flee",focus)
			check(a["target"]==target,"actual deer planner selects ledge "+str(descending))
		else:
			provider.change(a,"retreat","charge")
			provider.alarm_time=7.0; provider.threats={"player":focus}
			var chosen: Vector2i=provider.choose_neighbor(id,a,focus,"retreat")
			# Farther than 8 m is already safe; use a nearby rear threat for
			# the actual defensive planning policy.
			if chosen!=target:
				focus=w.center(a["cell"]-direction*3); w.player_cell=w.cell_at(focus)
				provider.threats={"player":focus}
				chosen=provider.choose_neighbor(id,a,focus,"retreat")
			check(chosen==target,"actual armored planner selects ledge "+str(descending))
			provider.plan_segment(id,a,chosen,focus)
		var drew := false; var checked_edit := false
		for frame: int in range(500):
			coordinator.begin_step(DT,body.position); coordinator.granted.clear()
			if species=="core:iz_avcisi": provider.c05_move(a,DT)
			elif species=="core:woodland_deer": provider.tick(DT,focus)
			else: provider.tick(DT,focus)
			if a.has("terrain_motion") and not checked_edit:
				var reserved_cell: Vector2i=a["terrain_motion"]["span"]["route"][lead]
				check(not w.edit(reserved_cell,1) and not w.placement_ok(reserved_cell,"campfire"),"real world rejects editing/building reserved riser "+species)
				checked_edit=true
			if frame%3==0:
				coordinator.begin_render(DT*3,body.position)
				if species=="core:iz_avcisi": provider.render_c05_instance(id,a,DT*3,1.0)
				else: provider.render(DT*3,1.0,false)
				drew=drew or bool(a.get("terrain_drawn",false))
			if a["cell"]==target and not a.has("terrain_motion"): break
		check(checked_edit and drew and a["cell"]==target and body.position.is_equal_approx(w.center(target)) and w.mob_step_reservations.is_empty(),"actual provider movement, renderer and exact landing "+species+" down="+str(descending))
	w.free()

func exercise_flight_and_defense() -> void:
	var w := StepWorld.new(); root.add_child(w); w.riser_cell=100
	w.objects_root=Node3D.new(); w.add_child(w.objects_root)
	w.player_cell=Vector2i(-35,0)
	var deer := DeerProvider.new(); w.add_child(deer); deer.world=w; deer.removed={}
	var id := C.initial_id("core:woodland_deer",0)
	var second := C.initial_id("core:woodland_deer",1)
	deer.spawn(id,Vector2i.ZERO); deer.spawn(second,Vector2i(0,2))
	var a: Dictionary=deer.animals[id]; var b: Dictionary=deer.animals[second]
	var danger := w.center(Vector2i(-5,0))
	var observer := R.new()
	observer.records["stalking_cat"]={"c05":true,"mode":"stalk"}
	deer.runtime=observer
	var far_player := w.center(Vector2i(-35,0))
	check(deer.nearest_danger(a["body"],far_player,{"stalking_cat":danger})==far_player,"distant stalking is not detected as a charge")
	var close_stalk: Vector3=a["body"].position+Vector3(0,0,2.0)
	check(deer.nearest_danger(a["body"],far_player,{"stalking_cat":close_stalk})==close_stalk,"close stalking still triggers flight")
	observer.records["stalking_cat"]["mode"]="chase"
	check(deer.nearest_danger(a["body"],far_player,{"stalking_cat":danger})==danger,"normal chase remains visible at ordinary alert distance")
	deer.runtime=null
	deer.decide(id,a,danger)
	check(a["state"]=="flee" and a["clip"]=="run","adult deer flees before bite range")
	deer.decide(second,b,w.center(Vector2i(-35,0)))
	check(b["state"]=="flee","neighbor follows herd alarm even without own close sight")
	var start: Vector3=a["body"].position
	var peak := 0.0
	for frame: int in range(120):
		deer.tick(DT,w.center(Vector2i(-35,0)),{"hunter":danger})
		peak=maxf(peak,float(a["speed"]))
	check(peak>C.C05_RUN and a["body"].position.distance_to(danger)>start.distance_to(danger)+1.0,"real provider adult escape gains distance at faster than hunter speed")
	deer.queue_free()
	var armor := KabukProvider.new(); w.add_child(armor); armor.world=w; armor.removed={}
	var armored_id := C.initial_id("core:kabuk_sirti",0)
	armor.spawn(armored_id,Vector2i(15,0))
	var adult: Dictionary=armor.animals[armored_id]
	var pos: Vector3=adult["body"].position
	var threat := pos+Vector3(0,0,1.75)
	adult["yaw"]=0.0
	var impacts: Array[float]=[]
	for frame: int in range(120):
		armor.tick(DT,w.center(Vector2i(-35,0)),{"hunter":threat},func(_id: String,damage: float,_at: Vector3) -> bool: impacts.append(damage); return true)
	check(adult["state"]=="defend" and impacts.size()==1 and is_equal_approx(impacts[0],C.KABUK_DEFENSE_DAMAGE),"actual armored adult counters a close predator with telegraphed damage")
	w.free()

func run() -> void:
	check(C.deer_escape_speed("adult",1.0)>C.C05_RUN and C.deer_escape_speed("adult",0.0)>C.C05_RUN and C.deer_escape_speed("juvenile",1.0)<C.C05_RUN and C.deer_escape_speed("old",1.0)<C.C05_RUN,"healthy and tired adult deer outrun predator; calf and elder remain vulnerable")
	check(C.KABUK_DEFENSE>C.HUNT_REACH,"armored adult can counter a predator within bite range")
	exercise_flight_and_defense()
	# Ecology rules share the existing records and real elapsed seconds.
	var needs := {"hunger":0.6,"thirst":0.7,"energy":0.5,"state":"drink"}
	check(C.grazer_need(needs)=="water","thirst priority")
	C.advance_grazer_needs(needs,5.0,C.DEER_HUNGER,C.DEER_THIRST)
	check(float(needs["thirst"])<0.12 and C.grazer_need(needs)=="food","drinking resolves thirst before grazing")
	needs["state"]="graze"
	C.advance_grazer_needs(needs,10.0,C.DEER_HUNGER,C.DEER_THIRST)
	check(float(needs["hunger"])<0.01 and C.grazer_need(needs)=="wander","grazing satisfies hunger")
	check(C.herd_routine(0.0)=="food" and C.herd_routine(25.0)=="wander" and C.herd_routine(40.0)=="water" and C.herd_routine(55.0)=="rest" and C.herd_routine(36000.0)=="food","bounded shared herd routine across long time")
	var young_body := Node3D.new(); var adult_body := Node3D.new()
	root.add_child(young_body); root.add_child(adult_body)
	adult_body.position=Vector3(1,0,0)
	var prey_fixture := {"young":{"body":young_body,"age":"juvenile","health":30.0,"herd":"herd_a","vulnerability":1.0},"adult":{"body":adult_body,"age":"adult","health":100.0,"herd":"herd_a","vulnerability":0.0}}
	var policy_hunter := Hunting.new()
	check(C.nearby_guard("young",prey_fixture)=="adult" and policy_hunter.choose_prey(Vector3.ZERO,prey_fixture)=="adult","all hunters respect live juvenile guards")
	prey_fixture["adult"]["herd"]="other"
	check(C.nearby_guard("young",prey_fixture).is_empty(),"unrelated adult does not guard")
	prey_fixture["adult"]["herd"]="herd_a"; prey_fixture["adult"]["health"]=0.0
	check(C.nearby_guard("young",prey_fixture).is_empty(),"dead adult cannot guard")
	prey_fixture["adult"]["health"]=100.0; adult_body.position=Vector3(8,0,0)
	check(policy_hunter.choose_prey(Vector3.ZERO,prey_fixture)=="young","isolated calf becomes selectable")
	policy_hunter.free(); young_body.free(); adult_body.free()
	var remains := {"dead":{"cell":[0,0],"portions":2}}
	check(C.take_corpse_portion(remains,"dead") and int(remains["dead"]["portions"])==1,"one meal consumes exactly one canonical portion")
	check(C.take_corpse_portion(remains,"dead") and remains.is_empty() and not C.take_corpse_portion(remains,"dead"),"exhausted corpse cannot be consumed twice")
	# Optional age record preserves legacy IDs and exact health validation.
	var life_entry: Dictionary=C.SPECIES["core:kabuk_sirti"]
	var life := {"days":0,"day":1}
	check(C.valid_life(life_entry,life) and C.life_stage(life_entry,0)=="juvenile","life record begins juvenile")
	var mature := C.life_advance(life_entry,life,11)
	check(C.life_stage(life_entry,int(mature["days"]))=="adult" and C.life_advance(life_entry,mature,11)==mature,"age follows game day once")
	check(C.life_stage(life_entry,int(C.life_advance(life_entry,mature,46)["days"]))=="old","elder stage uses same calendar")
	check(C.life_advance(life_entry,mature,1000000).is_empty(),"large day jump expires in one bounded calculation")
	var old_record := {"cell":[0,0],"home":[0,0],"health":90.0,"age":"old","plates":[],"life":{"days":45,"day":46}}
	old_record["plates"].resize(14); old_record["plates"].fill(24.0)
	check(C.valid_live_record("surface:kabuk_sirti:1",old_record,"surface",{}),"juvenile slot may mature and age without changing identity")
	var bad_life := old_record.duplicate(true); bad_life["life"]["days"]=60
	check(not C.valid_live_record("surface:kabuk_sirti:1",bad_life,"surface",{}),"expired live record rejected")
	# Deterministic new birth IDs, never reusing original slots, and bounded
	# combined live/corpse capacity (corpses consume capacity until eaten).
	var deer_life: Dictionary=C.SPECIES["core:woodland_deer"]
	var age_a := C.life_initial_days(deer_life,"adult","surface:woodland_deer:0")
	var age_b := C.life_initial_days(deer_life,"adult","surface:woodland_deer:1")
	check(age_a!=age_b and C.life_stage(deer_life,age_a)=="adult" and C.life_stage(deer_life,age_b)=="adult","initial deer ages staggered within approved adult stage")
	var predator_child := C.birth_id("core:iz_avcisi",0,7)
	var predator_record := C.newborn_record("core:iz_avcisi",Vector2i.ZERO,[],7)
	check(C.valid_live_record(predator_child,predator_record,"surface",{}) and C.birth_id("core:iz_avcisi",1,7).is_empty(),"hunter birth identity and juvenile record validate")
	predator_record["hunger"]=1.1
	check(not C.valid_live_record(predator_child,predator_record,"surface",{}),"invalid legacy hunger rejected")
	var migration := C.migration_id("core:iz_avcisi",0,4)
	var migration_record := C.newborn_record("core:iz_avcisi",Vector2i.ZERO,[],4,true)
	check(C.valid_live_record(migration,migration_record,"surface",{}) and not C.valid_live_record(C.birth_id("core:iz_avcisi",0,4),migration_record,"surface",{}),"adult migration has distinct persistent identity")
	check(C.regional_population("core:iz_avcisi",{},0).y==0 and C.regional_population("core:iz_avcisi",{},7).y==1 and C.regional_population("core:iz_avcisi",{"core:iz_avcisi":2},13).y==3,"predator target tracks regional prey")
	var newborn_id := C.birth_id("core:woodland_deer",0,3)
	var newborn := C.newborn_record("core:woodland_deer",Vector2i(2,3),[0,0],3)
	check(newborn_id=="surface:woodland_deer:b:0:3" and C.instance_group(newborn_id)=="surface:woodland_deer:herd:0" and C.valid_live_record(newborn_id,newborn,"surface",{}),"newborn stable ID and save schema")
	check(not C.valid_live_record(C.birth_id("core:woodland_deer",1,3),newborn,"surface",{}) and not C.valid_live_record(C.birth_id("core:woodland_deer",0,6),newborn,"surface",{}),"unconfigured herd and mismatched birth day rejected")
	var birth_actors := {"surface:woodland_deer:0":newborn,"surface:woodland_deer:1":newborn}
	birth_actors[newborn_id]=newborn
	birth_actors[C.birth_id("core:woodland_deer",0,9)]=C.newborn_record("core:woodland_deer",Vector2i(3,3),[0,0],9)
	var birth_corpse: Dictionary={}
	birth_corpse[C.birth_id("core:woodland_deer",0,6)]={"cell":[0,0],"portions":2}
	check(C.valid_population_records(birth_actors,{},"surface",{}) and not C.valid_population_records(birth_actors,birth_corpse,"surface",{}),"birth cap includes uneaten remains")
	# New land creature admission: both directions must exist on its actual
	# visual implementation. Legacy placeholder is the only existing exception.
	for species: String in C.SPECIES:
		if species=="core:legacy_enemy": continue
		var entry: Dictionary=C.SPECIES[species]
		var visual_path: String=entry.get("visual_script","")
		check(not visual_path.is_empty() and ResourceLoader.exists(visual_path),"terrain animation visual source "+species)
		if visual_path.is_empty() or not ResourceLoader.exists(visual_path): continue
		var script := load(visual_path) as Script
		var constants := script.get_script_constant_map()
		check(constants.get("TERRAIN_CLIPS",[])==["step_up","step_down"],"required ascent/descent contract "+species)
		var model: Variant=script.new()
		check(model.has_method("terrain_pose"),"distance-keyed terrain clip sampler "+species)
		root.add_child(model)
		model.free()
	check(C.initial_id("core:woodland_deer",1)=="surface:woodland_deer:1","stable deer ID")
	check(C.initial_id("core:kabuk_sirti",4)=="surface:kabuk_sirti:4","stable armored ID")
	check(C.initial_id("core:iz_avcisi",0)=="surface:iz_avcisi:0","stable hunter ID")
	check(C.initial_id("core:legacy_enemy",0,"cave")=="cave:enemy","stable legacy enemy ID")
	check(C.initial_id("core:woodland_deer",2).is_empty() and C.initial_id("core:woodland_deer",0,"cave").is_empty(),"initial slot and region bounds")
	check(C.instance_species("surface:kabuk_sirti:04","surface").is_empty() and C.instance_species("surface:kabuk_sirti:-1","surface").is_empty() and C.instance_species("surface:unknown:0","surface").is_empty(),"noncanonical and unknown IDs rejected")
	check(C.initial_corpse_capacity("surface")==8 and C.initial_corpse_capacity("cave")==0,"existing save capacity unchanged")
	check(C.corpse_limit("surface:kabuk_sirti:4","surface")==3 and C.corpse_limit("surface:woodland_deer:1","surface")==2 and C.corpse_limit("surface:iz_avcisi:0","surface")==2 and C.corpse_limit("surface:enemy","surface")==0,"catalog corpse limits match legacy save")
	var counts := {"core:iz_avcisi":2}
	check(C.valid_counts(counts,"surface") and C.configured_slots("core:iz_avcisi",{})==1,"optional hunter count keeps old default")
	check(not C.valid_counts(counts,"cave") and not C.valid_counts({"core:iz_avcisi":3},"surface") and not C.valid_counts({"core:iz_avcisi":1.5},"surface"),"regional slot configuration bounded and integral")
	check(C.initial_id("core:iz_avcisi",1).is_empty() and C.instance_id("core:iz_avcisi",1)=="surface:iz_avcisi:1","additional stable instance without changing old default")
	check(C.configured_corpse_capacity("surface",counts)==9 and C.configured_corpse_limit("surface:iz_avcisi:1","surface",counts)==2 and C.configured_corpse_limit("surface:iz_avcisi:1","surface",{})==0,"extra corpse only accepted for configured slot")
	check(C.group_id("core:kabuk_sirti",0)=="surface:kabuk_sirti:herd:0" and C.group_id("core:kabuk_sirti",1)!=C.group_id("core:kabuk_sirti",0),"stable independent group keys")
	check(C.valid_counts({"core:kabuk_sirti":10,"core:woodland_deer":4},"surface") and not C.valid_counts({"core:kabuk_sirti":6},"surface"),"only full configured herd slots")
	check(C.group_member_id("core:kabuk_sirti",1,0)=="surface:kabuk_sirti:5" and C.instance_group("surface:kabuk_sirti:6")=="surface:kabuk_sirti:herd:1","stable group and member mapping")
	check(C.group_member_id("core:woodland_deer",2,0).is_empty() and C.group_member_id("core:woodland_deer",1,2).is_empty(),"group and member bounds")
	check(C.configured_corpse_limit("surface:kabuk_sirti:5","surface",{})==0 and C.configured_corpse_limit("surface:kabuk_sirti:5","surface",{"core:kabuk_sirti":10})==3,"extra herd corpse requires configured group")
	var live_id := "surface:iz_avcisi:0"
	var live_record := C.capture_actor(live_id,{"cell":Vector2i(4,5),"health":63.0,"sated_until":12.0},"surface",Vector2i.ZERO,5.0)
	var live_state := {"version":1,"actors":{live_id:live_record}}
	check(C.valid_mob_state(live_state,"surface",{},{}),"versioned live mob save valid")
	check(live_record["cell"]==[4,5] and live_record["satiety"]==7.0,"safe cell and remaining satiety encoded")
	check(not C.valid_mob_state(live_state,"surface",{},{live_id:true}) and not C.valid_mob_state(live_state,"cave",{},{}),"dead or wrong-region live record rejected")
	var invalid_state: Dictionary=live_state.duplicate(true)
	invalid_state["actors"][live_id]["health"]=99.0
	check(not C.valid_mob_state(invalid_state,"surface",{},{}),"live health over species maximum rejected")
	invalid_state=live_state.duplicate(true); invalid_state["actors"][live_id]["cell"]=[4.5,5]
	check(not C.valid_mob_state(invalid_state,"surface",{},{}),"fractional saved cell rejected")
	check(C.prey_species("surface")==["core:woodland_deer","core:kabuk_sirti"] and C.prey_species("cave").is_empty(),"catalog drives region provider construction")
	check(C.hunter_species("surface")==["core:iz_avcisi"] and C.hunter_species("cave").is_empty(),"catalog drives hunter construction")
	check(C.configured_actor_capacity("surface",counts)==10 and C.configured_actor_capacity("cave",{})==1,"live capacity includes non-carcass actors")
	# Synthetic new species definition: independent plate count, age and HP.
	var fixture_definition := {"health":60.0,"save_profile":"armored","age_cycle":["adult","juvenile"],"age_health":{"adult":1.0,"juvenile":0.5},"plate_count":2,"plate_health":8.0}
	var fixture_record := {"cell":[2,3],"home":[0,1],"health":25.0,"age":"juvenile","plates":[3.0,8.0]}
	check(C.valid_profile_record(fixture_definition,1,fixture_record),"new species reuses catalog-driven save profile")
	fixture_record["plates"]=[3.0,9.0]
	check(not C.valid_profile_record(fixture_definition,1,fixture_record),"new species own armor bound enforced")
	var custom := R.new()
	var fixture_actors := {"test:species:0":actor(Vector3.ZERO,Vector2i.ZERO)}
	custom.register_source(fixture_actors,"herbivore","prey",true,Callable(),Callable(),Callable(),Callable(),"test:species")
	custom.begin_step(0.0,Vector3.ZERO)
	check(custom.population_count("test:species")==1 and custom.contains_id("test:species:0"),"new fixture provider joins existing scheduler without game code")
	fixture_actors["test:species:0"]["body"].queue_free()
	var registry := R.new()
	var members := {"surface:woodland_deer:0":actor(Vector3.ZERO,Vector2i.ZERO),"surface:woodland_deer:1":actor(Vector3.ONE,Vector2i.ONE)}
	registry.register_source(members,"herbivore","prey",true,Callable(),Callable(),Callable(),Callable(),"core:woodland_deer")
	registry.begin_step(0.0,Vector3.ZERO)
	check(registry.population_count("core:woodland_deer")==2,"shared population count")
	members["surface:woodland_deer:0"]["health"]=0.0
	check(registry.population_count("core:woodland_deer")==1 and registry.population_count("core:woodland_deer",false)==2,"population counts authoritative health without copy")
	for member: Dictionary in members.values(): member["body"].queue_free()
	var r := R.new(); var many: Dictionary={}
	for i: int in range(128):
		var cell := Vector2i(i%16,floori(float(i)/16.0))
		many[str(i)]=actor(Vector3(cell.x,0,cell.y),cell)
	r.register_source(many,"herbivore","prey")
	var seen := {}; var pose_seen := {}; var max_ai := 0; var max_pose := 0
	var start := Time.get_ticks_usec()
	for frame: int in range(180):
		r.begin_step(DT,Vector3.ZERO)
		for id: String in many:
			if r.take_decision(id): seen[id]=int(seen.get(id,0))+1
		max_ai=maxi(max_ai,r.decisions)
		r.begin_render(DT,Vector3.ZERO)
		for id: String in many:
			var body: Node3D=many[id]["body"]
			if r.pose_delta(id,DT,body.position)>0.0: pose_seen[id]=int(pose_seen.get(id,0))+1
		max_pose=maxi(max_pose,r.pose_updates)
		check_path_budget(r,frame)
	check(max_ai==C.DECISIONS_PER_TICK and max_pose==C.POSES_PER_FRAME,"128 actors respect shared decision and pose caps")
	check(seen.size()==128 and pose_seen.size()==128,"round robin no actor starved")
	var least := 100000
	for id: String in seen: least=mini(least,int(seen[id]))
	check(least>=4,"all crowded actors receive repeated decisions")
	print("MOB_STRESS_METRICS ",JSON.stringify({"actors":128,"sim_frames":180,"decision_peak":max_ai,"pose_peak":max_pose,"min_decisions_per_actor":least,"elapsed_usec":Time.get_ticks_usec()-start}))
	for a: Dictionary in many.values(): a["body"].queue_free()
	var lod := R.new(); var small: Dictionary={
		"near":actor(Vector3(2,0,0),Vector2i(2,0)),
		"mid":actor(Vector3(27,0,0),Vector2i(27,0)),
		"far":actor(Vector3(33,0,0),Vector2i(33,0)),
		"hidden":actor(Vector3(40,0,0),Vector2i(40,0))}
	lod.register_source(small,"herbivore","prey")
	var updates := {"near":0,"mid":0,"far":0,"hidden":0}; var choices := updates.duplicate()
	for frame: int in range(120):
		lod.begin_step(DT,Vector3.ZERO); lod.begin_render(DT,Vector3.ZERO)
		for id: String in small:
			var body: Node3D=small[id]["body"]
			if lod.take_decision(id): choices[id]+=1
			if lod.pose_delta(id,DT,body.position)>0.0: updates[id]+=1
	check(updates["near"]==120 and updates["mid"]>=35 and updates["mid"]<=42 and updates["far"]>=13 and updates["far"]<=17 and updates["hidden"]==0,"near 60 Hz / mid 20 Hz / far ~8 Hz / hidden no living pose")
	check(choices["near"]>choices["mid"] and choices["mid"]>choices["far"] and choices["hidden"]>0,"distant decisions slower, never suspend simulation")
	var h: Node3D=small["hidden"]["body"]; h.position.x=37.0
	lod.begin_step(DT,Vector3.ZERO); lod.begin_render(DT,Vector3.ZERO)
	check(not lod.drawn("hidden"),"visibility hysteresis avoids border flicker")
	h.position.x=34.0
	lod.begin_step(DT,Vector3.ZERO); lod.begin_render(DT,Vector3.ZERO)
	check(lod.drawn("hidden") and lod.consume_wake("hidden"),"wake resets stale visual anchors")
	check(not lod.consume_wake("hidden"),"wake consumed once")
	var window := R.new()
	window.windowed=true
	var fixed: Dictionary={
		"near":actor(Vector3(19,0,0),Vector2i(19,0)),
		"mid":actor(Vector3(25,0,0),Vector2i(25,0)),
		"far":actor(Vector3(41,0,0),Vector2i(41,0))}
	window.register_source(fixed,"herbivore","prey")
	window.begin_step(DT,Vector3.ZERO)
	window.begin_render(DT,Vector3.ZERO)
	check(window.simulation_band(Vector3(20,0,0))==0 and window.simulation_band(Vector3(20.1,0,0))==1 and window.simulation_band(Vector3(40.1,0,0))==2,"fixed 20/40 m simulation bands")
	check(window.take_decision("near") and not window.take_decision("far") and window.motion_delta("far",DT,true)==0.0 and not window.drawn("far"),"outside 40 m even urgent actors do not simulate or animate")
	check(not window.nearby_ids(Vector3(41,0,0),2.0,"prey").has("far"),"frozen actors excluded from active perception")
	window.begin_step(DT,Vector3(25,0,0))
	check(window.simulation_allowed("far") and window.motion_delta("far",DT)>0.0,"moving player wakes same actor without changing its ID")
	var second_window := R.new()
	second_window.windowed=true
	var secondary: Dictionary={"other":actor(Vector3.ZERO,Vector2i.ZERO)}
	second_window.register_source(secondary,"herbivore","prey")
	var shared := {"ai":1,"paths":1,"poses":1}
	window.shared_budget=shared; second_window.shared_budget=shared
	window.begin_step(DT,Vector3(25,0,0)); second_window.begin_step(DT,Vector3.ZERO)
	for id: String in fixed:
		if window.take_decision(id): break
	# Consume the budget on either coordinator, never both.
	second_window.take_decision("other")
	check(window.decisions+second_window.decisions<=1,"shared decisions across page coordinators")
	check(window.take_path() and not second_window.take_path(),"shared path quota across page coordinators")
	window.begin_render(DT,Vector3(25,0,0)); second_window.begin_render(DT,Vector3.ZERO)
	for id: String in fixed:
		if window.pose_delta(id,DT,fixed[id]["body"].position)>0.0: break
	second_window.pose_delta("other",DT,Vector3.ZERO)
	check(window.pose_updates+second_window.pose_updates<=1,"shared pose quota across page coordinators")
	for member: Dictionary in fixed.values(): member["body"].queue_free()
	secondary["other"]["body"].queue_free()
	check(lod.nearby_ids(Vector3.ZERO,8.0,"prey")==["near"],"spatial query exact local result")
	var terrain := FixtureWorld.new(); root.add_child(terrain)
	var terrain_runtime := R.new()
	var origin := Vector2i.ZERO; var east := Vector2i.RIGHT
	check(R.terrain_site(terrain,origin,"core:woodland_deer",terrain_runtime) and R.terrain_site(terrain,origin,"core:kabuk_sirti",terrain_runtime),"shared level terrain accepts both approved footprints")
	terrain.blocked[Vector2i(1,1)]=true; terrain.nav_revision+=1
	check(R.terrain_site(terrain,origin,"core:woodland_deer",terrain_runtime) and not R.terrain_site(terrain,origin,"core:kabuk_sirti",terrain_runtime),"wide footprint rejects narrow passage after revision")
	terrain.blocked.clear(); terrain.wet[east]=true; terrain.nav_revision+=1
	check(not R.terrain_edge(terrain,origin,east,"core:iz_avcisi",terrain_runtime),"dry-only edge rejects water")
	terrain.wet.clear(); terrain.heights[east]=1; terrain.nav_revision+=1
	check(not R.terrain_edge(terrain,origin,east,"core:woodland_deer",terrain_runtime),"unapproved 20cm step remains gated")
	terrain.heights.clear(); terrain.nav_revision+=1
	check(R.terrain_edge(terrain,origin,east,"core:woodland_deer",terrain_runtime),"terrain revision restores legal edge")
	var diagonal := Vector2i(1,1)
	terrain.wet[east]=true; terrain.nav_revision+=1
	check(not R.terrain_edge(terrain,origin,diagonal,"core:iz_avcisi",terrain_runtime),"HPA diagonal cannot cut a wet corner")
	terrain.wet.clear(); terrain.nav_revision+=1
	check(R.terrain_edge(terrain,origin,diagonal,"core:iz_avcisi",terrain_runtime),"legal dry diagonal restored")
	terrain.heights[east]=1; terrain.heights[Vector2i(2,0)]=1; terrain.nav_revision+=1
	var span := terrain_runtime.ledge_span(terrain,origin,east,"core:woodland_deer")
	check(not span.is_empty() and span.get("rise")==1 and span.get("start")==Vector2i.LEFT and span.get("end")==Vector2i(2,0),"single riser has safe level approach and exit")
	check(not terrain_runtime.ledge_span(terrain,east,origin,"core:woodland_deer").is_empty(),"single riser descending geometry")
	check(terrain_runtime.ledge_span(terrain,origin,diagonal,"core:woodland_deer").is_empty(),"diagonal riser refused")
	check(terrain_runtime.ledge_span(terrain,origin,east,"core:kabuk_sirti").is_empty(),"wide body rejects asymmetric relief")
	terrain.blocked[Vector2i(2,0)]=true; terrain.nav_revision+=1
	check(terrain_runtime.ledge_span(terrain,origin,east,"core:woodland_deer").is_empty() and not terrain_runtime.ledge_span_clear(terrain,span,"core:woodland_deer",""),"edited exit invalidates cached macro edge")
	terrain.blocked.clear(); terrain.heights.clear(); terrain.nav_revision+=1
	terrain.heights[east]=1; terrain.heights[Vector2i(2,0)]=2; terrain.heights[Vector2i(3,0)]=2
	var stride_span := terrain_runtime.adaptive_span(terrain,origin,east,"core:woodland_deer")
	check(not stride_span.is_empty() and stride_span.get("risers",PackedVector2Array()).size()==2,"two consecutive risers and flat landing accepted")
	var query_count := terrain.travel_calls+terrain.flat_calls
	var cached := terrain_runtime.adaptive_span(terrain,origin,east,"core:woodland_deer")
	check(cached==stride_span and terrain.travel_calls+terrain.flat_calls==query_count,"cached corridor performs no geometry queries")
	if not stride_span.is_empty():
		var gait := Step.AdaptiveGait.new()
		check(gait.prepare(stride_span["origin"],stride_span["forward"],stride_span["base_height"],stride_span["risers"],C.DEER_RUN,0.5,0.45,true),"prepare bounded normal gait correction")
		var last := gait.height_at(-1.0)
		var finite := true
		for frame: int in range(360):
			var p := -1.0+float(frame)*C.DEER_RUN/60.0
			var y := gait.height_at(p)
			finite=finite and is_finite(y) and absf(y-last)<0.1
			last=y
		check(finite and absf(gait.height_at(10.0)-0.4)<0.0001 and absf(gait.height_at(-10.0))<0.0001,"continuous root curve reaches actual landing height")
		check(terrain.travel_calls+terrain.flat_calls==query_count,"360 render samples: zero extra world/navigation queries")
	terrain.wet[Vector2i(3,0)]=true; terrain.nav_revision+=1
	check(terrain_runtime.adaptive_span(terrain,origin,east,"core:woodland_deer").is_empty(),"unsafe landing invalidates cached adaptation")
	terrain.wet.clear(); terrain.heights.clear(); terrain.nav_revision+=1
	# Real live macro-edge contract, all three catalog body widths, both
	# directions; exact terrain height, reservations and no per-frame probes.
	for species: String in ["core:woodland_deer","core:kabuk_sirti","core:iz_avcisi"]:
		var mp := C.movement_profile(species)
		var lead := int(mp["step_lead"])
		var last := lead*2-1
		var terminal := Vector2i(last,0)
		for z: int in range(-2,3):
			for x: int in range(lead,last+3): terrain.heights[Vector2i(x,z)]=1
		terrain.nav_revision+=1
		var mover := actor(terrain.center(origin),origin)
		mover["yaw"]=PI*0.5
		mover["body"].set_meta("species_id",species)
		var gait_name := "gallop" if species=="core:iz_avcisi" else "walk"
		check(terrain_runtime.begin_traversal(terrain,mover,"stepper",species,terminal,gait_name),"live terrain route reserves "+species)
		check(not terrain.mob_step_reservations.is_empty() and terrain_runtime.mob_occupied(terrain,terminal,species,"other"),"live footprint excludes another actor "+species)
		check(not R.safe_to_suspend(terrain,mover),"active traversal cannot hibernate "+species)
		var probes := terrain.travel_calls+terrain.flat_calls
		var crossed := false
		for frame: int in range(500):
			if not mover.has("terrain_motion"): break
			terrain_runtime.advance_traversal(terrain,mover,"stepper",species,DT,1.25,5.0,2.0)
			crossed=crossed or mover["body"].position.y>0.1
		check(crossed and mover["cell"]==terminal and not mover.has("terrain_motion") and terrain.mob_step_reservations.is_empty(),"live ascent reaches exact endpoint "+species)
		check(terrain.travel_calls+terrain.flat_calls==probes,"no new geometry probes while moving "+species)
		mover["yaw"]=-PI*0.5
		check(terrain_runtime.begin_traversal(terrain,mover,"stepper",species,origin,gait_name),"reverse descent reserved "+species)
		for frame: int in range(500):
			if not mover.has("terrain_motion"): break
			terrain_runtime.advance_traversal(terrain,mover,"stepper",species,DT,1.25,5.0,2.0)
		check(mover["cell"]==origin and mover["body"].position.is_equal_approx(terrain.center(origin)) and terrain.mob_step_reservations.is_empty(),"live descent lands and releases footprint "+species)
		mover["body"].free()
		terrain.heights.clear(); terrain.nav_revision+=1
	var reservation_actor := actor(Vector3(1,0,0),east)
	reservation_actor["body"].set_meta("species_id",&"core:kabuk_sirti")
	reservation_actor["target"]=Vector2i(2,0)
	reservation_actor["route"]=[Vector2i(2,0),Vector2i(3,0)]
	terrain.objects["wide"]=reservation_actor["body"]
	terrain_runtime.register_source({"wide":reservation_actor},"herbivore","prey")
	terrain_runtime.begin_step(0.0,Vector3.ZERO)
	check(terrain_runtime.mob_occupied(terrain,Vector2i(3,1),"core:iz_avcisi","") and not terrain_runtime.mob_occupied(terrain,Vector2i(3,1),"core:iz_avcisi","wide"),"shared route clearance and self exclusion")
	reservation_actor["route"].clear(); reservation_actor["target"]=east
	check(not terrain_runtime.mob_occupied(terrain,Vector2i(3,1),"core:iz_avcisi",""),"reservation changes visible in same tick")
	check(terrain_runtime.mob_occupied(terrain,Vector2i(3,0),"core:kabuk_sirti",""),"two wide footprints reserve summed clearance")
	check(not terrain_runtime.mob_edge_clear(terrain,Vector2i(3,-1),Vector2i(2,0),"core:iz_avcisi",""),"moving diagonal rejects live footprint")
	reservation_actor["body"].queue_free()
	terrain.objects.clear(); terrain_runtime=R.new()
	terrain_runtime.begin_step(0.0,Vector3.ZERO)
	var detour_actor := {"cell":Vector2i.ZERO}
	var other_detour := {"cell":Vector2i(0,1)}
	var goal := Vector2i(4,0)
	check(terrain_runtime.detour_next(terrain,"test",detour_actor,"core:iz_avcisi",goal)==origin and terrain.requests==1,"rare detour requests async route through shared budget")
	check(terrain_runtime.detour_next(terrain,"other",other_detour,"core:iz_avcisi",goal)==Vector2i(0,1) and terrain.requests==1,"detour cannot exceed per-tick path budget")
	terrain.response={"from":origin,"path":PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2(2,0)])}
	check(terrain_runtime.detour_next(terrain,"test",detour_actor,"core:iz_avcisi",goal)==east,"detour consumes validated first edge")
	detour_actor["cell"]=east
	terrain.blocked[Vector2i(2,0)]=true; terrain.nav_revision+=1
	check(terrain_runtime.detour_next(terrain,"test",detour_actor,"core:iz_avcisi",goal)==east and not detour_actor.has("detour"),"detour cancels stale revision before crossing new obstacle")
	terrain.queue_free()
	var w := FixtureWorld.new(); root.add_child(w)
	var near: Node3D=small["near"]["body"]; w.objects["near"]=near
	var stone := Node3D.new(); root.add_child(stone); stone.set_meta("cell",Vector2i(5,5)); w.objects["stone"]=stone
	check(lod.object_near(w,Vector2i(5,5),0,""),"static index exact occupied cell")
	var builds := lod.static_index_builds
	for i: int in range(30):
		lod.begin_step(DT,Vector3.ZERO)
		lod.object_near(w,Vector2i(5,5),0,"")
	check(lod.static_index_builds==builds,"static index not rebuilt on every physics tick")
	check(lod.object_near(w,Vector2i(2,0),0,"") and not lod.object_near(w,Vector2i(2,0),0,"near"),"dynamic cell respects self exclusion")
	near.set_meta("cell",Vector2i(3,0)); near.set_meta("hunt_edge",Vector2i(4,0))
	check(not lod.object_near(w,Vector2i(2,0),0,"") and lod.object_near(w,Vector2i(4,0),0,""),"same-step current cell and reserved edge are exact")
	stone.set_meta("cell",Vector2i(10,10)); w.object_revision+=1
	check(not lod.object_near(w,Vector2i(5,5),0,"") and lod.object_near(w,Vector2i(10,10),0,""),"revision invalidates static index even at same count")
	var a := Vector2i.ZERO; var b := Vector2i.RIGHT
	check(lod.travel(w,a,b) and lod.travel(w,a,b) and w.travel_calls==1,"identical edge validation shared in one tick")
	check(lod.flat(w,a) and lod.flat(w,a) and w.flat_calls==1,"identical terrain probe shared in one tick")
	lod.begin_step(DT,Vector3.ZERO)
	check(lod.travel(w,a,b) and lod.flat(w,a) and w.travel_calls==1 and w.flat_calls==1,"static probes reused across physics ticks")
	w.allowed=false; w.nav_revision+=1
	check(not lod.travel(w,a,b) and not lod.flat(w,a) and w.travel_calls==2 and w.flat_calls==2,"navigation revision invalidates probe cache")
	small["near"]["health"]=0.0; lod.begin_step(DT,Vector3.ZERO)
	check(not lod.nearby_ids(Vector3.ZERO,8.0,"prey").has("near") and not lod.take_decision("near"),"dead actors excluded from perception and decisions")
	small["near"]["visual_done"]=true; lod.begin_render(DT,Vector3.ZERO)
	check(lod.pose_delta("near",DT,near.position)==0.0,"settled corpse has no pose cost")
	print("MOB_LOD_METRICS ",JSON.stringify({"pose_counts":updates,"decision_counts":choices,"static_builds":lod.static_index_builds}))
	for record: Dictionary in small.values(): record["body"].queue_free()
	stone.queue_free(); w.queue_free()
	# Priority with aging: a new combat request outranks equally due calm
	# work, but repeated crowded scheduling still progresses all actors.
	var priority := R.new(); var crowded: Dictionary={}
	for i: int in range(12): crowded["calm%d"%i]=actor(Vector3(20,0,float(i)),Vector2i(20,i))
	crowded["urgent"]=actor(Vector3(21,0,0),Vector2i(21,0)); crowded["urgent"]["state"]="defend"
	priority.register_source(crowded,"herbivore","prey")
	priority.begin_step(DT,Vector3.ZERO)
	check(priority.granted.has("urgent"),"combat gets priority over equally due calm mobs")
	priority.ai_usec=C.AI_BUDGET_USEC
	check(priority.take_decision("urgent"),"urgent decision allowed despite soft time budget")
	var skipped := false
	for id: String in priority.granted.keys():
		if not priority.take_decision(id): skipped=true
	check(skipped,"optional work deferred when measured budget exhausted")
	check(priority.due.size()==13 and priority.pose_due.size()==13 and priority.urgent_flags.size()==13,"packed scheduler columns match membership")
	var old_due: float=priority.due[int(priority.slots["urgent"])]
	crowded["calm0"]["body"].queue_free(); crowded.erase("calm0")
	priority.begin_step(DT,Vector3.ZERO)
	check(priority.due.size()==12 and is_equal_approx(priority.due[int(priority.slots["urgent"])],old_due),"packed compaction preserves surviving deadline")
	for member: Dictionary in crowded.values(): member["body"].queue_free()
	# Simulated load is deterministic; test adaptation without a wall-clock
	# FPS assertion on shared CI hardware.
	var adaptive := R.new()
	for i: int in range(120): adaptive.begin_render(0.04,Vector3.ZERO)
	check(adaptive.ai_quota==C.MIN_AI_QUOTA and adaptive.pose_quota==C.MIN_POSE_QUOTA,"sustained frame pressure reduces optional work")
	for i: int in range(360): adaptive.begin_render(DT,Vector3.ZERO)
	check(adaptive.ai_quota==C.DECISIONS_PER_TICK and adaptive.pose_quota==C.POSES_PER_FRAME,"recovered frame time restores quotas")
	var coarse := R.new(); var herd: Dictionary={
		"a":actor(Vector3(48,0,0),Vector2i(48,0)),
		"b":actor(Vector3(50,0,0),Vector2i(50,0))}
	var predators: Dictionary={}
	coarse.register_source(herd,"herbivore","prey")
	coarse.register_source(predators,"hunter","hunter")
	var calls := 0; var seconds := 0.0
	for i: int in range(120):
		coarse.begin_step(DT,Vector3.ZERO)
		# Consume the decision grant in this fixture to avoid artificial
		# always-due wakeups; movement time remains independently tested.
		for id: String in herd:
			if coarse.take_decision(id): coarse.finish_decision()
		var step := coarse.motion_delta("a",DT)
		if step>0.0: calls+=1; seconds+=step
	check(calls>=9 and calls<=12 and absf(seconds-2.0)<0.02,"calm far movement reduced to 5 Hz without losing elapsed time")
	var summary := coarse.group_snapshot("herd",herd)
	check(summary["center"]==Vector3(49,0,0) and summary["count"]==2,"shared herd aggregate")
	predators["cat"]=actor(Vector3(49,0,0),Vector2i(49,0))
	coarse.begin_step(DT,Vector3.ZERO)
	check(coarse.motion_delta("a",DT)>0.0 and coarse.coarse_flags[int(coarse.slots["a"])]==0,"nearby hunter wakes distant prey")
	predators["cat"]["body"].queue_free(); predators.clear()
	coarse.begin_step(DT,Vector3.ZERO); coarse.signal_threat(Vector3(48,0,0),3.0)
	check(coarse.motion_delta("a",DT)>0.0 and coarse.active_threat_ids.has("a"),"local event wakes prey immediately")
	coarse.begin_step(DT,Vector3(48,0,0))
	check(coarse.motion_delta("a",DT)>0.0 and coarse.coarse_flags[int(coarse.slots["a"])]==0,"player proximity wakes full simulation")
	for member: Dictionary in herd.values(): member["body"].queue_free()
	var view := R.new()
	var camera := Camera3D.new(); root.add_child(camera); camera.position=Vector3(0,0,5); camera.far=50.0
	camera.look_at(Vector3.ZERO)
	var framed: Dictionary={"front":actor(Vector3.ZERO,Vector2i.ZERO),"back":actor(Vector3(0,0,15),Vector2i(0,15))}
	view.register_source(framed,"herbivore","prey"); view.begin_step(DT,Vector3.ZERO)
	view.begin_render(DT,Vector3.ZERO,camera)
	check(view.drawn("front") and not view.drawn("back") and view.frustum_rejected==1,"real camera frustum rejects off-camera mob with conservative margin")
	for member: Dictionary in framed.values(): member["body"].queue_free()
	camera.queue_free()
	# Native providers must actually select, reserve, move and render the
	# approved terrain motion. This is not just a helper-only unit test.
	for species: String in ["core:woodland_deer","core:kabuk_sirti","core:iz_avcisi"]: exercise_provider(species)
	# Integration: the main scene must have the same coordinator for all providers.
	var game: Node3D=load("res://voxel3d/main.tscn").instantiate(); root.add_child(game)
	game.set_process(false); game.set_physics_process(false)
	await process_frame
	check(game.mob_runtime!=null and game.mob_runtime.sources.size()==4,"actual surface registers enemy, hunting and both herbivores")
	check(game.wildlife.runtime==game.mob_runtime and game.armored_wildlife.runtime==game.mob_runtime and game.hunting.runtime==game.mob_runtime,"same scheduler instance for all living populations")
	game.paused_game=false
	for i: int in range(180):
		game._physics_process(DT); game.render_motion(DT,1.0)
	check(game.mob_runtime.total_decisions>0 and game.mob_runtime.peak_decisions<=C.DECISIONS_PER_TICK and game.mob_runtime.peak_poses<=C.POSES_PER_FRAME,"actual main scene consumes shared budget")
	# Deliberately saturate the real existing async dispatcher. Mob workers
	# remain bounded and the player channel can still start immediately.
	var mob_targets: Array[Vector2i]=[Vector2i(39,39)]
	var player_targets: Array[Vector2i]=[Vector2i(1,0)]
	for i: int in range(12): game.world.request_path("mob_fixture_%d"%i,Vector2i.ZERO,mob_targets)
	var player_token: int=game.world.request_path("player",Vector2i.ZERO,player_targets)
	check(game.world.nav_peak_mob_workers<=C.MAX_MOB_NAV_WORKERS and game.world.nav_peak_mob_workers>0,"real async worker cap")
	check(player_token>=0 and (game.world.nav_jobs.has("player") or game.world.nav_results.has("player")),"player route not blocked by mob queue")
	for i: int in range(12): game.world.cancel_path("mob_fixture_%d"%i)
	game.world.cancel_path("player")
	# Actual daily regional regulation. Park outside the initial herds, so
	# legal births/arrivals can happen beyond the real camera frustum.
	var parking: Vector2i=game.world.player_cell
	var farthest := -1.0
	for x: int in range(-39,40):
		for z: int in range(-39,40):
			if maxi(absi(x),absi(z))<35: continue
			var site := Vector2i(x,z)
			if not game.world.passable(site) or not game.world.dry(site) or game.world.reserved.has(site): continue
			var distance: float=game.world.center(site).distance_squared_to(Vector3.ZERO)
			if distance>farthest: farthest=distance; parking=site
	game.player.position=game.world.center(parking); game.world.player_cell=parking; game.camera_follow()
	check(not game.population_hidden(game.player.position),"visible player location cannot receive new population")
	game.clock.day=3
	var before_passes: int=game.population_passes
	var before_checks: int=game.population_site_checks
	game.mob_runtime.begin_step(0.0,game.player.position)
	for step: int in range(4):
		if game.population_due(3): game.tick_population(3)
	check(not game.population_due(3) and game.population_passes==before_passes+1 and game.population_site_checks-before_checks<=3*C.POPULATION_SITE_BUDGET,"one bounded daily census and site budget")
	var prior_checks: int=game.population_site_checks
	for step: int in range(20): game.tick_population(3)
	check(game.population_passes==before_passes+1 and game.population_site_checks==prior_checks,"no same-day repeated search")
	# Deliberately remove the last hunter through the actual combat path.
	# Adequate prey permits a new adult migrant on the next day, not a
	# resurrection of the original ID or a fake background kill.
	var first_hunter := "surface:iz_avcisi:0"
	check(game.hunting.hunters.has(first_hunter),"actual initial hunter exists")
	if game.hunting.hunters.has(first_hunter):
		game.hunting.hurt(first_hunter,1000.0,game.player.position)
	game.clock.day=4
	game.mob_runtime.begin_step(0.0,game.player.position)
	for step: int in range(4):
		if game.population_due(4): game.tick_population(4)
	var migrant_id := C.migration_id("core:iz_avcisi",0,4)
	check(game.hunting.hunters.has(migrant_id) and game.state()["removed"].has(first_hunter),"regional deficit restores an adult with a new ID")
	if game.hunting.hunters.has(migrant_id):
		var immigrant: Dictionary=game.hunting.hunters[migrant_id]
		check(immigrant["age"]=="adult" and game.population_hidden(immigrant["body"].position),"migrant is adult and outside real camera")
		var migration_save: Dictionary=JSON.parse_string(JSON.stringify(game.snapshot()))
		check(game.restore(migration_save)==OK and game.hunting.hunters.has(migrant_id) and game.hunting.hunters[migrant_id]["age"]=="adult","migration identity survives real JSON save/load")
		for step: int in range(4):
			if game.population_due(4): game.tick_population(4)
		check(game.hunting.hunters.has(migrant_id) and not game.hunting.hunters.has(C.birth_id("core:iz_avcisi",0,4)),"same-day reload cannot duplicate arrivals")
	# Real native life advancement: initialize, mature a wounded juvenile,
	# expire once with the same persistent corpse path, no artificial damage.
	var life_id := "surface:kabuk_sirti:1"
	if game.armored_wildlife.animals.has(life_id):
		var calf: Dictionary=game.armored_wildlife.animals[life_id]
		game.mob_runtime.begin_step(0.0,game.player.position)
		calf["life"]={"days":0,"day":1}; calf["health"]=36.0
		game.mob_runtime.advance_life_actor(life_id,11,"surface")
		check(calf["age"]=="adult" and is_equal_approx(float(calf["health"]),60.0),"real juvenile matures preserving wound fraction")
		var aged: Dictionary=game.armored_wildlife.capture_live_record(life_id)
		check(C.valid_live_record(life_id,aged,"surface",{}) and aged["life"]["days"]==10,"actual aged actor record validates")
		game.mob_runtime.advance_life_actor(life_id,46,"surface")
		check(calf["age"]=="old" and is_equal_approx(float(calf["health"]),45.0),"real adult becomes elder")
		game.mob_runtime.advance_life_actor(life_id,61,"surface")
		check(float(calf["health"])==0.0 and game.state()["removed"].has(life_id) and game.hunting.carcasses.has(life_id),"natural death uses canonical corpse and removed ID")
		var corpse: Dictionary=game.hunting.carcasses[life_id].duplicate(true)
		game.mob_runtime.advance_life_actor(life_id,62,"surface")
		check(game.hunting.carcasses[life_id]==corpse,"natural death cannot create a second corpse")
	else: check(false,"actual juvenile fixture available")
	var previous: R=game.mob_runtime
	game.switch_region("cave",Vector2i.ZERO)
	check(game.mob_runtime!=previous and game.mob_runtime.sources.size()==1,"region switch drops old population providers")
	game.queue_free(); await process_frame
	print("MOB_RUNTIME_FAILURES=",failures); quit(0 if failures==0 else 1)
func check_path_budget(r: R,frame: int) -> void:
	if not r.take_path() or r.take_path():
		failures+=1
		push_error("FAIL: path budget frame %d"%frame)
