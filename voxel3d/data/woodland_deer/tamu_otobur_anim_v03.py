"""TAMU V03 local locomotion laboratory, original retarget/IK implementation.
Reference: Alex's Mobs ModelGazelle (1.20), separate walk/gallop, opposing
neck/head sway, ear and tail gestures. SWEM foal file inspected for articulated
chain layout only (all rights reserved); no SWEM keyframe data copied.
No third-party model, skin or animation file included. Not Godot runtime.
"""
import json, math, subprocess
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from numba import njit
P=Path(__file__).parent
D=json.loads((P/'voxel_source.json').read_text()); B=D['bones']; parts=D['parts']
# In the reference, forelegs belong to the body, NOT the rotating chest.
for s in 'lr': B['fore_upper_'+s]['parent']='torso'
names=list(B); idx={n:i for i,n in enumerate(names)}; piv=np.array([B[n]['pivot_grid'] for n in names],float)
parents=[idx[B[n]['parent']] if B[n]['parent'] else -1 for n in names]
def rx(t):
 c,s=math.cos(t),math.sin(t);return np.array([[1,0,0],[0,c,-s],[0,s,c]])
def ry(t):
 c,s=math.cos(t),math.sin(t);return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def smooth(t):t=np.clip(t,0,1);return t*t*(3-2*t)
# Source rest cells unchanged. Per-cell exposed faces retain the existing placeholder skin.
faces=[]; colors=[]; normals=[]; ids=[]
owners={tuple(c):idx[n] for n,cl in parts.items() for c in cl}
from itertools import product
vertex_cache={}
def vertex_weights(v):
 key=tuple(v)
 if key not in vertex_cache:
  counts={}
  for d in product((-1,0),repeat=3):
   k=owners.get(tuple(v[i]+d[i] for i in range(3)))
   if k is not None:counts[k]=counts.get(k,0)+1
  vertex_cache[key]=counts
 return vertex_cache[key]
weights=[]; bind=[]
for n,cl in parts.items():
 cells={tuple(c) for c in cl}
 for c in sorted(cells):
  x,y,z=c
  for a in range(3):
   for s in (-1,1):
    nb=list(c);nb[a]+=s
    if tuple(nb) in owners:continue
    u,v=[i for i in range(3) if i!=a];q=[]
    for du,dv in [(0,0),(1,0),(1,1),(0,1)]:
     p=list(c);p[a]+=s>0;p[u]+=du;p[v]+=dv;q.append(p)
    col=[136,100,70]
    if n.startswith(('fore_lower','hind_lower')):col=[112,83,60] if y>0 else [49,44,39]
    if n=='head':
     if z>=12 and y<=19:col=[190,163,123]
     if z==14 and a==2 and s==1 and y==19:col=[48,40,34]
     if a==0 and y==20 and z==11:col=[35,31,28]
    if n=='neck' and a==2 and s==1 and y<=16:col=[185,157,118]
    if n in ('torso','chest','rump') and y==10:col=[171,145,109]
    if n.startswith('ear') and a==2 and s==1:col=[172,133,104]
    if n=='tail' and a==2 and s==-1:col=[177,152,117]
    no=np.zeros(3);no[a]=s
    faces.append(np.array(q)-piv[idx[n]]);colors.append(col);normals.append(no);ids.append(idx[n])
    weights.append([vertex_weights(v) for v in q]);bind.append(q)
F=np.array(faces); C=np.array(colors); N=np.array(normals); ids=np.array(ids)
V=np.asarray(bind,float); WI=np.zeros((len(V),4,8),int); WW=np.zeros((len(V),4,8),float)
for f,q in enumerate(weights):
 for vi,ws in enumerate(q):
  for k,(bone,w) in enumerate(ws.items()):WI[f,vi,k]=bone;WW[f,vi,k]=w/sum(ws.values())
assert np.allclose(WW.sum(axis=2),1)
OFF=V[:,:,None,:]-piv[WI]
@njit(cache=True)
def raster(im, depth, pts, cols):
 h,w=depth.shape
 for i in range(len(pts)):
  for k in range(2):
   a=pts[i,0];b=pts[i,k+1];c=pts[i,k+2]
   den=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
   if abs(den)<1e-7:continue
   for y in range(max(0,int(math.floor(min(a[1],b[1],c[1])))),min(h,int(math.ceil(max(a[1],b[1],c[1])))+1)):
    for x in range(max(0,int(math.floor(min(a[0],b[0],c[0])))),min(w,int(math.ceil(max(a[0],b[0],c[0])))+1)):
     u=((b[1]-c[1])*(x+.5-c[0])+(c[0]-b[0])*(y+.5-c[1]))/den
     v=((c[1]-a[1])*(x+.5-c[0])+(a[0]-c[0])*(y+.5-c[1]))/den
     if u>=-1e-6 and v>=-1e-6 and u+v<=1.000001:
      z=u*a[2]+v*b[2]+(1-u-v)*c[2]
      if z>depth[y,x]:depth[y,x]=z;im[y,x]=cols[i]
W,H=640,360
font='/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';bold='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
def view_render(world,norm,view,travel=0.):
 view=np.array(view,float);view/=np.linalg.norm(view);right=np.cross([0,1,0],view);right/=np.linalg.norm(right);up=np.cross(view,right)
 # Fixed orthographic size and camera; no motion hidden through camera or floor compensation.
 center=np.array([.5,11,2]);p=world-center
 scale=8.6;coords=np.stack([160+p@right*scale,180-p@up*scale,p@view],axis=-1)
 visible=norm@view>1e-8;light=np.array([-.3,.85,.45]);light/=np.linalg.norm(light)
 shade=np.clip(.82+.29*(norm@light),.48,1.12)
 cols=np.clip(C*shade[:,None],0,255).astype(np.uint8)
 im=np.full((300,320,3),[43,52,55],np.uint8);dep=np.full((300,320),-1e9)
 # Ground line only in side view; all motion displayed relative to fixed zero plane.
 if abs(view[1])<1e-8:
  yy=int(180+11*scale);im[yy:yy+1,15:305]=[99,108,104]
  for k in range(-30,60):
   xx=round(160+(-k*4+travel+2)*scale)
   if 15<=xx<305:im[yy:yy+5,xx:xx+1]=[125,137,128]
 raster(im,dep,coords[visible],cols[visible]);return Image.fromarray(im)
def world_pose(R,T):
 w=np.sum((np.einsum('fvkij,fvkj->fvki',R[WI],OFF)+T[WI])*WW[:,:,:,None],axis=2)
 nn=np.cross(w[:,1]-w[:,0],w[:,3]-w[:,0]); nn*=np.where(np.sum(np.cross(V[:,1]-V[:,0],V[:,3]-V[:,0])*N,axis=1)>0,1,-1)[:,None];nn/=np.maximum(np.linalg.norm(nn,axis=1,keepdims=True),1e-9)
 return w,nn

def rz(t):
 c,s=math.cos(t),math.sin(t);return np.array([[c,-s,0],[s,c,0],[0,0,1]])
LEGS=[(k,s) for k in ('fore','hind') for s in ('l','r')]
LOW={k:np.array([c for c in parts[k]]) for k in parts if 'lower' in k}
# local y/z planar solution. Keep authored rest bend direction, preserve bone lengths.
def solve_leg(R,T,k,s,foot,tilt):
 a,b,c=[idx[f'{k}_{part}_{s}'] for part in ('upper','middle','lower')]
 j=parents[a]; origin=T[j]+R[j]@(piv[a]-piv[j]);
 v1=piv[b]-piv[a];v2=piv[c]-piv[b];
 sole=np.array([piv[c,0],0,6.5 if k=='fore' else -5.5])-piv[c]
 rlow=rx(tilt)
 # exact ground clearance for the complete lower foot voxel geometry, not only pivot
 cells=LOW[names[c]]; corners=(cells[:,None,:]+np.array([[x,y,z] for x in (0,1) for y in (0,1) for z in (0,1)])[None,:,:]-piv[c]).reshape(-1,3)
 local_min=(corners@rlow.T)[:,1].min()
 end=np.array([origin[0],foot[0]-local_min,foot[1]-(rlow@sole)[2]])
 target=end-origin;d=np.linalg.norm(target[1:]);L1=np.linalg.norm(v1[1:]);L2=np.linalg.norm(v2[1:]);dc=np.clip(d,abs(L1-L2)+1e-5,L1+L2-1e-5)
 theta=math.atan2(target[2],target[1]); beta=math.acos(np.clip((L1*L1+dc*dc-L2*L2)/(2*L1*dc),-1,1)); cross=v1[1]*v2[2]-v1[2]*v2[1]
 aa=theta-math.copysign(beta,cross); r1=rx(aa-math.atan2(v1[2],v1[1])); joint=origin+r1@v1
 end=origin+target*(dc/max(d,1e-8)); vv=end-joint; r2=rx(math.atan2(vv[2],vv[1])-math.atan2(v2[2],v2[1]));
 R[a],T[a]=r1,origin;R[b],T[b]=r2,joint;R[c],T[c]=rlow,joint+r2@v2
 return abs(d-dc)

# World-space stance anchors, anticipation at takeoff and gradual deceleration.
# All distances below are in authored 5 cm grid cells.
GAITS={
 'walk':(1.10,.70,6.0,1.05,[0,.5,.75,.25],.85,.8),
 'trot':(.70,.55,12.4,1.6,[0,.5,.5,0],1.0,1.6),
 'run':(.56,.40,23.0,2.35,[0,.08,.50,.58],1.25,3.0),
}
DURATION=4.0

def ramp_integral(x):
 # Integral of smoothstep on [0,1], extended by constant endpoint speeds.
 if x<=0:return 0.
 if x>=1:return x-.5
 return x**3-.5*x**4

def travel(t,speed):
 return speed*.60*(ramp_integral((t-.40)/.60)-ramp_integral((t-2.65)/.60))

def amplitude(t):return float(smooth((t-.4)/.60)*smooth((3.25-t)/.60))

def pose_fk(A,lift):
 R=[];T=[]
 for i,n in enumerate(names):
  x,y,z=A.get(n,(0,0,0));local=rx(x)@ry(y)@rz(z);j=parents[i];off=piv[i]-(piv[j] if j>=0 else 0)
  R.append(R[j]@local if j>=0 else local);T.append(T[j]+R[j]@off if j>=0 else off+np.array([0,lift,0]))
 return R,T

def motion(t,mode):
 A={}; H={}; lift=0.; pitch=0.; root_z=0.
 if mode in GAITS:
  period,duty,speed,peak,offsets,drop,pitch_deg=GAITS[mode]
  amp=amplitude(t);q=t/period;phase=math.tau*q;root_z=travel(t,speed)
  pitch=amp*math.radians(pitch_deg)*math.cos(phase)
  # Keep head stabilized rather than allowing its motion to accumulate with chest pitch.
  neck=-amp*math.radians({'walk':4,'trot':6,'run':9}[mode])*math.cos(phase-1)
  A['neck']=(neck,0,0);A['head']=(-neck*.8-pitch*.7,0,0)
  support_amp=float(smooth((t-.08)/.60)*smooth((3.9-t)/.65));lift=-drop*support_amp + .10*amp*math.sin(phase*2)
  for (k,s),o in zip(LEGS,offsets):
   raw=q+o;u=raw-math.floor(raw);begin=(math.floor(raw)-o)*period
   end=begin+duty*period;next_start=begin+period
   z0=6.5 if k=='fore' else -5.5
   a=z0+(travel(begin,speed)+travel(end,speed))*.5
   b=z0+(travel(next_start,speed)+travel(next_start+duty*period,speed))*.5
   if u<duty:
    z=a;y=0.;tilt=0.;stance=True
   else:
    f=(u-duty)/(1-duty);move=b-a;z=a+move*float(smooth(f));strength=min(1.,abs(move)/max(.001,speed*period*.8));
    # zero velocity at touchdown and liftoff; no foot clipping while the toe pitches
    y=peak*strength*math.sin(math.pi*f)**2
    tilt=math.radians((-13 if k=='fore' else -10)*math.sin(math.tau*f)*math.sin(math.pi*f))*strength
    stance=abs(move)<1e-8
   H[k,s]=(np.array([y,z-root_z]),tilt,stance,z)
 elif mode=='graze':
  e=float(smooth((t-.3)/.65)*smooth((3.7-t)/.7));lift=-2.85*e;pitch=.28*e
  A['chest']=(.43*e,0,0);A['neck']=(.85*e,0,0);A['head']=(.48*e+.028*e*math.sin(t*12),0,0)
 elif mode=='idle':
  A['neck']=(.025*math.sin(t*2),.07*math.sin(t*1.7),0);A['head']=(-.02*math.sin(t*2),.10*math.sin(t*1.7),0)
 for s,sg in [('l',-1),('r',1)]:A['ear_'+s]=(0,.055*sg*math.sin(t*5),.075*sg*math.sin(t*4+.5))
 A['tail']=(0,.09*math.sin(t*4),.07*math.sin(t*3));A['torso']=(pitch,0,0)
 R,T=pose_fk(A,lift);clamps=[];contacts=[]
 for k,s in LEGS:
  z0=6.5 if k=='fore' else -5.5
  f,tilt,stance,anchor=H.get((k,s),(np.array([0.,z0]),0.,True,z0))
  clamps.append(solve_leg(R,T,k,s,f,tilt));contacts.append((k,s,stance,anchor,f[0]))
 return np.array(R),np.array(T),clamps,contacts,root_z

# Exact bottom-face corners from rest voxel mesh; front muzzle only.
sole_masks={}
for k,s in LEGS:
 b=idx[k+'_lower_'+s];sole_masks[k,s]=(ids==b)&np.all(V[:,:,1]==0,axis=1)
 assert sole_masks[k,s].any()
muzzle=(ids[:,None]==idx['head'])&(V[:,:,2]>=14)&(V[:,:,1]<=19)

MODES=['walk','trot','run','graze']
def measure(fps=60,render=False):
 metrics={};duration=DURATION*len(MODES)
 if render:
  out=P/'tamu_otobur_anim_v03.mp4';proc=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r',str(fps),'-i','-','-c:v','libx264','-crf','19','-pix_fmt','yuv420p','-movflags','+faststart',str(out)],stdin=subprocess.PIPE)
 prev={}
 for frame in range(round(fps*duration)):
  t=frame/fps;mode=MODES[min(len(MODES)-1,int(t//DURATION))];q=t%DURATION
  R,T,clamps,contacts,root_z=motion(q,mode);world,norm=world_pose(R,T)
  m=metrics.setdefault(mode,{'max_reach_error_cm':0.,'max_stance_height_cm':0.,'max_stance_anchor_error_cm':0.,'max_stance_frame_slide_cm':0.,'min_hoof_cm':100.,'min_muzzle_cm':100.,'min_mesh_cm':100.,'flight_frames':0,'min_cross_leg_gap_cm':100.,'min_same_side_gap_cm':100.})
  m['max_reach_error_cm']=max(m['max_reach_error_cm'],max(clamps)*5)
  m['min_mesh_cm']=min(m['min_mesh_cm'],float(world[:,:,1].min())*5)
  m['min_muzzle_cm']=min(m['min_muzzle_cm'],float(world[:,:,1][muzzle].min())*5)
  if not any(c[2] for c in contacts):m['flight_frames']+=1
  for k,s,stance,anchor,y in contacts:
   b=idx[k+'_lower_'+s];foot=world[sole_masks[k,s]].reshape(-1,3);h=float(foot[:,1].min())*5;z=float(foot[:,2].mean())+root_z
   m['min_hoof_cm']=min(m['min_hoof_cm'],h)
   if stance:
    m['max_stance_height_cm']=max(m['max_stance_height_cm'],abs(h))
    m['max_stance_anchor_error_cm']=max(m['max_stance_anchor_error_cm'],abs(z-anchor)*5)
    if (mode,k,s) in prev and prev[mode,k,s][0]:m['max_stance_frame_slide_cm']=max(m['max_stance_frame_slide_cm'],abs(z-prev[mode,k,s][1])*5)
   prev[mode,k,s]=(stance,z)
  for k in ('fore','hind'):
   l=world[np.isin(ids,[idx[k+'_'+part+'_l'] for part in ('upper','middle','lower')])];r=world[np.isin(ids,[idx[k+'_'+part+'_r'] for part in ('upper','middle','lower')])];m['min_cross_leg_gap_cm']=min(m['min_cross_leg_gap_cm'],(r[:,:,0].min()-l[:,:,0].max())*5)
  for s in 'lr':
   f=world[np.isin(ids,[idx['fore_'+part+'_'+s] for part in ('upper','middle','lower')])];h=world[np.isin(ids,[idx['hind_'+part+'_'+s] for part in ('upper','middle','lower')])];m['min_same_side_gap_cm']=min(m['min_same_side_gap_cm'],(f[:,:,2].min()-h[:,:,2].max())*5)
  for i,j in enumerate(parents):
   if j>=0:assert abs(np.linalg.norm(T[i]-T[j])-np.linalg.norm(piv[i]-piv[j]))<1e-6
  if render:
   im=Image.new('RGB',(W,H),'#20282b');im.paste(view_render(world,norm,[1,0,0],root_z),(0,40));im.paste(view_render(world,norm,[1,.48,.8],root_z),(320,40));d=ImageDraw.Draw(im)
   label={'walk':'YÜRÜYÜŞ / dört vuruş','trot':'TIRIS / çapraz çiftler','run':'KOŞU / galop','graze':'OTLANMA / ağız teması'}[mode]
   d.text((14,8),label,font=ImageFont.truetype(bold,19),fill='#eee9dd');d.text((12,341),'YAN / hareketli zemin',font=ImageFont.truetype(font,12),fill='#c9d3ca');d.text((332,341),'İZOMETRİK',font=ImageFont.truetype(font,12),fill='#c9d3ca');d.text((508,341),'V03 / yerel test',font=ImageFont.truetype(font,12),fill='#c9d3ca')
   if frame in [int((i*4+x)*fps) for i in range(4) for x in (1.25,1.65,2.05)]:im.save(P/f'tamu_v03_frame_{frame}.png')
   proc.stdin.write(np.asarray(im).tobytes())
 if render:proc.stdin.close();assert proc.wait()==0
 return metrics
if __name__=='__main__':
 import sys
 fps=60 if '--render' in sys.argv else 30
 metrics=measure(fps,'--render' in sys.argv);print(json.dumps(metrics,indent=2));(P/'tamu_otobur_anim_v03_metrics.json').write_text(json.dumps({'fps':fps,'metrics':metrics},indent=2))
