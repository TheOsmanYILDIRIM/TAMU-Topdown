"""Original death clip, using unchanged V02 voxel geometry and V03 rig.
Run alongside tamu_otobur_anim_v03.py and tamu_otobur_mod_v02.json.
Local preview only; no Godot runtime changes.
"""
import math,json,subprocess
import numpy as np
from PIL import Image,ImageDraw,ImageFont
import tamu_otobur_anim_v03 as v
P=v.P
FPS=60

def ease(x):return float(v.smooth(x))
def pose(t):
    shock=math.sin(math.pi*ease(t/.24)) if t<.24 else 0.
    c=ease((t-.18)/.72); f=ease((t-.58)/.88); s=ease((t-1.46)/.30); r=ease((t-1.1)/.65)
    A={'torso':(.12*c*(1-.65*f),0,0),'neck':(.12*shock+.38*c-.18*r,0,.08*f),'head':(-.09*shock+.12*c-.20*r,0,-.10*f),'ear_l':(0,0,-.35*c),'ear_r':(0,0,.35*c),'tail':(.19*c,0,0)}
    R,T=v.pose_fk(A,-3.45*c);errors=[]
    for k,side in v.LEGS:
        z=(6.5-1.7*c) if k=='fore' else (-5.5+1.6*c)
        errors.append(v.solve_leg(R,T,k,side,np.array([.25*f if side=='r' else 0.,z]),0.))
    R,T=np.array(R),np.array(T)
    angle=math.radians(91)*f+math.radians(2)*math.sin(math.pi*s)
    rot=v.rz(angle);center=T[v.idx['torso']].copy()
    R=rot@R;T=(T-center)@rot.T+center+np.array([-2.4*f,0,0])
    w,n=v.world_pose(R,T)
    lift=-float(w[:,:,1].min());T[:,1]+=lift;w[:,:,1]+=lift
    return R,T,w,n,errors,angle

def run():
    out=P/'tamu_otobur_death_v01.mp4'
    proc=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','rgb24','-s',f'{v.W}x{v.H}','-r',str(FPS),'-i','-','-c:v','libx264','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',str(out)],stdin=subprocess.PIPE)
    m={'frames':0,'max_ground_penetration_cm':0.,'max_bone_length_error_cm':0.,'max_ik_clamp_cm':0.,'max_final_pose_drift_cm':0.}
    final=None;torso=np.isin(v.ids,[v.idx[x] for x in ['torso','chest','rump']])
    for i in range(300):
        t=i/FPS;R,T,w,n,errors,angle=pose(t)
        m['frames']+=1;m['max_ground_penetration_cm']=max(m['max_ground_penetration_cm'],max(0,-float(w[:,:,1].min())*5));m['max_ik_clamp_cm']=max(m['max_ik_clamp_cm'],max(errors)*5)
        for k,j in enumerate(v.parents):
            if j>=0:m['max_bone_length_error_cm']=max(m['max_bone_length_error_cm'],abs(np.linalg.norm(T[k]-T[j])-np.linalg.norm(v.piv[k]-v.piv[j]))*5)
        if t>=1.8:
            if final is None:final=w.copy()
            m['max_final_pose_drift_cm']=max(m['max_final_pose_drift_cm'],float(np.linalg.norm(w-final,axis=-1).max())*5)
        im=Image.new('RGB',(v.W,v.H),'#20282b');im.paste(v.view_render(w,n,[1,0,0]),(0,40));im.paste(v.view_render(w,n,[1,.48,.8]),(320,40));d=ImageDraw.Draw(im)
        label='ÖLÜM / '+('darbe tepkisi' if t<.24 else 'çöküş' if t<.58 else 'yana devrilme' if t<1.46 else 'yerleşme' if t<1.8 else 'hareketsiz son poz')
        d.text((14,8),label,font=ImageFont.truetype(v.bold,19),fill='#eee9dd');d.text((12,341),'YAN / sabit zemin',font=ImageFont.truetype(v.font,12),fill='#c9d3ca');d.text((332,341),'İZOMETRİK',font=ImageFont.truetype(v.font,12),fill='#c9d3ca')
        if i in [0,22,40,58,76,108,180]:im.save(P/f'tamu_death_frame_{i}.png')
        proc.stdin.write(np.asarray(im).tobytes())
    proc.stdin.close();assert proc.wait()==0
    m['final_roll_deg']=math.degrees(angle);m['final_torso_min_height_cm']=float(w[torso,:,1].min())*5
    assert m['max_bone_length_error_cm']<1e-6 and m['max_ground_penetration_cm']<1e-6 and m['max_final_pose_drift_cm']<1e-6
    (P/'tamu_otobur_death_v01_metrics.json').write_text(json.dumps(m,indent=2));print(m)
if __name__=='__main__':run()
