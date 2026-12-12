extends SceneTree
const C = preload("res://voxel3d/mob_config.gd")
const Visual = preload("res://voxel3d/iz_avcisi.gd")
const Tactics = preload("res://voxel3d/iz_avcisi_tactics.gd")
const Hunting = preload("res://voxel3d/hunting.gd")
const Population = preload("res://voxel3d/kabuk_sirti_population.gd")
const World = preload("res://voxel3d/world.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func floor_at(_p: Vector3) -> float: return 0.0

func step_floor(p: Vector3) -> float:
	return 0.2 if p.z>=0.0 else 0.0

# Compare actual paw vertices against the candidate 20 cm ledge, not merely
# bone origins. This is diagnostic: never enable a stepped profile from a
# finite-value test alone.
func step_probe(hz: int,descending: bool) -> Dictionary:
	var v := Visual.new(); root.add_child(v)
	var yaw := PI if descending else 0.0
	var at := Vector3(0,0,0.8 if descending else -0.8)
	at.y=step_floor(at)
	v.reset_motion(at,yaw)
	var dt := 1.0/float(hz)
	var speed: float=Visual.data["clips"]["walk"]["speed"]
	var peak := 0.0; var penetration := 0.0; var support_error := 0.0
	var paw_vertices: Array[int]=[]
	var paw_bones: Array[int]=[]
	for leg: Dictionary in Visual.data["legs"]: paw_bones.append(int(leg["bones"][-1]))
	for i: int in range(Visual.data["vertices"].size()):
		if int(Visual.data["bones"][i]) in paw_bones: paw_vertices.append(i)
	var basis := Basis(Vector3.UP,yaw)
	for frame: int in range(hz*4):
		at.z+=speed*dt*(-1.0 if descending else 1.0)
		at.y=step_floor(at)
		v.advance(at,yaw,dt,"walk",0,Callable(self,"step_floor"))
		peak=maxf(peak,v.reach_error)
		for i: int in paw_vertices:
			var bone := int(Visual.data["bones"][i])
			var p := at+basis*(v.pose[bone]*Visual.vec(Visual.data["vertices"][i]))
			penetration=maxf(penetration,step_floor(p)-p.y)
		for leg: int in range(4):
			if not v.planted[leg]: continue
			var definition: Dictionary=Visual.data["legs"][leg]
			var p := at+basis*(v.pose[int(definition["bones"][-1])]*Visual.vec(definition["paw"]))
			support_error=maxf(support_error,p.distance_to(v.anchors[leg]))
	var result := {"hz":hz,"descending":descending,"reach_error":peak,"penetration":penetration,"support_error":support_error,"paw_vertices":paw_vertices.size()}
	v.queue_free()
	return result
func controlled_probe(hz: int,descending: bool) -> Dictionary:
	var visual := Visual.new(); root.add_child(visual)
	var yaw := PI if descending else 0.0
	var basis := Basis(Vector3.UP,yaw)
	var dt := 1.0/float(hz)
	var peak := 0.0; var penetration := 0.0
	var paws: Array[int]=[]
	var bones: Array[int]=[]
	for leg: Dictionary in Visual.data["legs"]: bones.append(int(leg["bones"][-1]))
	for i: int in range(Visual.data["vertices"].size()):
		if int(Visual.data["bones"][i]) in bones: paws.append(i)
	for frame: int in range(hz*8+1):
		var at := basis*Vector3(0,0,-1.0+float(frame)*dt*0.25)
		at.y=step_floor(at)
		visual.ledge_pose(at,Vector3.ZERO,yaw,Callable(self,"step_floor"))
		peak=maxf(peak,visual.reach_error)
		for i: int in paws:
			var bone := int(Visual.data["bones"][i])
			var p := at+basis*(visual.pose[bone]*Visual.vec(Visual.data["vertices"][i]))
			penetration=maxf(penetration,step_floor(p)-p.y)
	visual.queue_free()
	return {"hz":hz,"descending":descending,"reach_error":peak,"penetration":penetration,"stride":Visual.step_stride}

func run() -> void:
	if not Visual.load_source(): check(false,"source bake loaded"); quit(1); return
	check(Visual.data["clips"].size()==34 and int(Visual.data["source_cells"])==3641 and int(Visual.data["source_quads"])==982,"all approved clips and source UV geometry")
	check(float(Visual.data["pose_error_m"])<0.00001 and Visual.shared_material.albedo_texture.get_size()==Vector2(512,512),"native transform bake precision and original atlas size")
	var visual := Visual.new(); root.add_child(visual)
	check(Visual.terrain_cycles.size()==3 and is_equal_approx(float(Visual.terrain_cycles["walk"]["stride"]),1.04) and is_equal_approx(float(Visual.terrain_cycles["gallop"]["stride"]),1.32),"terrain stride equals approved source walk/gallop")
	var phases: Dictionary={}
	for leg: Dictionary in Visual.terrain_cycles["walk"]["legs"]: phases[leg["phase"]]=true
	check(phases.size()==4,"native walk has four independent touchdown phases")

	check(visual.rig.get_bone_count()==Visual.data["keys"].size() and visual.model.mesh==Visual.shared_mesh and visual.model.skin==Visual.shared_skin,"native shared rig mesh skin")
	for mode: String in Visual.data["clips"]:
		var c: Dictionary=Visual.data["clips"][mode]
		var poses := Visual.sample(mode,float(c["duration"])*0.5)
		check(poses.size()==visual.rig.get_bone_count() and poses[0].origin.is_finite(),"sample "+mode)
	var p := Vector3.ZERO; visual.reset_motion(p,0.0)
	var speed: float=Visual.data["clips"]["walk"]["speed"]
	var max_reach := 0.0
	for i: int in range(180):
		p.z+=speed/60.0
		visual.advance(p,0.0,1.0/60.0,"walk",0,Callable(self,"floor_at"))
		max_reach=maxf(max_reach,visual.reach_error)
	check(is_finite(max_reach) and visual.pose[0].origin.is_finite(),"flat anchor IK stays finite")
	print("C05_FLAT_IK_PEAK_M=",max_reach)
	for descending: bool in [false,true]:
		for hz: int in [30,60]:
			var metrics := step_probe(hz,descending)
			print("C05_STEP_METRICS ",JSON.stringify(metrics))
			check(int(metrics["paw_vertices"])>0 and is_finite(float(metrics["reach_error"])) and is_finite(float(metrics["penetration"])) and is_finite(float(metrics["support_error"])),"native C05 step diagnostic finite (%d Hz, down=%s)"%[hz,str(descending)])
	for descending: bool in [false,true]:
		for hz: int in [30,60]:
			var metrics := controlled_probe(hz,descending)
			print("C05_CONTROLLED_STEP_METRICS ",JSON.stringify(metrics))
			check(is_finite(float(metrics["reach_error"])) and is_finite(float(metrics["penetration"])),"native controlled C05 candidate finite (%d Hz, down=%s)"%[hz,str(descending)])
	# Pure policy fixture, with real Node positions. No external sensing or nav.
	var adult := Node3D.new(); var calf := Node3D.new(); var old := Node3D.new()
	root.add_child(adult); root.add_child(calf); root.add_child(old)
	adult.position=Vector3(0,0,3); calf.position=Vector3(0,0,4); old.position=Vector3(2,0,2)
	var live := {"adult":{"body":adult,"age":"adult","herd":"h","vulnerability":0.0},"calf":{"body":calf,"age":"juvenile","herd":"h","vulnerability":0.4},"old":{"body":old,"age":"old","herd":"h","vulnerability":0.25}}
	check(Tactics.select(Vector3.ZERO,live,"")=="calf","juvenile priority")
	check(Tactics.guard("calf",live)=="adult","nearby live adult guards calf")
	check(Tactics.flank(Vector3.ZERO,adult.position,calf.position,1.0).z<adult.position.z,"pressure on outer adult flank")
	adult.position=Vector3(8,0,3)
	check(Tactics.guard("calf",live).is_empty(),"separated juvenile is vulnerable")
	live.erase("calf")
	check(Tactics.select(Vector3.ZERO,live,"calf")!="calf","dead target lock expires")
	adult.set_meta("species_id","core:woodland_deer")
	adult.position=Vector3(0,0,6)
	var healthy := {"adult":live["adult"]}
	check(Tactics.select(Vector3.ZERO,healthy,"").is_empty() and Tactics.select(Vector3.ZERO,healthy,"adult").is_empty(),"fast healthy adult is not pursued across long distance")
	adult.position=Vector3(0,0,2)
	check(Tactics.select(Vector3.ZERO,healthy,"")=="adult","close adult ambush remains possible")
	adult.position=Vector3(0,0,6)
	healthy["adult"]["health"]=C.DEER_HEALTH*0.5
	check(Tactics.select(Vector3.ZERO,healthy,"")=="adult","injured adult remains vulnerable")
	adult.queue_free(); calf.queue_free(); old.queue_free(); visual.queue_free()
	# Existing real world and actual herd: no placeholder mesh, same prey/carcass authority.
	var world := World.new(); root.add_child(world); world.setup(20261205,false,{},false)
	var removed := {}; var pop := Population.new(); pop.name="KabukSirtiPopulation"; world.add_child(pop); pop.setup(world,removed,Vector2i.ZERO,20261205)
	var hunt := Hunting.new(); world.add_child(hunt); hunt.setup(world,[pop],{})
	check(hunt.spawn_c05(removed,Vector2i.ZERO),"surface C05 spawn on actual terrain")
	if not hunt.hunters.has(Hunting.C05_ID): world.queue_free(); await process_frame; quit(1); return
	var a: Dictionary=hunt.hunters[Hunting.C05_ID]; var body: Node3D=a["body"]
	check(body.get_meta("species_id")==&"core:iz_avcisi" and world.objects.has(Hunting.C05_ID),"actual selectable predator")
	# Controlled stimuli for planner: force the existing herd close enough to
	# exercise the pressure rule without relying on random terrain escape.
	var snapshot := hunt.prey(); var young := ""; var guard := ""
	for id: String in snapshot:
		if snapshot[id]["age"]=="juvenile": young=id
		elif snapshot[id]["age"]=="adult": guard=id
	check(not young.is_empty() and not guard.is_empty(),"actual age-mixed herd available")
	if not young.is_empty() and not guard.is_empty():
		var child: Node3D=snapshot[young]["body"]; var grown: Node3D=snapshot[guard]["body"]
		child.position=body.position+Vector3(0,0,4.1); grown.position=body.position+Vector3(0,0,3.1)
		var pair := {young:snapshot[young],guard:snapshot[guard]}
		hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(a["mode"]=="drive" and a["target"]==young and hunt.threats().has(Hunting.C05_ID),"guarded juvenile triggers real pressure/alarm, not bite")
		check(Tactics.flank(body.position,grown.position,child.position,1.0,true).distance_to(grown.position)>C.C05_ARMOR_STANDOFF,"armored guardian pressure point outside defensive reach")
		hunt.elapsed+=6.1; hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(a["mode"]=="withdraw" and float(a["recover_until"])>hunt.elapsed,"bounded pressure timeout")
		hunt.elapsed+=3.1; grown.position=body.position+Vector3(0,0,8); child.position=body.position+Vector3(0,0,1.3)
		hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(a["mode"]=="strike" and float(a["event_at"])>hunt.elapsed,"isolated juvenile schedules bite windup")
		# Return guardian before impact. The fresh prey snapshot must reject it.
		grown.position=child.position+Vector3(0,0,0.5)
		var before := float(pop.animals[young]["health"])
		hunt.elapsed+=0.5; hunt.c05_apply_event(Hunting.C05_ID,a,Vector3(1000,0,1000))
		check(float(pop.animals[young]["health"])==before,"returning guard cancels damage")
		# Remove nearby adult protection in the fixture, then test real damage.
		for key: String in snapshot:
			if snapshot[key]["age"]=="adult":
				var other: Node3D=snapshot[key]["body"]
				other.position=child.position+Vector3(0,0,8)
		hunt.elapsed+=2.0; hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(a["mode"]=="strike","unguarded calf can be attacked")
		hunt.elapsed+=0.5; hunt.c05_apply_event(Hunting.C05_ID,a,Vector3(1000,0,1000))
		var after := float(pop.animals[young]["health"])
		check(after<before,"timed bite applies real damage")
		hunt.c05_apply_event(Hunting.C05_ID,a,Vector3(1000,0,1000))
		check(float(pop.animals[young]["health"])==after,"bite cannot damage twice")
		a["hunt_window_until"]=hunt.elapsed-0.1
		hunt.elapsed+=2.0; hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(a["mode"]=="withdraw" and float(a.get("hunt_rest_until",0.0))>hunt.elapsed and not hunt.threats().has(Hunting.C05_ID),"bounded hunt window gives herd a calm interval")
		hunt.elapsed+=1.0; hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(not hunt.threats().has(Hunting.C05_ID),"rest prevents immediate reengagement with isolated calf")
		grown.position=body.position+Vector3(0,0,1.4)
		hunt.plan(Hunting.C05_ID,pair,{},Vector3(1000,0,1000),100.0)
		check(a["mode"]=="withdraw" and a["locked"]=="" and not is_finite(float(a["event_at"])) and world.center(a["goal"]).distance_to(grown.position)>body.position.distance_to(grown.position),"close armored adult cancels pursuit and triggers escape")
	check(int(a["token"])==-1,"C05 requests no global path")
	hunt.hurt(Hunting.C05_ID,1000.0,Vector3.ZERO)
	check(a["mode"]=="death" and removed.has(Hunting.C05_ID) and hunt.carcasses.has(Hunting.C05_ID) and not world.objects.has(Hunting.C05_ID),"death uses stable removed ID and edible corpse")
	# An independent second predator uses the same planner/render loop and save IDs.
	var second_id := "surface:iz_avcisi:1"
	check(hunt.spawn_c05(removed,Vector2i.ZERO,1),"second stable predator slot spawns")
	if hunt.hunters.has(second_id):
		var second: Dictionary=hunt.hunters[second_id]
		var second_body: Node3D=second["body"]
		check(second_body!=body and float(second["health"])==85.0 and float(a["health"])==0.0,"independent body and authoritative health")
		check(not hunt.spawn_c05(removed,Vector2i.ZERO,1) and not hunt.spawn_c05(removed,Vector2i.ZERO,2),"duplicate and out-of-bounds predator rejected")
		hunt.render_c05(1.0/60.0,1.0,false)
		check(is_instance_valid(second["visual"]) and second["visual"].visible,"second predator rendered by shared loop")
		# Controlled proximity fixture; actual corpse portion and eat path.
		second_body.position=body.position+Vector3(0,0,1.0)
		var before_portions := int(hunt.carcasses[Hunting.C05_ID]["portions"])
		check(hunt.eat(second_id,Hunting.C05_ID) and int(hunt.carcasses[Hunting.C05_ID]["portions"])==before_portions-1 and float(second["sated_until"])>hunt.elapsed,"real meal consumes one portion and starts satiety")
		check(not hunt.eat(second_id,Hunting.C05_ID),"fed hunter cannot consume twice immediately")
		hunt.hurt(second_id,1000.0,Vector3.ZERO)
		check(removed.has(second_id) and hunt.carcasses.has(second_id) and hunt.carcasses.has(Hunting.C05_ID),"distinct death and corpse records")
	world.queue_free(); await process_frame
	print("C05_FAILURES=",failures); quit(0 if failures==0 else 1)
