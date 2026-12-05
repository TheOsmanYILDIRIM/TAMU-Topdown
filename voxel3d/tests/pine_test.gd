extends SceneTree
const Cards=preload("res://voxel3d/foliage_cards.gd")
var failed:=0
func check(ok:bool,msg:String)->void:
	if ok: print("PASS: ",msg)
	else:
		failed+=1
		push_error("FAIL: "+msg)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var crown:=Cards.pine_crown_mesh()
	check(crown.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()==114,"19 radial cards / 38 triangles")
	check(is_same(crown,Cards.pine_crown_mesh()),"cached crown")
	var mat:=crown.surface_get_material(0) as StandardMaterial3D
	check(mat.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,"alpha scissor")
	var im:=mat.albedo_texture.get_image()
	check(im.get_width()==256 and im.get_height()==256 and im.has_mipmaps(),"256px mipmapped needle card")
	var colors:Dictionary={}
	var transparent:=0
	for y:int in range(im.get_height()):
		for x:int in range(im.get_width()):
			var c:=im.get_pixel(x,y)
			if c.a>=0.5: colors[c.to_rgba32()]=true
			else: transparent+=1
	check(colors.size()<=63 and transparent>0,"limited palette and alpha")
	var reference:=Cards.pine_trunk_mesh(1.0)
	var bark:=reference.surface_get_material(0) as ShaderMaterial
	var tex:=bark.get_shader_parameter("bark_detail") as Texture2D
	check(is_same(tex,Cards.trunk_mesh().surface_get_material(0).get_shader_parameter("bark_detail")),"same bark resource as broadleaf")
	check(tex.get_width()==128 and tex.get_height()==128,"shared 128px bark")
	var count:int=reference.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()/3
	check(count==56,"56 trunk triangles")
	for factor:float in [1.0,0.5,0.333333]:
		var mesh:=Cards.pine_trunk_mesh(factor)
		check(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==reference.surface_get_arrays(0)[Mesh.ARRAY_VERTEX],"identical geometry "+str(factor))
		check(is_equal_approx(float(mesh.surface_get_material(0).get_shader_parameter("bark_uv_scale")),factor),"bark scale "+str(factor))
		check(is_same(mesh,Cards.pine_trunk_mesh(factor)),"cache "+str(factor))
	print("PINE_TRIANGLES=",count+38," PINE_TEST_FAILURES=",failed)
	quit(1 if failed else 0)
