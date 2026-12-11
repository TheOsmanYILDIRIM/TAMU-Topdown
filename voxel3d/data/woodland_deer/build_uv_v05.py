"""V05. Five authoring nets remain unchanged; semantic runtime patches separate step faces.
Run: python build_uv_v05.py [aligned 1024 PNG]. --repair-existing repairs the bundled V04 skin only. Source geometry and weights are immutable.
"""
from pathlib import Path
import sys,json,math,collections,gzip
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageOps,ImageFilter
from numba import njit
import tamu_otobur_anim_v03 as rig
import tamu_otobur_death_v01 as death
P=Path(__file__).parent; SZ=256
layout=json.loads((P/'uv_layout.json').read_text()); original=json.loads(gzip.decompress((P/'authoring_mesh.json.gz').read_bytes())); mesh=json.loads(json.dumps(original)); faces=mesh['faces']; slots=layout['groups']; template=Image.open(P/'uv_template.png').convert('RGBA'); mask=np.asarray(template)[:,:,3]>127
repair='--repair-existing' in sys.argv
args=[a for a in sys.argv[1:] if a!='--repair-existing']
input_path=Path(args[0]) if args else P/('skin_input_1024.png' if repair else 'skin_authoring.webp')
im=Image.open(input_path).convert('RGBA'); assert im.size==(1024,1024)
assert np.array_equal(np.asarray(im)[:,:,3]>127,mask),'Author atlas must match exact template'
# Extract a single real eye from the input, then paint its matching counterpart into
# the true outer skull panels. Rebuild cheeks with actual fur sampled from the crown.
# Keep nose restricted to protruding tip (z=15) and no nostrils on cheek steps.
if repair:
 source=im.copy(); head=slots['head'];
 def rect(g,f):
  x,y,w,h=slots[g][f]['rect_px']; return (4*x,4*y,4*(x+w),4*(y+h))
 def patch(dst,box,src,feather=5):
  x,y,X,Y=box; src=src.resize((X-x,Y-y),Image.Resampling.LANCZOS).convert('RGBA'); a=Image.new('L',src.size,255)
  if feather:
   a=Image.new('L',src.size,0);ImageDraw.Draw(a).rectangle((feather,feather,src.width-feather-1,src.height-feather-1),fill=255);a=a.filter(ImageFilter.GaussianBlur(feather/2))
  dst.paste(src,(x,y),a)
 # Get crown and jaw from original input without landmark pixels.
 crown=source.crop((210,610,310,710)); jaw=source.crop((210,850,310,950));
 for f in ['left','front','right']:
  x,y,X,Y=rect('head',f);w=X-x;h=Y-y
  c=np.asarray(crown.resize((w,h),Image.Resampling.LANCZOS),float);j=np.asarray(jaw.resize((w,h),Image.Resampling.LANCZOS),float)
  blend=np.clip((np.arange(h)/(h-1)-.51)/.34,0,1)[:,None,None]; bg=np.uint8(c*(1-blend)+j*blend);im.paste(Image.fromarray(bg),(x,y))
 # The source eye occupies the left side. Locate it from the known aligned V04 artwork.
 # Crop eyelid + iris, but keep the new footprint completely on outer skull x=-2/+3, z=10..12.
 eye=source.crop((76,741,158,790)); eye=eye.resize((44,26),Image.Resampling.LANCZOS)
 patch(im,(81,744,125,770),eye,3) # z 10.04..11.88, y 20.25..21.33
 patch(im,(395,744,439,770),ImageOps.mirror(eye),3) # exact mirrored z positions
 # Nose only in the central protruding muzzle rectangle: x=-1..2, y=19..20.
 nose=source.crop((205,773,315,817));patch(im,(225,776,295,800),nose,3)
# Reapply exact binary authoring mask (no accidental islands).
a=np.array(im);a[:,:,3]=np.uint8(mask)*255;a[~mask]=0;im=Image.fromarray(a);im.save(P/'skin_compiled_input_1024.png')
if repair: im.save(P/'skin_authoring.webp',lossless=True,method=6,exact=True)
# Authoring net layout remains the same; runtime patches are generated automatically.
base=np.array(im.resize((256,256),Image.Resampling.BOX).convert('RGB')); occ=np.zeros((SZ,SZ),bool); runtime=np.full((SZ,SZ,3),[122,92,66],np.uint8)
from scipy.ndimage import distance_transform_edt,binary_dilation
for g,fs in slots.items():
 nm=np.zeros((SZ,SZ),bool)
 for s in fs.values():
  x,y,w,h=s['rect_px'];nm[y:y+h,x:x+w]=True
 pad=binary_dilation(nm,structure=np.ones((5,5),bool));assert not np.any(occ&pad);occ|=pad
 nearest=distance_transform_edt(~nm,return_distances=False,return_indices=True);runtime[pad]=base[nearest[0][pad],nearest[1][pad]]
# Assign derived patches for semantic surfaces that cannot use cuboid projection.
# Mirror pairs share their derived patch, not independent UV islands.
def group(n):return layout['group_mapping'][n]
def canon(f):
 q=np.array(f['grid_vertices']);n=np.array(f['normal']);part=f['part']
 if part in layout['mirrored_parts']:q[:,0]=1-q[:,0];n[0]*=-1;part=part[:-1]+'l'
 return part,tuple(n),tuple(q.min(0)),tuple(q.max(0))
def uvkey(f):return tuple(map(tuple,sorted(f['uv_px'])))
by=collections.defaultdict(list)
for i,f in enumerate(faces):by[uvkey(f)].append(i)
reasons={}
for i,f in enumerate(faces):
 part=f['part'];n=f['normal'];q=np.array(f['grid_vertices']);x,y,z=q.min(0);g=group(part)
 if part=='head' and n==[0,0,1] and z<15:reasons[i]='head_recessed_fur'
 if g in ('fore','hind') and n==[0,1,0] and y==1:reasons[i]='hoof_top'
 if part=='tail' and n==[0,0,1]:reasons[i]='tail_front_fur'
 # Resolve true depth aliases, except intentional mirrored pairs. Keep actual sole and chest/rump main projection.
for ids in by.values():
 c=collections.defaultdict(list)
 for i in ids:c[canon(faces[i])].append(i)
 if len(c)>1:
  keep=min(c,key=lambda k: (0 if k[0].endswith('lower_l') and k[2][1]==0 else 1 if k[0] in ('chest','rump') else 2,k))
  for k,ii in c.items():
   if k==keep:continue
   for i in ii:reasons.setdefault(i,'tail_back_fur' if faces[i]['part']=='tail' else 'leg_step_fur')
# For each canonical surface allocate one rectangle with a 2px extruded gutter.
records={}; remap=[]
for i,reason in sorted(reasons.items()):
 f=faces[i];key=(reason,canon(f));old=np.array(f['uv_px']);lo=old.min(0);hi=old.max(0);w,h=hi-lo;g=group(f['part']);q=np.array(f['grid_vertices']);xx,yy,zz=q.min(0)
 if key not in records:
  # Reuse actual neutral textures from correct anatomical height, not eyes/nostrils or soles.
  if reason=='hoof_top':
   sx,sy,sw,sh=slots[g]['bottom']['rect_px']; tile=base[sy:sy+sh,sx:sx+sw]
  elif reason=='leg_step_fur':
   sx,sy,sw,sh=slots[g]['left']['rect_px']; py=int(sy+(10-yy)*layout['texels_per_grid_cell'][g]);py=min(sy+sh-h,max(sy,py));tile=base[py:py+h,sx:sx+w]
  elif reason.startswith('tail'):
   sx,sy,sw,sh=slots['body']['back']['rect_px'];tile=base[sy+sh-2*h:sy+sh-h,sx+4:sx+4+w]
  else:
   sx,sy,sw,sh=slots['head']['front']['rect_px'];py=int(lo[1]); # neutral cheek at outermost left of front rectangle, corresponding height
   tile=base[py:py+h,sx:sx+w]
   # at cheek itself original x projection could intersect nose only on tip; this sample is outside the nose.
  tile=np.array(Image.fromarray(tile).resize((int(w),int(h)),Image.Resampling.BILINEAR)); found=None
  for Y in range(2,SZ-h-2):
   for X in range(2,SZ-w-2):
    if not occ[Y-2:Y+h+2,X-2:X+w+2].any():found=(X,Y);break
   if found:break
  assert found is not None
  X,Y=found;occ[Y-2:Y+h+2,X-2:X+w+2]=True;runtime[Y-2:Y+h+2,X-2:X+w+2]=np.pad(tile,((2,2),(2,2),(0,0)),mode='edge');records[key]=(X,Y)
 X,Y=records[key];new=old-lo+[X,Y];f['uv_px']=new.tolist();f['uv']=(new/SZ).tolist();remap.append({'face':i,'reason':reason,'old':old.tolist(),'new':new.tolist()})
# Validate no unintended overlaps, including depth aliases, and no changes to geometry/skin weights.
actual=collections.defaultdict(list)
for i,f in enumerate(faces):
 assert {k:v for k,v in f.items() if k not in ('uv','uv_px')}=={k:v for k,v in original['faces'][i].items() if k not in ('uv','uv_px')}
 a=np.array(f['uv_px']);l=a.min(0);h=a.max(0);assert np.all(l>=0) and np.all(h<=SZ)
 for y in range(l[1],h[1]):
  for x in range(l[0],h[0]):actual[x,y].append(i)
assert all(len({canon(faces[i]) for i in ii})==1 for ii in actual.values()),'unexpected shared texel'
(P/'skinned_mesh.json').write_text(json.dumps(mesh,separators=(',',':')));Image.fromarray(runtime).save(P/'skin_runtime_256.png');(P/'runtime_uv_patches.json').write_text(json.dumps(remap,indent=1))
# Rendering code from V04, copied into local package at build time.
from render_uv import render,raster,ft
import render_uv
render_uv.UV=np.array([f['uv_px'] for f in faces],float)
R,T=rig.pose_fk({},0);rest,normal=rig.world_pose(np.array(R),np.array(T));assert np.allclose(rest,rig.V)
# Close-ups centered on the head; whole model views in same orthographic projection.
def close(view,tex):
 return render(rest-np.array([0,9,9]),normal,view,tex,w=440,h=300,scale=29)
A=Image.new('RGB',(1360,1000),'#20282b');d=ImageDraw.Draw(A);d.text((20,12),'TAMU / V05 — UV yüzey kontrolü',font=ft(27,True),fill='#efe8da')
for i,(label,view) in enumerate([('Sol yan',[-1,0,0]),('Ön çapraz',[1,.16,1]),('Sağ yan',[1,0,0])]):
 x=10+i*450;d.text((x+10,57),label,font=ft(19,True),fill='#e0e2d9');A.paste(close(view,runtime),(x,85))
poses=[('Tam model',rest,normal,[1,.35,1]),('Arka çapraz',rest,normal,[-1,.3,-1]),('Ön',rest,normal,[0,.1,1])]
for label,mode,t in [('Yürüyüş','walk',1.7),('Otlanma','graze',2.)]:
 R,T,*_=rig.motion(t,mode);w,n=rig.world_pose(R,T);poses.append((label,w,n,[1,.35,1]))
_,_,w,n,*_=death.pose(2.1);poses.append(('Ölüm',w,n,[1,.35,1]))
for i,(label,w,n,view) in enumerate(poses):
 x=10+i%3*450;y=390+i//3*300;d.text((x+10,y+5),label,font=ft(19,True),fill='#e0e2d9');A.paste(render(w,n,view,runtime,w=440,h=270,scale=10),(x,y+30))
A.save(P/'skin_preview.png')
metrics={'authoring_islands':5,'authoring_size':1024,'runtime_size':256,'faces':len(faces),'derived_patches':len(records),'remapped_faces':len(remap),'unintended_uv_texel_aliases':0,'geometry_weights_unchanged':True,'reasons':dict(collections.Counter(reasons.values())),'godot_verified':False};(P/'uv_metrics.json').write_text(json.dumps(metrics,indent=2));print(metrics)
