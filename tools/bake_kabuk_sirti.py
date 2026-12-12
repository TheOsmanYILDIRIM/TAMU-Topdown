#!/usr/bin/env python3
"""Bake approved Python poses to a shared half-float vertex animation texture.
No external mesh or animation format. Native ArrayMesh uses original UV and triangle ownership.
"""
import argparse,hashlib,importlib.util,json,sys,tempfile,zipfile
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parents[1]

def load(directory,name):
 sys.path.insert(0,str(directory)); spec=importlib.util.spec_from_file_location(name,directory/'animate.py'); m=importlib.util.module_from_spec(spec);sys.modules[name]=m;spec.loader.exec_module(m);sys.path.pop(0);return m

def bake(root,out):
 with tempfile.TemporaryDirectory() as d:
  p=Path(d); mods=[]
  for i,filename in enumerate(['animation_v02.zip','death_v01.zip','death_v02.zip']):
   dest=p/str(i);dest.mkdir();
   with zipfile.ZipFile(root/filename) as z:
    for n in z.namelist():
     assert Path(n).name==n; (dest/n).write_bytes(z.read(n))
   mods.append(load(dest,'kabuk_anim_'+str(i)))
  A,B,C=mods
  assert np.array_equal(A.V,B.V) and np.array_equal(A.V,C.V) and np.array_equal(A.UV,B.UV) and np.array_equal(A.UV,C.UV)
  assert np.array_equal(A.TEX,B.TEX) and np.array_equal(A.TEX,C.TEX)
  sys.modules['animate']=C;spec=importlib.util.spec_from_file_location('death_v02',p/'2/death_v02.py');D=importlib.util.module_from_spec(spec);spec.loader.exec_module(D)
  # Turn-in-place is a separate, procedural gait. During stance the entire
  # sole counter-rotates around the root, not just its centre. It is rigid at
  # the bottom; the same taper is used on touching upper/lower vertices.
  turn_period=.72; turn_duty=.62; turn_speed=1.0
  phases=[0.,.5,.75,.25]
  leg_faces=[np.flatnonzero(np.char.startswith(A.OWNER,name+'_')) for name in A.legs]
  sole_masks=[A.V[ids,:,1]<1.e-8 for ids in leg_faces]
  def turn(t,sign):
   q=A.pose('idle',0.)[0].copy(); flags=[]
   for ids,phase,name in zip(leg_faces,phases,A.legs):
    phase=(t/turn_period+phase)%1.; stance=phase<turn_duty
    if stance:
     theta=-sign*turn_speed*turn_period*(phase-turn_duty*.5); lift=0.
    else:
     f=(phase-turn_duty)/(1-turn_duty)
     theta=sign*turn_speed*turn_period*(-turn_duty*.5+turn_duty*A.smooth(f)-(1-turn_duty)*(2*f**3-3*f**2+f))
     lift=.66*A.swing(f)
    v=q[ids]; weight=1-A.smooth((A.V[ids,:,1]-2.5)/5.5)
    rotated=v@A.ry(theta).T
    q[ids]=v+(rotated-v)*weight[...,None];q[ids,:,1]+=lift*weight
    flags.append(stance)
   return q,[{'stance':flag} for flag in flags],0.
  # Dedicated single-riser choreography. Each foot has its own planted
  # endpoint, lifts before the vertical face and lands after clearing it.
  # All arithmetic here is OFFLINE; runtime samples the existing GPU atlas.
  step_span=1.15; step_speed=.8; step_duration=2*step_span/step_speed
  step_stride=.30
  feet=[]
  for ids,mask in zip(leg_faces,sole_masks):
   v=A.V[ids][mask]*.05
   feet.append((.5*(v.min(axis=0)+v.max(axis=0)),.5*(v.max(axis=0)-v.min(axis=0))))
  def step_pose(t,down):
   progress=-step_span+step_speed*t
   contacts=[]
   def floor(z): return .2 if (z<0 if down else z>=0) else 0.
   def support(z,extent): return max(floor(z-extent[2]),floor(z+extent[2]))
   for i,(sole,extent) in enumerate(feet):
    phase=(progress+sole[2]+step_stride*.5)/step_stride
    n=np.floor(phase);u=phase-n
    f=float(A.smooth((u-(.25+(.02 if i%2 else -.02)))/.50))
    z=n*step_stride-step_stride*.5;end=z+step_stride
    g,h=support(z,extent),support(end,extent);top=max(g,h)+.025
    p=z+(end-z)*A.smooth((f-.25)/.5)
    y=g+(top-g)*A.smooth(f/.25) if f<.25 else top+(h-top)*A.smooth((f-.75)/.25) if f>.75 else top
    contacts.append((p,y,g+(h-g)*f,f<=1e-8 or f>=1-1e-8))
   # Weight follows the actual fore/hind soles. Do not lift the whole
   # model onto the high tread while rear feet are still on the low one.
   loads=np.array([c[2]+.85*(c[1]-c[2]) for c in contacts])
   fore=loads[:2].mean();hind=loads[2:].mean()
   pitch=-np.arctan2(fore-hind,.75)*1.1
   shift_z=.5*np.mean([c[0]-progress-foot[0][2] for c,foot in zip(contacts,feet)])
   R=A.rx(pitch);pivot=np.array([0,.45,0])
   shift=np.array([0,loads.mean(),shift_z])
   v=A.V*.05
   body=(v-pivot)@R.T+pivot+shift
   q=body.copy()
   for i,(ids,(sole,extent),c) in enumerate(zip(leg_faces,feet,contacts)):
    src=v[ids];delta=np.array([0,c[1],c[0]-progress-sole[2]])
    # The original continuous leg surface is deformed from the sole to
    # its own torso attachment. No separation at upper/lower seam.
    w=A.smooth((src[:,:,1]-.20)/.20)[...,None]
    q[ids]=(src+delta)*(1-w)+body[ids]*w
   # A descending tail trails the hind feet. Keep its tip off the upper
   # tread until the complete silhouette has cleared the edge.
   if down:
    tail_ids=np.flatnonzero(np.char.startswith(A.OWNER,'tail') | (A.OWNER=='armor_tail'))
    q[tail_ids,:,1]+=.06*A.smooth((-v[tail_ids,:,2]-.64)/.25)*A.smooth((progress-.15)/.35)*A.smooth((1.2-progress)/.15)
   return q/.05,[{"stance":c[3]} for c in contacts],step_speed
  # Source mesh verification, including shin and tail vertices (not only
  # sole points). This work is strictly offline and uses the approved mesh.
  terrain_pen=0.; terrain_edge_ratio=[10.,0.]
  for down in [False,True]:
   for t in np.linspace(0,step_duration,481):
    q=step_pose(t,down)[0]*.05
    progress_m=-step_span+step_speed*t
    floor=np.where((q[:,:,2]+progress_m<0) if down else (q[:,:,2]+progress_m>=0),.2,0.)
    terrain_pen=max(terrain_pen,float(np.max(floor-q[:,:,1])))
    for ids in leg_faces:
     original=np.linalg.norm(A.V[ids]*.05-np.roll(A.V[ids]*.05,1,axis=1),axis=-1)
     current=np.linalg.norm(q[ids]-np.roll(q[ids],1,axis=1),axis=-1)
     ratio=current[original>1.e-8]/original[original>1.e-8]
     terrain_edge_ratio=[min(terrain_edge_ratio[0],float(ratio.min())),max(terrain_edge_ratio[1],float(ratio.max()))]
  assert terrain_pen<.005,terrain_pen
  print('KABUK_TERRAIN_SOURCE_METRICS',terrain_pen,terrain_edge_ratio)
  # Measure the true sole motion, not the guide joints. No ground contact
  # slides in the continuous authored turns; GPU interpolation is tested later.
  turn_slip=0.; turn_min=0.; turn_clearance=100.; turn_ratio=[10.,0.]
  for sign in [-1,1]:
   prev=None;flags=None
   for t in np.linspace(0,turn_period*2,481):
    q,info,_=turn(t,sign); world=q@A.ry(sign*turn_speed*t).T
    for i,(ids,mask) in enumerate(zip(leg_faces,sole_masks)):
     if prev is not None and flags[i] and info[i]['stance']:
      turn_slip=max(turn_slip,float(np.max(np.linalg.norm((world[ids][mask]-prev[ids][mask])*.05,axis=-1))))
    turn_min=min(turn_min,float(q[:,:,1].min())*.05)
    for i,j in [(0,1),(2,3)]: turn_clearance=min(turn_clearance,float(q[leg_faces[j],:,0].min()-q[leg_faces[i],:,0].max())*.05)
    for ids in leg_faces:
     original=np.linalg.norm(A.V[ids]-np.roll(A.V[ids],1,axis=1),axis=-1); current=np.linalg.norm(q[ids]-np.roll(q[ids],1,axis=1),axis=-1)
     ratio=current[original>1.e-8]/original[original>1.e-8];turn_ratio=[min(turn_ratio[0],float(ratio.min())),max(turn_ratio[1],float(ratio.max()))]
    prev=world;flags=[x['stance'] for x in info]
  assert turn_slip<1e-6 and turn_min>=-1e-8 and turn_clearance>.12 and turn_ratio[0]>.55 and turn_ratio[1]<1.5,(turn_slip,turn_min,turn_clearance,turn_ratio)
  # dedup positions only when semantic part and exact resting vertex match
  keys={};indices=[];representatives=[]
  for i,(owner,v) in enumerate(zip(np.repeat(A.OWNER,3),A.V.reshape(-1,3))):
   key=(str(owner),*v.tolist());idx=keys.get(key)
   if idx is None:idx=len(keys);keys[key]=idx;representatives.append(i)
   indices.append(idx)
  inds=np.array(indices); reps=np.array(representatives);n=len(reps);faces=len(A.V);width=1024;rows=(n+faces+width-1)//width
  sole_indices=[np.unique(inds.reshape(-1,3)[ids][mask]) for ids,mask in zip(leg_faces,sole_masks)]
  foot_centres=[]; foot_support=[]
  parts=sorted(set(str(x) for x in A.OWNER if x.startswith('armor'))); assert len(parts)==14
  plate=np.array([parts.index(str(x))+1 if str(x) in parts else 0 for x in A.OWNER]);
  specs=[('idle',3.,True,0.,lambda t:A.pose('idle',t)),('walk',.86,True,.45,lambda t:A.pose('walk',t)),('trot',.55,True,.8,lambda t:A.pose('trot',t)),('charge',.39,True,1.25,lambda t:A.pose('charge',t)),('graze',4.1,False,0.,lambda t:A.pose('graze',t)),('threat',3.2,False,0.,lambda t:A.pose('threat',t)),('death_side',1.8,False,0.,lambda t:B.pose('death',t)),('death_collapse',1.8,False,0.,D.pose),('turn_left',turn_period,True,turn_speed,lambda t:turn(t,-1)),('turn_right',turn_period,True,turn_speed,lambda t:turn(t,1)),('step_up',step_duration,False,step_speed,lambda t:step_pose(t,False)),('step_down',step_duration,False,step_speed,lambda t:step_pose(t,True))]
  # idle has noncommensurate sinusoidal channels, so use a longer loop with a seam blend at runtime.
  chunks=[];clips={};max_error=0.;min_y=0.;max_quant=0.
  for mode,duration,loop,speed,pose in specs:
   count=round(duration*30)+1;start=len(chunks);clips[mode]={'start':start,'count':count,'duration':duration,'loop':loop,'speed':speed}
   for t in np.linspace(0,duration,count):
    result=pose(t);q=np.asarray(result[0],dtype=np.float64)*.05;flat=q.reshape(-1,3);pos=flat[reps];err=np.max(np.abs(pos[inds]-flat));max_error=max(max_error,float(err));assert err<1e-8,(mode,t,err)
    foot_centres.append([pos[ids].mean(axis=0).tolist() for ids in sole_indices])
    foot_support.append([bool(x["stance"]) for x in result[1]] if mode not in ("death_side","death_collapse") else [False]*4)
    norm=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);norm/=np.maximum(1e-10,np.linalg.norm(norm,axis=1))[:,None]
    frame=np.zeros((rows*width,4),dtype='<f2');frame[:n,:3]=pos;frame[n:n+faces,:3]=norm
    max_quant=max(max_quant,float(np.abs(frame[:n,:3].astype(float)-pos).max()));min_y=min(min_y,float(pos[:,1].min()));assert np.isfinite(frame).all();chunks.append(frame.tobytes())
  # Flat surface mesh: original vertex order; Godot index winding reversed on load.
  metadata={'version':1,'terrain_half_span':step_span,'terrain_penetration_mm':terrain_pen*1000,'terrain_edge_ratio':terrain_edge_ratio,'width':width,'rows':rows,'height':len(chunks)*rows,'position_count':n,'triangles':faces,'clips':clips,'plates':parts,'indices':inds.tolist(),'uv':(A.UV.reshape(-1,2)/256).tolist(),'tint':A.TINT.tolist(),'plate':plate.tolist(),'rest':(A.V.reshape(-1,3)*.05).tolist(),'max_quant_error_mm':max_quant*1000,'max_dedup_error_mm':max_error*1000,'min_y_mm':min_y*1000,'turn_sole_slide_mm':turn_slip*1000,'turn_min_clearance_mm':turn_clearance*1000,'turn_edge_ratio':turn_ratio,'sole_indices':[ids.tolist() for ids in sole_indices],'foot_centres':foot_centres,'foot_support':foot_support}
  assert metadata['height']<=4096 and max_quant<.001 and min_y>-1e-6
  out.parent.mkdir(parents=True,exist_ok=True)
  with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
   for name,content in [('manifest.json',json.dumps(metadata,separators=(',',':')).encode()),('frames.rgba16f',b''.join(chunks)),('skin.webp',(p/'0/approved_runtime_skin_256.webp').read_bytes())]:
    info=zipfile.ZipInfo(name,(2026,12,11,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,content,compresslevel=6)
  print('KABUK_BAKE_OK',len(chunks),n,faces,rows,metadata['height'],out.stat().st_size,metadata['max_quant_error_mm'])
if __name__=='__main__':
 a=argparse.ArgumentParser();a.add_argument('--source',type=Path,default=ROOT/'tools/kabuk_sirti');a.add_argument('--output',type=Path,default=ROOT/'voxel3d/data/kabuk_sirti_animation.zip');x=a.parse_args();bake(x.source,x.output)
