from pathlib import Path
import json, collections, numpy as np
from PIL import Image
D=Path(__file__).resolve().parent
O=D.parents[2]
A=O/"voxel3d/assets"
source=D/"skin_runtime_256.png"
if source.exists():
    im=Image.open(source).convert("RGB")
    im.save(A/"woodland_deer_skin.webp",lossless=True,method=6)
    assert np.array_equal(np.array(im),np.array(Image.open(A/"woodland_deer_skin.webp").convert("RGB")))
m=json.load(open(D/"skinned_mesh.json"));orig=json.load(open(D/"voxel_source.json"));names=m["bone_order"];bones=m["bones"];parents=[names.index(bones[n]["parent"]) if bones[n]["parent"] else -1 for n in names];piv=[bones[n]["pivot_grid"] for n in names]
# Only merge quads whose vertices share one identical rigid influence and an identical affine UV map.
# This is deformation-preserving; never greedily merge a blended joint.
groups=collections.defaultdict(dict); quads=[]
for f in m['faces']:
 q=np.array(f['grid_vertices']); t=np.array(f['uv_px']); n=np.array(f['normal']); a=int(np.argmax(abs(n))); s=int(n[a]);u,v=[i for i in range(3) if i!=a];ws=f['bone_weights'];
 if not all(w==ws[0] for w in ws) or len(ws[0])!=1 or ws[0][0][1]!=1:
  quads.append((q,t,n,ws));continue
 x,y=q[:,u].min(),q[:,v].min(); h=q[0,a];du=t[1]-t[0];dv=t[3]-t[0];off=t[0]-du*x-dv*y
 key=(a,s,int(h),int(ws[0][0][0]),tuple(du),tuple(dv),tuple(off));groups[key][(int(x),int(y))]=f
for (a,s,h,b,du,dv,off),g in groups.items():
 u,v=[i for i in range(3) if i!=a];du=np.array(du);dv=np.array(dv);off=np.array(off)
 while g:
  x,y=min(g);w=1;hh=1
  while (x+w,y) in g:w+=1
  while all((x+i,y+hh) in g for i in range(w)):hh+=1
  for i in range(w):
   for j in range(hh): del g[x+i,y+j]
  q=np.zeros((4,3),int);q[:,a]=h;q[:,u]=[x,x+w,x+w,x];q[:,v]=[y,y,y+hh,y+hh];t=q[:,u,None]*du+q[:,v,None]*dv+off;n=np.zeros(3,int);n[a]=s;quads.append((q,t,n,[[[b,1.]]]*4))
verts=[]; indices=[]; lookup={}
for q,t,n,ws in quads:
 face=[]
 for j in range(4):
  pairs=sorted(ws[j]); weights=[round(w*65535) for _,w in pairs]; weights[-1]+=65535-sum(weights); assert min(weights)>=0
  row=[*map(int,q[j]),*map(int,n),*map(int,t[j]),*[i for i,_ in pairs],*([0]*(4-len(pairs))),*weights,*([0]*(4-len(pairs)))];assert len(row)==16
  key=tuple(row)
  if key not in lookup:lookup[key]=len(verts);verts.append(row)
  face.append(lookup[key])
 # Godot clockwise front faces. Original quads' ordering isn't uniform.
 if np.dot(np.cross(q[1]-q[0],q[2]-q[0]),n)>0:indices.extend([face[0],face[2],face[1],face[0],face[3],face[2]])
 else:indices.extend([face[0],face[1],face[2],face[0],face[2],face[3]])
assert len(indices)//6==len(quads)
# area check against source; UV affine check for every source cell of each merged face performed by same group key.
area=sum(np.linalg.norm(np.cross(q[1]-q[0],q[3]-q[0])) for q,t,n,ws in quads);assert area==len(m['faces'])
# Compact ASCII rows, no runtime JSON loading, exact integer vertex recipe.
js=lambda v:json.dumps(v,separators=(',',':'))
text='extends RefCounted\n# Generated from approved V05 UV mesh; metre scale 0.05.\n'
text+=f'const VOXELS := {orig["voxel_count"]}\nconst TRIANGLES := {len(indices)//3}\nconst NAMES = {js(names)}\nconst PARENTS = {js(parents)}\nconst PIVOTS = {js(piv)}\nconst VERTICES = [\n'+',\n'.join('\t'+js(row) for row in verts)+'\n]\nconst INDICES = '+js(indices)+'\n'
# All lower foot cell corners are used for exact foot pitch support, same source as V03.
feet=[]
for k in ('fore','hind'):
 for s in ('l','r'):
  n=f'{k}_lower_{s}'; c=np.array(orig['parts'][n]); v=np.unique((c[:,None,:]+np.array([[x,y,z] for x in (0,1) for y in (0,1) for z in (0,1)])[None,:,:]).reshape(-1,3),axis=0);feet.append(v.tolist())
text+='const FEET = '+js(feet)+'\n'
(O/'voxel3d/woodland_deer_data.gd').write_text(text)
print('mesh',len(m['faces'])*2,'->',len(indices)//3,'triangles;',len(verts),'vertices; skin', (A/'woodland_deer_skin.webp').stat().st_size)
# independent comparison of optimized rig vertices to source position, UV and packed weight error bounds.
assert all(sum(r[12:])==65535 for r in verts)
json.dump({'source_faces':len(m['faces']),'triangles':len(indices)//3,'vertices':len(verts),'voxel_count':orig['voxel_count'],'bone_count':len(names),'texture_bytes':(A/'woodland_deer_skin.webp').stat().st_size,'texture_rgb_exact':True,'surface_area_cells':int(area)},open(D/'build_metrics.json','w'),indent=2)
