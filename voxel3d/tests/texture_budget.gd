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
 # V4 approved grayscale detail maps and separate ore coverage mask.
 for spec: Array in [["soil_detail",12],["sand_detail",13],["mud_detail",14],["gravel_detail",11],["moss_detail",9],["ore_mask",17],["snow_detail",12],["ice_detail",13]]:
  var name_text: String=spec[0]
  var texture := load("res://voxel3d/"+name_text+".png") as Texture2D
  check(texture!=null,name_text+" loaded")
  if texture==null: continue
  var im := texture.get_image()
  check(im.get_size()==Vector2i(128,128),name_text+" resolution")
  check(im.has_mipmaps(),name_text+" mipmaps")
  check(im.get_format()==Image.FORMAT_L8 or im.get_format()==Image.FORMAT_R8,name_text+" single channel")
  var values: Dictionary={}
  var edge_ok := true
  var total := 0.0
  for y: int in range(im.get_height()):
   for x: int in range(im.get_width()):
    var value := im.get_pixel(x,y).r
    values[roundi(value*255.0)]=true
    total+=value
   edge_ok=edge_ok and is_equal_approx(im.get_pixel(0,y).r,im.get_pixel(im.get_width()-1,y).r)
  for x: int in range(im.get_width()):
   edge_ok=edge_ok and is_equal_approx(im.get_pixel(x,0).r,im.get_pixel(x,im.get_height()-1).r)
  var mean := total/float(im.get_width()*im.get_height())
  check(edge_ok,name_text+" matching opposite edges")
  check(values.size()<=int(spec[1]),name_text+" palette budget")
  if name_text=="ore_mask":
   check(mean>0.05 and mean<0.25 and values.has(0),name_text+" sparse coverage")
  else:
   check(absf(mean*255.0-128.0)<1.0,name_text+" neutral average")
  print("V4_TEXTURE ",name_text," mean=",mean*255.0," bytes=",im.get_data_size()," colors=",values.size())
 print("TEXTURE_BUDGET_FAILURES=",failed)
 quit(1 if failed else 0)
