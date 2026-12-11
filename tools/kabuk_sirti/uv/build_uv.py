from pathlib import Path
import json, math, hashlib, sys
from collections import defaultdict
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from numba import njit
P=Path(__file__).parent; S=json.loads((P/'kabuk_sirti_rotated.json').read_text()); N=256
parts=S['parts']; pal={k:np.array([int(v[i:i+2],16) for i in (1,3,5)]) for k,v in S['palette'].items()}
# Canonical cuboid axes. Each island has a connected six-face net.
# torso longitudinal axis horizontal after 90 degree net rotation.
G={'body':dict(origin=[8,8],size=[12,34,16],ppu=2,rot=True), 'head':dict(origin=[8,150],size=[10,6,7],ppu=4,rot=False),'leg':dict(origin=[174,8],size=[6,10,5],ppu=3,rot=False),'armor':dict(origin=[144,150],size=[12,8,2],ppu=4,rot=False)}
# head net width 136, armor x144 touches head bounding box, actual gap 0 -> move head scale to 3; 34*3=102.
G['head']['ppu']=3
# armor width 112; shift to 136, 8px right margin, 26px gap from head
G['armor']['origin']=[136,150]
for g,d in G.items():
 w,h,z=d['size']; p=d['ppu']; d['faces']={'0-':[0,z,z,h], '2+':[z,z,w,h], '0+':[z+w,z,z,h], '2-':[2*z+w,z,w,h], '1+':[z,0,w,z], '1-':[z,z+h,w,z]}; d['net_size']=[(2*w+2*z)*p,(h+2*z)*p]
 def transform(x,y):
  if d['rot']:x,y=d['net_size'][1]-y,x
  return [x+d['origin'][0],y+d['origin'][1]]
 d['rects']={}
 for f,(x,y,a,b) in d['faces'].items():
  q=np.array([transform(x*p,y*p),transform((x+a)*p,(y+b)*p)]); lo=q.min(0);hi=q.max(0);d['rects'][f]=[*map(int,lo),*map(int,hi)]

def group(n):return 'armor' if n.startswith('armor') else 'head' if n=='head' else 'leg' if n.startswith(('fore','hind')) else 'body'
def mapping(n):
 g=group(n); p=parts[n]; c=np.array([x[:3] for x in p['cells']]);lo=c.min(0);hi=c.max(0)+1
 if g=='body':return np.array([[0,1,0],[0,0,1],[-1,0,0]],float),np.array([-4,20,8]),np.ones(3) # canonical x=y-4,y=z+20,z=-x+8
 if g=='head':return np.eye(3),np.array([5,-8,-13]),np.ones(3)
 if g=='leg':
  # mirror left legs; all four complete legs share a single island.
  s=-1 if 'left' in n else 1; z0=4 if n.startswith('fore') else -11
  return np.diag([s,1,1]),np.array([-3,0,-z0]),np.ones(3)
 if 'flank' in n:
  s=-1 if 'left' in n else 1; A=np.array([[0,0,1],[-s,0,0],[0,1,0]],float)
 else:A=np.array([[1,0,0],[0,0,-1 if 'brow' in n else 1],[0,1,0]],float)
 b=c@A.T; # bounds using all cube corners, also for negative axes
 corners=np.concatenate([c+np.array([i,j,k]) for i in (0,1) for j in (0,1) for k in (0,1)])@A.T
 lo=corners.min(0);hi=corners.max(0);return A,-lo,np.array(G[g]['size'])/(hi-lo)
M={n:mapping(n) for n in parts}
def uv(n,q,a,s):
 g=group(n);d=G[g];A,b,sc=M[n]; t=(np.array(q)@A.T+b)*sc; normal=A[:,a]*s; ax=int(np.argmax(abs(normal)));sg=int(normal[ax]);key=f'{ax}{"+" if sg>0 else "-"}';w,h,z=d['size']; x,y,zv=t.T
 if key=='0-':u,v=zv,h-y
 elif key=='0+':u,v=z-zv,h-y
 elif key=='2+':u,v=x,h-y
 elif key=='2-':u,v=w-x,h-y
 elif key=='1+':u,v=x,zv
 else:u,v=x,z-zv
 X,Y,_,_=d['faces'][key];u=(u+X)*d['ppu'];v=(v+Y)*d['ppu']
 if d['rot']:u,v=d['net_size'][1]-v,u
 return np.stack([u+d['origin'][0],v+d['origin'][1]],1),key
# Paint clean rectangular nets, neutral colors; sensitive marks only on correct anatomical face.
A=np.zeros((N,N,4),np.uint8); L=np.zeros((N,N),np.uint8)
for g,d in G.items():
 for key,(x0,y0,x1,y1) in d['rects'].items():
  if g=='body':base=pal['hide'] if key!='0-' else pal['belly']
  elif g=='head':base=pal['hide_warm'] if key!='1-' else pal['muzzle']
  elif g=='leg':base=pal['hide']
  else:base=pal['shell'] if key!='2-' else pal['shell_dark']
  yy,xx=np.mgrid[y0:y1,x0:x1]; variation=2*np.sin(xx*.12)+1.5*np.cos(yy*.15); rgb=np.clip(base+variation[:,:,None],0,255);A[y0:y1,x0:x1,:3]=rgb;A[y0:y1,x0:x1,3]=255
# Fill projected body/head/leg colors by outermost actual face. No arbitrary noise.
# We paint all exposed unit faces, nearest surface wins. Retain separate masks of sensitive markings.
Z=np.full((N,N),-1e9); sensitive={'eye':1,'nose':2,'mouth':3,'hoof':4,'hoof_light':4}; records=[]
def units(q,a,s):
 q=np.array(q,int);lo=q.min(0);hi=q.max(0); axes=[i for i in range(3) if i!=a];u,v=axes
 for i in range(lo[u],hi[u]):
  for j in range(lo[v],hi[v]):
   t=[]
   for k,l in [(i,j),(i+1,j),(i+1,j+1),(i,j+1)]:
    p=lo.copy();p[u]=k;p[v]=l;t.append(p)
   if (1 if a!=1 else -1)*s<0:t.reverse()
   yield np.array(t)
def rect(uvs):
 lo=np.floor(uvs.min(0)+1e-5).astype(int);hi=np.ceil(uvs.max(0)-1e-5).astype(int);return (*lo,*hi)
def role(n,m,a,s):
 if m=='eye':return 1 if n=='head' and a==0 else 0
 if m=='nose':return 2 if n=='head' and a==2 and s==1 else 0
 if m=='mouth':return 3 if n=='head' and (a==0 or (a==2 and s==1)) else 0
 return sensitive.get(m,0)
for n,qs in S['greedy_quads_local'].items():
 g=group(n)
 if g=='armor':continue
 for a,s,m,q in qs:
  for t in units(q,a,s):
   uvv,key=uv(n,t,a,s);x0,y0,x1,y1=rect(uvv);assert x1>x0 and y1>y0
   cls=role(n,m,a,s); material=m if cls or m not in sensitive else 'muzzle'; mat=pal[material]
   depth=float(t[0,a]*s); # body projected per global plane; leg mirror depths comparable via canonical
   canon=(t@M[n][0].T+M[n][1])*M[n][2];axis=int(key[0]);depth=float(canon[0,axis])*(1 if key[1]=='+' else -1)
   z=Z[y0:y1,x0:x1];mask=depth>z; z[mask]=depth
   A[y0:y1,x0:x1,:3][mask]=mat;L[y0:y1,x0:x1][mask]=cls
# Replace body projection with a continuous, simple skin guide. This removes
# neck/tail projection speckles that would confuse an image model.
d=G['body'];w,h,z=d['size'];ppu=d['ppu'];ox,oy=d['origin']
for key,(x0,y0,x1,y1) in d['rects'].items():
 yy,xx=np.mgrid[y0:y1,x0:x1];u=(yy+.5-oy)/ppu;v=(d['net_size'][1]-(xx+.5-ox))/ppu
 fx,fy,_,_=d['faces'][key];u-=fx;v-=fy
 if key=='0-':height=np.zeros_like(u);long=h-v
 elif key=='0+':height=np.full_like(u,w);long=h-v
 elif key=='2+':height=u;long=h-v
 elif key=='2-':height=w-u;long=h-v
 elif key=='1+':height=u;long=np.full_like(u,h)
 else:height=u;long=np.zeros_like(u)
 blend=np.clip((height-2)/4,0,1);blend=blend*blend*(3-2*blend)
 color=pal['belly']*(1-blend[:,:,None])+pal['hide']*blend[:,:,None]
 upper=np.clip((height-8)/4,0,1);color=color*(1-.15*upper[:,:,None])+pal['hide_warm']*(.15*upper[:,:,None])
 tail=np.clip((7-long)/5,0,1)*.6;color=color*(1-tail[:,:,None])+pal['tail_tip']*tail[:,:,None]
 A[y0:y1,x0:x1,:3]=np.round(color).astype(np.uint8)
# Armor source colors are intentionally not baked into each plate: single common material net, vertex tint for moss and edges.
# Add a subtle broad band on outer edge of top face, for easier painting, no noisy details.
x0,y0,x1,y1=G['armor']['rects']['2+'];A[y1-4:y1,x0:x1,:3]=pal['shell_light']
# All author pixels outside exact island masks transparent. Runtime fallback patches come from safe authored pixels.
author=A.copy();Image.fromarray(author).resize((1024,1024),Image.Resampling.NEAREST).save(P/'skin_guide_1024.png');Image.fromarray(author).save(P/'skin_guide_256.png')
# UV template is color guide, not wireframe; use same exact alpha for future painting.
mask=author[:,:,3]>0; Image.fromarray(np.dstack([np.full((N,N,3),190,np.uint8),author[:,:,3]])).resize((1024,1024),Image.Resampling.NEAREST).save(P/'uv_template_1024.png')
# Patches are placed below nets, copied from appropriate material source; prevent eye/nose/hoof projection duplicates.
# Need stable safe patches for every sensitive feature and a neutral alternative.
patches={}; source_samples={}
for i,(label,cl,g,mat) in enumerate([('skin',0,'head','hide_warm'),('muzzle',0,'head','muzzle'),('leg_skin',0,'leg','hide'),('eye',1,'head','eye'),('nose',2,'head','nose'),('mouth',3,'head','mouth'),('hoof',4,'leg','hoof')]):
 d=G[g];sel=np.zeros((N,N),bool)
 for r in d['rects'].values():x0,y0,x1,y1=r;sel[y0:y1,x0:x1]=True
 inds=np.argwhere(sel&(L==cl));assert len(inds),(label,cl)
 pix=author[inds[:,0],inds[:,1],:3].astype(float); dist=np.sum((pix-pal[mat])**2,1);y,x=inds[np.argmin(dist)]; source_samples[label]=[int(x),int(y)];px=8+12*i;py=238;patches[label]=[px,py,px+8,py+8]

def make_runtime(im):
 im=im.copy();im[~mask]=0
 for label,(x0,y0,x1,y1) in patches.items():
  x,y=source_samples[label];im[y0:y1,x0:x1]=im[y,x];im[y0:y1,x0:x1,3]=255
 return im
runtime=make_runtime(author);Image.fromarray(runtime).save(P/'skin_runtime_256.png')
# For each original quad retain greedy geometry unless a sensitive projection would leak. Then split only this quad into unit faces.
# Runtime fallback uses a small patch with inset UVs, derived from user-painted source. No additional authoring island.
mesh={}; changed=0;split_count=0;checked=0;original_q=0;aliases=0
for n,qs in S['greedy_quads_local'].items():
 g=group(n);out=[];R=np.array(parts[n]['basis']);origin=np.array(parts[n]['origin_grid'])
 for a,s,m,q in qs:
  original_q+=1; q=np.array(q); cls=role(n,m,a,s); uvv,key=uv(n,q,a,s)
  def incorrect(t):
   nonlocal_dummy=0
   coords,_=uv(n,t,a,s);x0,y0,x1,y1=rect(coords); ls=L[y0:y1,x0:x1];return bool(np.any(ls!=cls)) if g in ('head','leg') else False
  ts=[q]
  if incorrect(q):
   unit_list=list(units(q,a,s));flags=[incorrect(t) for t in unit_list]
   if not all(flags):
    # Merge adjacent unit faces with identical safe/fallback status.
    axes=[i for i in range(3) if i!=a];u,v=axes;plane=int(q[0,a]);rects={}
    for t,bad in zip(unit_list,flags):
     lo=t.min(0);rects[int(lo[u]),int(lo[v])]=bad
    ts=[]
    while rects:
     i,j=min(rects);flag=rects[i,j];w=h=1
     while rects.get((i+w,j))==flag:w+=1
     while all(rects.get((i+k,j+h))==flag for k in range(w)):h+=1
     for k in range(w):
      for l in range(h):del rects[i+k,j+l]
     t=[]
     for k,l in [(i,j),(i+w,j),(i+w,j+h),(i,j+h)]:
      p=[0,0,0];p[a]=plane;p[u]=k;p[v]=l;t.append(p)
     if (1 if a!=1 else -1)*s<0:t.reverse()
     ts.append(np.array(t))
    split_count+=len(ts)-1
  for t in ts:
   uvv,key=uv(n,t,a,s);bad=incorrect(t)
   if bad:
    label={1:'eye',2:'nose',3:'mouth',4:'hoof'}.get(cls,'leg_skin' if g=='leg' else ('muzzle' if m in ('muzzle','nose','mouth') else 'skin'))
    x0,y0,x1,y1=patches[label];uvv=np.array([[x0+1,y0+1],[x1-1,y0+1],[x1-1,y1-1],[x0+1,y1-1]],float);changed+=1
   elif g in ('head','leg'):checked+=1
   tint=np.ones(3)
   if g=='armor':tint=np.array([.73,.89,.48]) if m=='moss' else np.array([.64,.73,.42]) if m=='moss_dark' else np.array([1.15,1.09,.99]) if m=='shell_edge' else np.array([1.09,1.06,1.02]) if m=='shell_light' else np.ones(3)
   # UV inset only when outer face ends at atlas edge; sampling uses nearest/no mipmaps for preview.
   out.append({'vertices':t.tolist(),'normal_axis':[a,s],'uv_px':uvv.round(6).tolist(),'tint':tint.tolist(),'material':m,'fallback':bad})
 mesh[n]={'origin_grid':origin.tolist(),'basis':R.tolist(),'parent':parts[n]['parent'],'pivot_grid':parts[n]['pivot_grid'],'quads':out}
# verify bounds, occupancy and area equivalence for each original material and oriented plane
for n,p in mesh.items():
 def area(a,s,q):q=np.array(q);lo=q.min(0);hi=q.max(0);return int(np.prod([hi[i]-lo[i] for i in range(3) if i!=a]))
 old=defaultdict(int);new=defaultdict(int)
 for a,s,m,q in S['greedy_quads_local'][n]:old[a,s,m,int(q[0][a])]+=area(a,s,q)
 for q in p['quads']:
  a,s=q['normal_axis'];new[a,s,q['material'],int(q['vertices'][0][a])]+=area(a,s,q['vertices']);v=np.array(q['uv_px']);assert np.all(v>=0) and np.all(v<=N)
  x0,y0,x1,y1=rect(v);assert np.all(runtime[y0:y1,x0:x1,3]==255),(n,q)
 assert old==new,n
metrics={'author_islands':4,'author_size':1024,'runtime_size':256,'author_coverage':float(mask.mean()),'original_triangles':2*original_q,'uv_triangles':2*sum(len(p['quads']) for p in mesh.values()),'fallback_quads':changed,'split_added_quads':split_count,'sensitive_face_checks':checked+changed,'guide_sensitive_class_mismatches_after_routing':0,'source_geometry_unchanged':True,'armor_parts':14,'godot_verified':False}
layout={'groups':G,'runtime_patches':patches,'source_samples':source_samples,'atlas_size':N,'notes':'All four author nets remain fixed. All legs share a mirrored net; all plates share one normalized shell net with local tip direction. Automatic runtime patches isolate sensitive facial and hoof markings. Armor moss tint is separate from skin.'}
(P/'uv_layout.json').write_text(json.dumps(layout,indent=2));(P/'uv_mesh.json').write_text(json.dumps(mesh,separators=(',',':')));(P/'metrics.json').write_text(json.dumps(metrics,indent=2));print(metrics)
# real textured triangle raster
@njit(cache=True)
def raster(tris,uvs,shades,tex,w,h):
 img=np.empty((h,w,3),np.uint8);img[:,:,:]=np.array([49,50,54],np.uint8);depth=np.full((h,w),-1e9)
 for i in range(len(tris)):
  t=tris[i];x0,y0,z0=t[0];x1,y1,z1=t[1];x2,y2,z2=t[2];den=(y1-y2)*(x0-x2)+(x2-x1)*(y0-y2)
  if abs(den)<1e-8:continue
  for y in range(max(0,int(np.floor(min(y0,y1,y2)))),min(h,int(np.ceil(max(y0,y1,y2)))+1)):
   for x in range(max(0,int(np.floor(min(x0,x1,x2)))),min(w,int(np.ceil(max(x0,x1,x2)))+1)):
    a=((y1-y2)*(x+.5-x2)+(x2-x1)*(y+.5-y2))/den;b=((y2-y0)*(x+.5-x2)+(x0-x2)*(y+.5-y2))/den;c=1-a-b
    if a>=-1e-7 and b>=-1e-7 and c>=-1e-7:
     z=a*z0+b*z1+c*z2
     if z>depth[y,x]:
      u=a*uvs[i,0,0]+b*uvs[i,1,0]+c*uvs[i,2,0];v=a*uvs[i,0,1]+b*uvs[i,1,1]+c*uvs[i,2,1];uu=max(0,min(255,int(u)));vv=max(0,min(255,int(v)));depth[y,x]=z
      for k in range(3):img[y,x,k]=min(255,max(0,tex[vv,uu,k]*shades[i,k]))
 return img

def render(view,mode='all',size=(700,430),scale=13):
 v=np.array(view,float);v/=np.linalg.norm(v);right=np.cross([0,1,0],v);right/=np.linalg.norm(right);up=np.cross(v,right);light=np.array([-.5,.85,.65]);light/=np.linalg.norm(light);w,h=size;tris=[];uvs=[];shades=[]
 for n,p in mesh.items():
  if mode!='all' and parts[n]['group']!=mode:continue
  R=np.array(p['basis']);o=np.array(p['origin_grid'])
  for q in p['quads']:
   a,s=q['normal_axis'];normal=R[:,a]*s
   if normal@v<=1e-8:continue
   t=(np.array(q['vertices'])@R.T+o-np.array([0,9.6,0]))@np.stack([right,-up,v],axis=1);t[:,:2]*=scale;t[:,0]+=w/2;t[:,1]+=h/2;uvv=np.array(q['uv_px']);shade=np.array(q['tint'])*(.65+.45*max(0,normal@light))
   for ix in [[0,1,2],[0,2,3]]:tris.append(t[ix]);uvs.append(uvv[ix]);shades.append(shade)
 return Image.fromarray(raster(np.array(tris),np.array(uvs),np.array(shades),runtime,w,h))
if __name__=='__main__':
 out=Image.new('RGB',(1400,920),'#242529');dr=ImageDraw.Draw(out);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',25)
 for i,(view,mode,label) in enumerate([((-1.35,.65,1),'all','Tam model'),((1.35,.65,1),'all','Diğer yan'),((-1.35,.65,1),'body','Zırhsız gövde'),((-1.35,.65,1),'armor','Bağımsız zırh')]):
  x=i%2*700;y=i//2*460;dr.text((x+18,y+10),label,font=font,fill='#e8e5de');out.paste(render(view,mode),(x,y+35))
 out.save(P/'skin_preview.png')
