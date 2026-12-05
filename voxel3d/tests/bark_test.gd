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
 var m:=Cards.trunk_mesh()
 var arr:=m.surface_get_arrays(0)
 check(arr[Mesh.ARRAY_VERTEX].size()==arr[Mesh.ARRAY_TEX_UV].size(),"UV coverage")
 check(arr[Mesh.ARRAY_VERTEX].size()>0,"trunk geometry")
 var mat:=m.surface_get_material(0) as ShaderMaterial
 check(mat!=null and mat.get_shader_parameter("detail_strength")==1.0,"100 percent strength")
 var tex:=mat.get_shader_parameter("bark_detail") as Texture2D
 check(tex.get_width()==128 and tex.get_height()==128,"optimized bark resolution")
 check(tex.get_image().has_mipmaps(),"mipmaps")
 check(Cards.crown_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()==180,"30 compact surfaces in six branch-tip lobes / 60 triangles")
 check(is_same(m,Cards.trunk_mesh()),"cached trunk")
 print("BARK_TEST_FAILURES=",failed)
 quit(1 if failed else 0)
