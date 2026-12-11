from pathlib import Path
import json, math, itertools
from collections import defaultdict,deque
import numpy as np
from PIL import Image,ImageDraw,ImageFont
from numba import njit
P=Path(__file__).parent
old=json.loads((P/'v01_source.json').read_text()); pal=old['palette']; U=old['unit_m']
assert U==.05
colors={k:np.array([int(v[i:i+2],16) for i in (1,3,5)],float) for k,v in pal.items()}
I=np.eye(3); parts={}
for n,p in old['parts'].items():
 if p['group']=='body':parts[n]={**p,'origin_grid':[0,0,0],'basis':I.tolist()}
def rx(d):
 a=math.radians(d);c,s=math.cos(a),math.sin(a);return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def rz(d):
 a=math.radians(d);c,s=math.cos(a),math.sin(a);return np.array([[c,-s,0],[s,c,0],[0,0,1]])
def plate(n,parent,origin,R,cells):
 assert np.allclose(R.T@R,I) and np.isclose(np.linalg.det(R),1)
 parts[n]={'parent':parent,'group':'armor','origin_grid':origin,'pivot_grid':[0,0,0],'basis':R.tolist(),'cells':[[*c,m] for c,m in sorted(cells.items())]}
# Shingles are constructed flat in their own integer lattice, NOT rotated old stairs.
# Dorsal crown: slightly raised shoulder, overlapping rearward shingles.
rows=[(-10.0,14.6,-19,10,7),(-4.5,15.9,-17,12,7),(1.6,17.25,-16,12,8),(7.1,16.05,23,10,7)]
for i,(z,y,pitch,w,length) in enumerate(rows):
 cells={}; start=-length//2; end=start+length
 for zz in range(start,end):
  cut=1 if zz==start else 0
  for x in range(-w//2+cut,w//2-cut):
   cells[x,0,zz]='shell_edge' if zz==start else 'shell'
   if zz>start and abs(x+.5)<w/2-1:
    cells[x,1,zz]='moss' if i in (0,1) and abs(x+.5)<3 and zz>=0 else ('shell_light' if zz==end-1 else 'shell')
 plate(f'armor_dorsal_{i+1:02}','torso',[0,y,z],rx(pitch),cells)
 for side,s in [('left',-1),('right',1)]:
  # left and right independently oriented; local x=0 inner edge, x=7 outer edge
  # use signed local cells rather than reflecting the coordinate basis
  angle=[43,43,47,49][i]; width=[6,7,7,6][i]; length2=[6,6,7,5][i]; a=-length2//2;b=a+length2
  cells={}
  for j in range(width):
   for zz in range(a,b):
    if j==width-1 and zz in (a,b-1):continue
    if j==width-2 and zz==a and i==3:continue
    x=j if s==1 else -j-1
    cells[x,0,zz]='shell_edge' if j>=width-2 else ('moss_dark' if i==1 and j<2 and zz>=0 else 'shell')
    if j<width-2 and zz!=a:cells[x,1,zz]='moss' if i==1 and j<2 else 'shell_light' if j==0 else 'shell'
  # local planes slope outward with a small backward pitch
  origin=[s*4.8,y-.7,z+.35]
  plate(f'armor_flank_{i+1:02}_{side}','torso',origin,rx(pitch*.65)@rz(-s*angle),cells)
# Brow: forward sloping local cells, head remains fixed.
cells={}
for z in range(-3,5):
 for x in range(-5+(1 if z>=3 else 0),5-(1 if z>=3 else 0)):
  cells[x,0,z]='shell_edge' if z>=2 else 'shell_light'
  if z<1 and abs(x+.5)<4:cells[x,1,z]='shell'
plate('armor_brow','head',[0,14.4,14.8],rx(20),cells)
cells={}
for z in range(-4,3):
 for x in range(-3+(1 if z<=-3 else 0),3-(1 if z<=-3 else 0)):
  cells[x,0,z]='shell_edge' if z<=-2 else 'shell'
  if z>=0:cells[x,1,z]='shell_light'
plate('armor_tail','tail_base',[0,10.1,-15.2],rx(-37),cells)
# Greedy quad extraction from each part's original, unscaled local grid.
def greedy(cells):
 pl=defaultdict(set)
 for c,m in cells.items():
  for a in range(3):
   for s in (-1,1):
    q=list(c);q[a]+=s
    if tuple(q) in cells:continue
    u,v=[i for i in range(3) if i!=a];pl[a,s,c[a]+(s>0),m].add((c[u],c[v]))
 out=[]
 for (a,s,h,m),vset in sorted(pl.items()):
  u,v=[i for i in range(3) if i!=a]
  while vset:
   x,y=min(vset);w=d=1
   while (x+w,y) in vset:w+=1
   while all((x+i,y+d) in vset for i in range(w)):d+=1
   for i in range(w):
    for j in range(d):vset.remove((x+i,y+j))
   q=[]
   for i,j in [(x,y),(x+w,y),(x+w,y+d),(x,y+d)]:
    p=[0,0,0];p[a]=h;p[u]=i;p[v]=j;q.append(p)
   if (1 if a!=1 else -1)*s<0:q.reverse()
   out.append([a,s,m,q])
 return out

def mesh(pdict):
 qs=[];ns=[];cs=[];gs=[];names=[];meshes={}
 for n,p in pdict.items():
  R=np.array(p.get('basis',I));o=np.array(p.get('origin_grid',[0,0,0]));c={tuple(c[:3]):c[3] for c in p['cells']};assert len(c)==len(p['cells'])
  # six-face-connected local cells
  seen={next(iter(c))};todo=list(seen)
  for k in todo:
   for a in range(3):
    for s in (-1,1):
     t=list(k);t[a]+=s;t=tuple(t)
     if t in c and t not in seen:seen.add(t);todo.append(t)
  assert len(seen)==len(c),n
  raw=greedy(c);meshes[n]=raw
  for a,s,m,q in raw:
   qs.append(np.array(q)@R.T+o);ns.append(R[:,a]*s);cs.append(colors[m]);gs.append(p['group']);names.append(n)
 return np.array(qs),np.array(ns),np.array(cs),np.array(gs),names,meshes
A=mesh(old['parts']);B=mesh(parts)
for n,p in old['parts'].items():
 if p['group']=='body':assert p['cells']==parts[n]['cells']
@njit(cache=True)
def raster(tris,cols,w,h):
 img=np.empty((h,w,3),np.uint8);img[:,:,:]=np.array([49,50,54],np.uint8);depth=np.full((h,w),-1e9)
 for i in range(len(tris)):
  t=tris[i];x0,y0,z0=t[0];x1,y1,z1=t[1];x2,y2,z2=t[2];den=(y1-y2)*(x0-x2)+(x2-x1)*(y0-y2)
  if abs(den)<1e-8:continue
  for y in range(max(0,int(np.floor(min(y0,y1,y2)))),min(h,int(np.ceil(max(y0,y1,y2)))+1)):
   for x in range(max(0,int(np.floor(min(x0,x1,x2)))),min(w,int(np.ceil(max(x0,x1,x2)))+1)):
    a=((y1-y2)*(x+.5-x2)+(x2-x1)*(y+.5-y2))/den;b=((y2-y0)*(x+.5-x2)+(x0-x2)*(y+.5-y2))/den;c=1-a-b
    if a>=-1e-7 and b>=-1e-7 and c>=-1e-7:
     z=a*z0+b*z1+c*z2
     if z>depth[y,x]:depth[y,x]=z;img[y,x]=cols[i]
 return img
center=np.array([0,9.6,0]);light=np.array([-.5,.85,.65]);light/=np.linalg.norm(light)
def render(M,view,size=(720,450),scale=13,mode='all'):
 q,n,c,g,_,_=M;v=np.array(view,float);v/=np.linalg.norm(v);right=np.cross([0,1,0],v);right/=np.linalg.norm(right);up=np.cross(v,right);mask=(n@v>1e-8)&((g==mode) if mode!='all' else True)
 q=q[mask];n=n[mask];c=c[mask];shade=.65+.45*np.maximum(0,n@light);col=np.clip(c*shade[:,None],0,255).astype(np.uint8)
 w,h=size;pts=(q-center)@np.stack([right,-up,v],axis=1);pts[:,:,:2]*=scale;pts[:,:,0]+=w/2;pts[:,:,1]+=h/2
 tris=pts[:,[[0,1,2],[0,2,3]],:].reshape(-1,3,3);im=Image.fromarray(raster(tris,np.repeat(col,2,axis=0),w,h));return im
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def sheet():
 im=Image.new('RGB',(1440,960),'#242529');d=ImageDraw.Draw(im);d.text((22,14),'KABUK SIRTI  /  V01 → V02',font=ImageFont.truetype(bold,31),fill='#e8e5de')
 for i,(M,view,label) in enumerate([(A,(-1.35,.65,1),'A — Dünya gridinde voxel'),(B,(-1.35,.65,1),'B — Yerel eksenlerde zırh'),(B,(1.25,.48,-1),'B — Arka görünüm'),(B,(1,.58,1),'B — Bağımsız zırh')]):
  x=(i%2)*720;y=56+(i//2)*452;d.text((x+16,y+5),label,font=ImageFont.truetype(bold,23),fill='#e8e5de');im.paste(render(M,view,(704,410),12.5,'armor' if i==3 else 'all'),(x+8,y+35))
 im.save(P/'comparison.png')
if __name__=='__main__':
 sheet()
 render(B,(-1.35,.65,1),(1000,650),19).save(P/'preview.png')
 # same exact geometry and normal lighting in 360 degree orbit
 frames=[render(B,(math.sin(a),.43,math.cos(a)),(640,400),11.9) for a in np.linspace(-.8,2*math.pi-.8,48,endpoint=False)]
 frames[0].save(P/'orbit.gif',save_all=True,append_images=frames[1:],duration=85,loop=0,optimize=True)
 q=B[0];lo=q.min((0,1));hi=q.max((0,1));metrics={'unit_m':U,'body_cells_unchanged':True,'body_voxels':sum(len(p['cells']) for p in parts.values() if p['group']=='body'),'armor_voxels':sum(len(p['cells']) for p in parts.values() if p['group']=='armor'),'armor_parts':14,'triangles_v01':2*len(A[0]),'triangles_v02':2*len(q),'dimensions_m':((hi-lo)*U).round(4).tolist(),'rigid_transforms_verified':True,'local_cells_connected':True,'intentional_shingle_overlap':True,'runtime_verified':False}
 print(metrics)
 (P/'kabuk_sirti_rotated.json').write_text(json.dumps({'id':'kabuk_sirti','version':2,'unit_m':U,'forward':'+Z','palette':pal,'parts':parts,'greedy_quads_local':B[-1],'metrics':metrics},separators=(',',':')))
 (P/'metrics.json').write_text(json.dumps(metrics,indent=2))
