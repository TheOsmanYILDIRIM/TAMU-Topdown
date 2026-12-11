extends SceneTree
const Visual = preload("res://voxel3d/kabuk_sirti.gd")
const Population = preload("res://voxel3d/kabuk_sirti_population.gd")
const World = preload("res://voxel3d/world.gd")
var failures := 0
func check(ok: bool,label: String) -> void:
	if ok: print("PASS: "+label)
	else: failures+=1; push_error("FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var a := Visual.new(); root.add_child(a)
	await process_frame
	check(a.model!=null and Visual.shared_mesh!=null,"approved native mesh loaded")
	if a.model==null: quit(1); return
	check(Visual.shared_mesh.surface_get_array_index_len(0)==1844*3 and Visual.data["plates"].size()==14,"1844 original triangles and 14 plates")
	check(Visual.data["clips"].size()==10 and Visual.data["max_quant_error_mm"]<0.5 and Visual.data["max_dedup_error_mm"]<0.001,"eight approved clips plus two step-turn clips, sub-mm baked quantization")
	var skin := Visual.skin_texture.get_image(); skin.clear_mipmaps(); skin.convert(Image.FORMAT_RGBA8)
	var hash := HashingContext.new(); hash.start(HashingContext.HASH_SHA256); hash.update(skin.get_data())
	check(hash.finish().hex_encode()=="ed094d0c9262e94fdcc7b0ebcc6cc9e1d834ea2504b55994776db7cd418b4dbc","exact approved RGBA texture")
	for name: String in ["idle","walk","trot","charge","graze","threat"]:
		for i: int in range(180): a.advance(1.0/60.0,name,float(Visual.data["clips"][name]["speed"]))
		check(a.clip==name and a.current.x>=0.0 and a.current.y<479,"clip "+name)
	for alternative: int in [1,2]:
		var b := Visual.new(); root.add_child(b); b.die(alternative)
		b.advance(2.0,"idle"); var sample := b.current; b.advance(2.0,"idle")
		check(b.dead and b.death_time==1.8 and b.current==sample and b.clip==("death_side" if alternative==1 else "death_collapse"),"death alternative "+str(alternative))
		b.queue_free()
	check(float(Visual.data["turn_sole_slide_mm"])<0.001 and float(Visual.data["turn_min_clearance_mm"])>120.0,"turn sole lock and separation in source bake")
	for name: String in ["turn_left","turn_right"]:
		for i: int in range(90): a.advance(1.0/60.0,name,1.0)
		check(a.clip==name and a.current.x>=479.0 and a.current.y<525.0,"turn clip "+name)
	a.detach_plate(3); check(a.broken_mask==8,"individual plate mask")
	var world := World.new(); root.add_child(world); world.setup(20261205,false,{},false)
	var population := Population.new(); world.add_child(population); var removed := {}; population.setup(world,removed,Vector2i.ZERO,20261205)
	check(not population.animals.is_empty(),"real surface population")
	if not population.animals.is_empty():
		var id: String=population.animals.keys()[0]
		check(id=="surface:kabuk_sirti:0" and world.objects.has(id),"stable ID and pick registration")
		var result := population.hurt(id,300.0,Vector3.ZERO)
		check(result.get("dead",false) and removed.has(id) and not world.objects.has(id),"lethal damage persists and disables picking")
		check(not population.hurt(id,1.0,Vector3.ZERO).get("ok",false),"no duplicate lethal hit")
		population.render(2.0,1.0,false)
		check(population.animals[id]["visual"].death_time==1.8,"population corpse hold")
	world.queue_free(); a.queue_free(); await process_frame
	print("KABUK_SIRTI_FAILURES=",failures)
	quit(0 if failures==0 else 1)
