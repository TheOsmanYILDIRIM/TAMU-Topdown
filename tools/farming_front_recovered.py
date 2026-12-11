"""Recovered from the farming authoring commands in the TAMU conversation.
Not a byte-for-byte recovered original file. Requires the original animation lab.
"""
from tools_actions import *
# Pose-only recovery: the old renderer is not needed for baking.
def segment(a,b,r,c,tag):
    a=np.asarray(a);b=np.asarray(b);y=norm(b-a);x=norm(np.cross(y,[0,0,1] if abs(y[2])<.9 else [1,0,0]));z=np.cross(x,y)
    return box((a+b)/2,[r,np.linalg.norm(b-a)/2,r],np.stack([x,y,z],axis=1),c,tag)
from collections import Counter
import inspect

T=M.tris; C=M.v[T].mean(1); parts=[T[M.tri_part==j] for j in range(6)]
armcore=[T[(M.tri_part==j)&(C[:,1]<1.00)] for j in [2,3]]
legcore=[T[(M.tri_part==j)&(C[:,1]<.35)] for j in [4,5]]
feet=np.array([[-.15,.15,.065],[.15,.15,-.065]])
SHOTS=[('hoe',2.4,'ÇAPALAMA'),('seed',2.5,'EKİM'),('water',2.8,'SULAMA'),('harvest',2.5,'HASAT')]

def hoe_grip(a,target,axis):
    _,p=a.rig.matrices();d=np.asarray(target)-p[9];r=np.clip(np.linalg.norm(d),.087,.397);n=norm(d);upper=.175;lower=.235
    v=norm(n-axis*np.dot(n,axis));c=(r*r+lower*lower-upper*upper)/(2*lower*r);proj=np.dot(n,v);side=norm(np.cross(axis,v));sign=1 if side[0]>0 else -1
    f=norm(v*min(1,c/max(.001,proj))+side*sign*sqrt(max(0,1-(c/max(.001,proj))**2)))
    tangent=norm(f-n*np.dot(f,n));f=norm(n*c+tangent*sqrt(max(0,1-c*c)));el=n*r-f*lower
    up=Q(V.DOWN,V(*norm(el)));lo=Q(V.DOWN,V(*f));parent=a.rig.rot[0]*a.rig.rot[1]
    a.rig.rot[9]=parent.inverse()*up;a.rig.rot[10]=up.inverse()*lo;a.rig.rot[11]=Q()
    m,p=a.rig.matrices();palm=p[11]+m[11]@np.array([0,-.085,0]);axis=norm(axis-f*np.dot(axis,f))
    return palm,float(np.linalg.norm(palm-target)),axis

KNEE_OUT=1.024
SQUAT_Y=.286
SQUAT_Z=-.30
SEED_LEAN=HARVEST_LEAN=60.43
SQUAT_WIDTH=.222
SQUAT_FEET=lambda: np.array([[-SQUAT_WIDTH,.15,.035],[SQUAT_WIDTH,.15,-.035]])
exec(inspect.getsource(set_legs).replace('def set_legs(', 'def squat_legs(').replace(')*.10,0,1.',')*KNEE_OUT,0,1.'))

def pose_farm(a,t,k):
    idle(a);props=[];visual=[];errs=[];grips=[]
    if k=='hoe':
        u=np.clip((t-.12)/1.9,0,1)
        wind=curve(u,[(0,[0]),(.32,[1]),(.43,[1]),(.64,[0]),(1,[0])])[0]
        hit=curve(u,[(0,[0]),(.43,[0]),(.64,[1]),(.76,[.65]),(1,[0])])[0]
        squat=curve(u,[(0,[0]),(.24,[1]),(.76,[1]),(1,[0])])[0]
        a.rig.rot[1]=euler(8+18*squat-9*wind+22*hit,7*wind-5*hit,0)
        a.rig.rot[2]=euler(-9*hit-9*squat,0,0)
        er,angles=set_legs(a,feet,.58-.13*squat-.06*hit,-.02-.075*squat)
        _,p=a.rig.matrices()
        axis=norm(curve(u,[(0,[.58,-.42,.70]),(.32,[.60,.35,.72]),(.43,[.60,.35,.72]),(.64,[-.43,-.80,.42]),(.76,[-.1,-.70,.62]),(1,[.58,-.42,.70])]))
        target=p[9]+curve(u,[(0,[.17,-.24,.19]),(.32,[.25,-.07,.13]),(.43,[.25,-.07,.13]),(.64,[.24,-.17,.18]),(.76,[.23,-.19,.19]),(1,[.17,-.24,.19])])
        mid,e,axis=hoe_grip(a,target,axis);grips.append(mid);errs.append(e)
        a.rig.rot[3]=euler(-12*hit+8*wind,0,-(14+8*hit));a.rig.rot[4]=euler(-14-15*hit)
        x=norm(np.cross(axis,[0,1,0]));z=norm(np.cross(x,axis));basis=np.stack([x,axis,z],1);reach=.622;tail=.035;head=mid+axis*reach
        props=[box(mid+axis*(reach-tail)/2,[.018,(reach+tail)/2,.018],basis,(119,84,47),'shaft'),box(head,[.095,.03,.055],basis,(122,137,134),'blade')]
        label='KALDIR' if .03<u<.43 else 'TOPRAĞI İŞLE' if .43<=u<.77 else 'TOPARLAN'
        if .64<u<.75:
            for j in range(5):
                q=(u-.64)/.11;pos=head+np.array([(j-2)*.04*q,.06*sin(PI*q),(j-2)*.03*q]);visual.append(box(pos,[.009]*3,color=(122,86,52),tag='soil'))
    elif k in ('seed','harvest'):
        amt=curve(t,[(0,[0]),(.18,[0]),(.92,[1]),(1.15,[1]),(1.94,[0]),(2.5,[0])])[0]
        lean=(SEED_LEAN if k=='seed' else HARVEST_LEAN)*amt
        a.rig.rot[1]=euler(lean,-30*amt,-9.88*amt);a.rig.rot[2]=euler(-lean*.52,30*amt,4.94*amt)
        er,angles=squat_legs(a,SQUAT_FEET(),.59+(SQUAT_Y-.59)*amt,SQUAT_Z*amt)
        _,p=a.rig.matrices();target=np.array([.10,.085 if k=='seed' else .18,.48]);sh=p[9]
        natural=sh+np.array([.09,-.29,.10]);tar=natural*(1-amt)+target*amt
        tar=sh+(tar-sh)*min(1,.405/max(1e-9,np.linalg.norm(tar-sh)))
        palm,e=arm_ik(a,1,tar);grips.append(palm);errs.append(e)
        a.rig.rot[3]=euler(-15*amt,0,-(10+13*amt));a.rig.rot[4]=euler(-8-24*amt)
        if k=='seed':
            if t<1.08:props.append(box(palm+[0,-.025,.018],[.017,.012,.017],color=(190,156,85),tag='seed_hand'))
            else:
                q=t-1.08;seed=np.array([.10684633,max(.012,.13459811-4.9*q*q),.45219641]);visual.append(box(seed,[.017,.012,.017],color=(190,156,85),tag='seed'))
            label='ÇÖMEL / TOHUMU YERLEŞTİR' if t<1.08 else 'TOHUM BIRAK / KALK'
        else:
            center=np.array([.10093758,.11289792,.52372736]) if t<1.08 else palm+[0,-.075,.05]
            for j in range(3):
                base=center+[(j-1)*.03,-.10,0];end=center+[(j-1)*.038,.04,0];dest=visual if t<1.08 else props
                dest.append(segment(base,end,.009,(175,153,75),'crop'));dest.append(box(end,[.018,.045,.017],color=(202,174,81),tag='crop'))
            label='ÇÖMEL / ÜRÜNÜ KAVRA' if t<1.08 else 'HASAT / KALK'
    else:
        lift=curve(t,[(0,[0]),(.16,[0]),(.75,[1]),(1.9,[1]),(2.6,[0])])[0]
        tilt=curve(t,[(0,[0]),(.75,[0]),(1.10,[1]),(1.75,[1]),(2.02,[0]),(2.8,[0])])[0]
        a.rig.rot[1]=euler(5+24*lift,0,-2*lift);a.rig.rot[2]=euler(-16*lift,0,0)
        er,angles=set_legs(a,feet,.584-.19*lift,-.02-.09*lift)
        _,p=a.rig.matrices();target=p[9]+[.14,-.27+.10*lift,.17+.17*lift];palm,e=arm_ik(a,1,target);grips.append(palm);errs.append(e)
        a.rig.rot[3]=euler(-8*lift,0,-14);a.rig.rot[4]=euler(-10)
        B=Q(V.RIGHT,math.radians(55*tilt)).mat();c=palm+B@np.array([0,-.32,.08])
        props=[box(c,[.10,.11,.12],B,(101,119,108),'can'),segment(palm+B@np.array([-.10,0,0]),palm+B@np.array([.10,0,0]),.014,(132,151,137),'handle')]
        for s in (-1,1):props.append(segment(palm+B@np.array([s*.10,0,0]),c+B@np.array([s*.10,.10,0]),.014,(132,151,137),'handle'))
        base=c+B@np.array([0,.025,.10]);tip=c+B@np.array([-.29,.115,.34]);props.append(segment(base,tip,.023,(101,119,108),'spout'));props.append(box(tip,[.045,.026,.036],B,(150,160,151),'spout'))
        if tilt>.65:
            for j in range(7):
                q=((t*4+j/7)%1);pos=tip+np.array([.015*sin(j*3),-.72*q*q,.12*q]);pos[1]=max(.012,pos[1]);visual.append(box(pos,[.008,.012,.008],color=(111,174,201),tag='water'))
        label='SULAMA KABINI KALDIR' if t<1 else 'SU DÖK' if t<1.9 else 'TOPARLAN'
    return dict(props=props,visual=visual,err=max(er,*errs),grips=grips,label=label)

def audit(fpss=(30,60,120)):
    results=[]
    for k,dur,_ in SHOTS:
        for fps in fpss:
            a=A();bad=Counter();times={};err=0.;contact=0.;slide=0.;prev=None;minhead=100.
            for i in range(round(dur*fps)+1):
                t=i/fps;s=pose_farm(a,t,k);v,m,p=M.skin(a);hair=hv@m[2].T+p[2];checks={}
                for j in range(2):
                    checks[f'arm{j}_torso']=pairs(v[armcore[j]],v[parts[1]]);checks[f'arm{j}_head']=pairs(v[parts[j+2]],v[parts[0]]);checks[f'arm{j}_hair']=pairs(v[parts[j+2]],hair[ht]);checks[f'leg{j}_torso']=pairs(v[legcore[j]],v[parts[1]])
                checks['legs']=pairs(v[parts[4]],v[parts[5]]);checks['arms']=pairs(v[parts[2]],v[parts[3]]);checks['arm_legs']=pairs(v[ARMS],v[LEGM])
                for vv,tr,c,tag in s['props']:
                    exclude=(M.tri_part==3)&(C[:,1]<=.775) if tag in ('handle','crop','seed_hand') else ((M.tri_part==2)|(M.tri_part==3))&(C[:,1]<=.775) if tag=='shaft' else np.zeros(len(T),bool)
                    checks['prop_'+tag]=checks.get('prop_'+tag,0)+pairs(vv[tr],v[T[~exclude]])+pairs(vv[tr],hair[ht]);checks['floor']=checks.get('floor',0)+int(vv[:,1].min()<-.002)
                    if tag=='blade':minhead=min(minhead,float(vv[:,1].min()))
                for key,val in checks.items():
                    if val:bad[key]+=1;times.setdefault(key,[]).append(round(t,3))
                err=max(err,s['err']);contact=max(contact,max(abs(v[M.part==j,1].min()) for j in (4,5)))
                if prev is not None:slide=max(slide,float(np.linalg.norm(p[[8,14]]-prev,axis=1).max()))
                prev=p[[8,14]].copy()
            rep=dict(kind=k,fps=fps,frames=round(dur*fps)+1,bad=dict(bad),error=err,sole=contact,slide=slide,blade_min=minhead if k=='hoe' else None);results.append(rep);print(rep,{k:(min(v),max(v)) for k,v in times.items()},flush=True)
    (P/'farming_front_recovered_validation.json').write_text(json.dumps(results,indent=2,default=lambda x:x.item()));return results

