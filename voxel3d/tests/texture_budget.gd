extends SceneTree
var failed:=0
func check(ok:bool,msg:String)->void:
 if ok: print("PASS: ",msg)
 else:
  failed+=1
  push_error("FAIL: "+msg)
func _initialize()->void:
 call_deferred("run")
func run()->void:
 for spec:Array in [["grass_detail",256,7],["bark_detail",128,6],["broadleaf_card",256,64]]:
  var name_text:String=spec[0]
  var texture:=load("res://voxel3d/"+name_text+".png") as Texture2D
  var im:=texture.get_image()
  check(im.get_width()==spec[1] and im.get_height()==spec[1],name_text+" resolution")
  check(im.has_mipmaps(),name_text+" mipmaps")
  var values:Dictionary={}
  var min_alpha:float=1.0
  var max_alpha:float=0.0
  for y:int in range(im.get_height()):
   for x:int in range(im.get_width()):
    var c:=im.get_pixel(x,y)
    min_alpha=minf(min_alpha,c.a)
    max_alpha=maxf(max_alpha,c.a)
    if c.a>=0.5:
     values[c.to_rgba32()]=true
  check(values.size()<=spec[2],name_text+" palette budget "+str(values.size()))
  if name_text!="broadleaf_card":
   check(im.get_format()==Image.FORMAT_L8 or im.get_format()==Image.FORMAT_R8,name_text+" single channel")
  else:
   check(min_alpha<0.01 and max_alpha>0.99,"leaf preserves alpha")
  print("TEXTURE ",name_text," format=",im.get_format()," bytes=",im.get_data_size()," colors=",values.size())
 print("TEXTURE_BUDGET_FAILURES=",failed)
 quit(1 if failed else 0)
