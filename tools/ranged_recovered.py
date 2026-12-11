"""Recovered final bow/spear pose commands from the approved O01 conversation.
Not a byte-identical copy of the deleted original. Pose-only: no new mechanic.
Mo' Bends MIT (Iwo Plaza 2017), e672a1e82656b8c78f708ae2c829ef5b29079763.
Bow source easing: bow_offarm_left b5ea411faf6346f5890e31d619ae30e856750e61.
"""
from tools_actions import *
from sword_actions import dir3, quatmat
from scipy.interpolate import PchipInterpolator
from collections import Counter
ROLL=np.array([-.3419887,-.2772528,-.2137902,-.1544862,-.1020375,-.0587757,-.0265551,-.0067006,0.])
SHOTS=[('bow',3.2),('spear',2.1)]
def segment(a,b,r,c,tag):
 a=np.asarray(a);b=np.asarray(b);y=norm(b-a);x=norm(np.cross(y,[0,0,1] if abs(y[2])<.9 else [1,0,0]));z=np.cross(x,y);return box((a+b)/2,[r,np.linalg.norm(b-a)/2,r],np.stack([x,y,z],axis=1),c,tag)
def arrow(origin,direction,spear=False):
 d=norm(direction);o=np.asarray(origin);length=1.03 if spear else .69;r=.016 if spear else .008
 out=[segment(o,o+d*length,r,(117,81,46),'projectile')]
 side=norm(np.cross(d,[0,1,0]));up=norm(np.cross(side,d));tip=o+d*(length+.10 if spear else length+.055);base=o+d*(length-.10 if spear else length-.035);w=.055 if spear else .021
 v=np.array([base+side*w,base+up*w*.38,base-side*w,base-up*w*.38,tip]);tr=np.array([[0,1,4],[1,2,4],[2,3,4],[3,0,4],[0,2,1],[0,3,2]])
 out.append((v,tr,np.array([167,181,184],np.uint8),'tip'))
 if not spear:
  for k in [side,up]:
   v=np.array([o+d*.035,o+d*.15,o+d*.075+k*.036,o+d*.035-k*.036]);out.append((v,np.array([[0,1,2],[0,3,1]]),np.array([207,185,127],np.uint8),'fletch'))
 return out

def bow_pose(a,t,project=True):
 idle(a);raise_amt=quint((t-.10)/.40)*(1-quint((t-2.23)/.65));draw=quint((t-.70)/.53);release=quint((t-1.55)/.075);hold=draw*(1-release)
 yaw=3*raise_amt;pitch=2+3*raise_amt;roll=-2*raise_amt
 a.rig.rot[1]=euler(pitch,yaw,roll);a.rig.rot[2]=euler(-pitch*.5,-76*raise_amt-yaw*.3,0)
 feet=np.array([[-.125,.15,.08],[.125,.15,-.08]]);er,angles=set_legs(a,feet,.586-.024*raise_amt,-.018*raise_amt,-.018*hold)
 m,p=a.rig.matrices();left=p[3]+np.array([-.07-.03*raise_amt,-.22+.19*raise_amt,.28+.055*raise_amt]);lp,e1=arm_ik(a,0,left)
 aim=norm(np.array([-.988,0,.154]));up=norm(np.array([0,1.,0])-aim*np.dot([0,1.,0],aim));tilt=-.28*(1-raise_amt);up=norm(up*cos(tilt)+aim*sin(tilt));aim=norm(aim-up*np.dot(aim,up))
 nock=lp-aim*(.45+.11*draw)+up*.08
 right_idle=p[9]+np.array([.04,-.30,.16]);engage=quint((t-.40)/.30)*(1-quint((t-1.74)/.44));pull=quint((t-1.55)/.18)*(1-quint((t-1.88)/.30));right=right_idle*(1-engage)+nock*engage+np.array([.10,.03,-.025])*pull
 rollsource=float(np.interp(raise_amt*8,np.arange(9),ROLL));right[0]+=(-rollsource)*.026*(1-engage)
 rp,e2=arm_ik(a,1,right);props=[];bowpts=[]
 for h in np.linspace(-.34,.34,9):
  z=-.095*(abs(h)/.34)**1.7-.045*hold*(abs(h)/.34)**1.5;bowpts.append(lp+up*h+aim*z)
 for k in range(8):props.append(segment(bowpts[k],bowpts[k+1],.019 if k in (2,3,4,5) else .014,(142,96,50),'bow_grip' if k in (2,3,4,5) else 'bow_limb'))
 rest=lp-aim*.15+up*.08
 if t<.70:string_center=rest*(1-engage)+rp*engage
 elif t<1.55:string_center=rp
 else:string_center=rest+(nock-rest)*(1-release)
 for end in (bowpts[0],bowpts[-1]):props.append(segment(end,string_center,.004,(220,205,168),'string'))
 if .58<=t<1.55:props+=arrow(string_center,aim)
 if project and 1.55<=t<2.10:
  s=bow_pose(A(),1.549999,False);props+=arrow(s['nock']+s['aim']*(t-1.55)*4.0,s['aim'])
 return dict(props=props,err=max(er,e1,e2),nock=string_center,aim=aim,contacts=[True,True],grips=[lp,rp])

KEY=[(0,[.19,-.21,.18,20,68,4,8,0,.58,-.02]),(.20,[.19,-.21,.18,20,68,4,8,0,.58,-.02]),(.43,[.27,.055,.09,10,35,-4,23,-3,.56,-.05]),(.62,[.24,.16,.035,5,7,-9,32,-5,.551,-.065]),(.72,[.24,.16,.035,5,7,-9,32,-5,.551,-.065]),(.91,[.19,.105,.25,0,4,14,-14,2,.526,.095]),(1.04,[.17,-.08,.27,-10,-12,20,-25,4,.53,.10]),(1.35,[.19,-.21,.23,20,40,8,-8,1,.552,.025]),(1.80,[.19,-.21,.18,20,68,4,8,0,.58,-.02])]
PATH=PchipInterpolator([t for t,_ in KEY],[v for _,v in KEY],axis=0)
def spear_grip(a,desired,axis):
 _,p=a.rig.matrices();sh=p[9];delta=desired-sh;desired=sh+delta*min(1.,.355/max(np.linalg.norm(delta),1e-9));delta=desired-sh;proj=delta-axis*np.dot(delta,axis);fallback=np.array([.30,-.8,.15]);fallback-=axis*np.dot(fallback,axis)
 down=norm(proj+.085*norm(fallback)+np.array([0.,max(0.,delta[1])*5.0,0.])-axis*max(0.,delta[1])*5.0*axis[1]);wrist=desired-down*.085;d=wrist-sh;r=np.clip(np.linalg.norm(d),.027,.324);n=norm(d)
 pole=-(down-n*np.dot(down,n));out=np.array([.85,-.6,-.2]);out=norm(out-n*np.dot(out,n));pole=norm(pole+.23*out)
 along=(.175**2-.15**2+r*r)/(2*r);el=n*along+pole*sqrt(max(0,.175**2-along**2));fore=n*r-el
 up=Q(V.DOWN,V(*norm(el)));lo=Q(V.DOWN,V(*norm(fore)));parent=a.rig.rot[0]*a.rig.rot[1];a.rig.rot[9]=parent.inverse()*up;a.rig.rot[10]=up.inverse()*lo
 Y=-down;X=norm(axis-Y*np.dot(Y,axis));Z=norm(np.cross(X,Y));Y=norm(np.cross(Z,X));a.rig.rot[11]=lo.inverse()*quatmat(np.stack([X,Y,Z],axis=1));m,p=a.rig.matrices();palm=p[11]+m[11]@np.array([0,-.085,0]);return palm,float(np.linalg.norm(palm-desired)),float(math.degrees(math.acos(np.clip(np.dot(norm(fore),down),-1,1))))
def spear_pose(a,t,project=True):
 idle(a);x,y,z,az,el,pitch,yaw,roll,hy,hz=PATH(min(t,1.8));a.rig.rot[1]=euler(pitch,yaw,roll);a.rig.rot[2]=euler(-pitch*.6,-yaw*.70,-roll*.4);feet=np.array([[-.125,.15,.09],[.125,.15,-.095]]);contacts=[True,True]
 if .72<t<.91:
  u=(t-.72)/.19;feet[0,2]+=.19*quint(u);feet[0,1]+=.055*sin(PI*u)**2;contacts[0]=False
 elif .91<=t<=1.28:feet[0,2]+=.19
 elif 1.28<t<1.7:
  u=(t-1.28)/.42;feet[0,2]+=.19*(1-quint(u));feet[0,1]+=.05*sin(PI*u)**2;contacts[0]=False
 err,angles=set_legs(a,feet,hy,hz,0.);m,p=a.rig.matrices();axis=dir3(az,el);palm,ge,wa=spear_grip(a,p[9]+[x,y,z],axis)
 wind=curve(t,[(0,[0]),(.62,[1]),(1.04,[-1]),(1.8,[0])])[0];a.rig.rot[3]=euler(-20-18*wind,0,-15-9*abs(wind));a.rig.rot[4]=euler(-25-10*abs(wind));o=palm-axis*.27;props=[]
 if t<.91:props=arrow(o,axis,True)
 if project and .91<=t<1.22:
  s=spear_pose(A(),.91,False);props=arrow(s['nock']+s['aim']*(t-.91)*4.8,s['aim'],True)
 return dict(props=props,err=max(err,ge),contacts=contacts,nock=o,aim=axis,grips=[palm],wrist=wa)
T=M.tris;C=M.v[T].mean(1);parts=[T[M.tri_part==j] for j in range(6)];arms=[T[(M.tri_part==j)&(C[:,1]<1.00)] for j in [2,3]];legs=[T[(M.tri_part==j)&(C[:,1]<.35)] for j in [4,5]]
non_grip=T[(M.tri_part!=3)|(C[:,1]>.775)]
def audit(kind,dur,fpss=(30,60,120)):
 results=[];fn=bow_pose if kind=='bow' else spear_pose
 for fps in fpss:
  a=A();bad=Counter();prev=None;maxerr=sole=slide=0.
  for i in range(round(dur*fps)+1):
   t=i/fps;s=fn(a,t);v,m,p=M.skin(a);hw=hv@m[2].T+p[2];checks={'legs':pairs(v[parts[4]],v[parts[5]]),'arms':pairs(v[parts[2]],v[parts[3]]),'arm_legs':pairs(v[ARMS],v[LEGM])}
   if kind=='spear':
    for j in range(2):
     checks[f'arm{j}_torso']=pairs(v[arms[j]],v[parts[1]]);checks[f'arm{j}_head']=pairs(v[parts[j+2]],v[parts[0]]);checks[f'leg{j}_torso']=pairs(v[legs[j]],v[parts[1]]);checks[f'arm{j}_hair']=pairs(v[parts[j+2]],hw[ht])
   for vv,tr,c,tag in s['props']:
    test=non_grip if kind=='spear' and tag=='projectile' and t<.985 else T
    if kind=='bow':test=T[M.tri_part!=2] if tag=='bow_grip' else T[(M.tri_part!=2)&(M.tri_part!=3)] if tag in ('string','projectile','fletch') else T
    checks['prop']=checks.get('prop',0)+pairs(vv[tr],v[test]);checks['hair']=checks.get('hair',0)+pairs(vv[tr],hw[ht])
   for k,n in checks.items():
    if n:bad[k]+=1
   maxerr=max(maxerr,s['err']);sole=max(sole,max([abs(v[M.part==j,1].min()) for j in [4,5] if s['contacts'][j-4]] or [0.]))
   if prev:slide=max(slide,max([np.linalg.norm(p[[8,14]][j]-prev[0][j]) for j in range(2) if s['contacts'][j] and prev[1][j]] or [0.]))
   prev=(p[[8,14]].copy(),s['contacts'])
  rep=dict(kind=kind,fps=fps,frames=round(dur*fps)+1,bad=dict(bad),error=maxerr,sole=sole,slide=slide);results.append(rep);print('RANGED_RECOVERY_AUDIT',rep,flush=True)
 return results
