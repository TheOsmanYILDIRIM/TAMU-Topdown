"""O01 defense reconstruction using the canonical work rig/weighted mesh. +Z forward."""
from work_actions import *
DUR={'block':2.25,'parry':1.65,'hit':1.2,'death':2.65}
SHOTS=list(DUR.items())
def sample_defense(kind,t):
    a=Pose();t=float(np.clip(t,0,DUR[kind]));feet=np.array([[-.125,.15,.065],[.125,.15,-.065]]);props=[];errors=[];planted=[True,True]
    if kind in ('block','parry'):
        amt=path(t,[(0,0),(.32,1),(DUR[kind]-.38,1),(DUR[kind],0)]).item()
        shock=path(t,[(0,0),(.55,0),(.65,1),(.83,.12),(1.03,0)]).item() if kind=='block' else 0.
        sweep=path(t,[(0,0),(.43,0),(.63,-1),(.78,1),(1.03,0)]).item() if kind=='parry' else 0.
        errors+=a.legs(feet,.586-.062*amt-.025*shock,-.035*amt-.035*shock)
        a.q[1]=rot(8*amt-10*shock,-12*amt+22*sweep,4*shock);a.q[2]=rot(-5*amt,10*amt-17*sweep)
        m,p=a.matrices();left=mix(p[3]+[-.055,-.33,.08],[-.35+.04*sweep,.96-.035*shock,.25-.025*shock],amt)
        right=mix(p[9]+[.055,-.33,.08],[.34,.90,.15],amt)
        lp,e=a.arm(0,left,[-1,-.75,-.15]);errors.append(e);rp,e=a.arm(1,right,[1,-.65,-.3]);errors.append(e)
        B=rot(-6*amt,-12+24*sweep,-8*amt+18*sweep)
        center=lp+B@np.array([.12*amt,.035,.185]);props.append(box('shield_board',center,[.25,.25,.027],(124,88,53),B))
        props.append(box('shield_boss',center+B@[0,0,.04],[.065,.067,.025],(141,151,151),B))
        props.append(box('shield_handle',lp+B@[0,0,.07],[.019,.075,.065],(83,65,43),B,grip=(2,)))
        label='BLOK / GERI TEPME' if kind=='block' else 'SAVUSTURMA'
    elif kind=='hit':
        impact=path(t,[(0,0),(.10,1),(.22,.72),(.46,.28),(.78,0),(1.2,0)]).item()
        brace=path(t,[(0,0),(.12,1),(.38,1),(.84,0)]).item()
        errors+=a.legs(feet,.586-.057*brace,-.075*impact)
        a.q[1]=rot(-24*impact,-16*impact,10*impact);a.q[2]=rot(13*impact,9*impact,-6*impact)
        for j,i in enumerate([3,9]):
            s=-1 if j==0 else 1;a.q[i]=rot(-10-38*brace,0,s*(8+14*brace));a.q[i+1]=rot(-12-40*brace)
        label='DARBE / DENGEYI TOPLA'
    else:
        buckle=ease(t/.48);fall=ease((t-.48)/.95);settle=ease((t-1.43)/.55)
        errors+=a.legs(feet,.586-.165*buckle,-.075*buckle)
        a.q[1]=rot(15*buckle-6*fall);a.q[2]=rot(-8*buckle+9*fall)
        for j,i in enumerate([3,9]):
            s=-1 if j==0 else 1;a.q[i]=rot(-12-21*buckle+25*fall,0,s*(9+21*fall));a.q[i+1]=rot(-12-25*buckle+26*fall)
        if t>.48:
            a.q[0]=rot(-90*fall)
            for j,i in enumerate([6,12]):
                for k,dst in enumerate([rot(-4,0,(-1 if j==0 else 1)*4),rot(8),rot(-4)]):
                    old=a.q[i+k];a.q[i+k]=old@R.from_rotvec(R.from_matrix(old.T@dst).as_rotvec()*fall).as_matrix()
            planted=[False,False];a.pelvis[2]-=.27*fall;a.pelvis[1]=mix(a.pelvis[1],.16,fall).item()
            low=float(M.skin(a)[:,1].min());a.pelvis[1]-=min(0.,low)
            if t>=1.43:a.pelvis[1]-=max(0.,float(M.skin(a)[:,1].min()))*settle
        label='DIZLER COKER / GERI DUSUS' if t<1.43 else 'YERDE / HAREKETSIZ'
    return dict(pose=a,props=props,feet=feet,planted=planted,errors=errors,label=label)
def audit_defense(fpss=(30,60,120)):
    reports=[]
    for kind,dur in SHOTS:
        for fps in fpss:
            bad={};err=sole=slide=0.;last=None
            for i in range(round(dur*fps)+1):
                t=i/fps;s=sample_defense(kind,t);issues,v=check(s);a=s['pose'];_,p=a.matrices()
                for issue in issues:bad.setdefault(issue,[]).append(round(t,4))
                if s['errors']:err=max(err,max(s['errors']))
                sole=max(sole,max(0.,-float(v[:,1].min())))
                if last is not None:
                    for j in range(2):
                        if last[1][j] and s['planted'][j]:slide=max(slide,float(np.linalg.norm(p[[8,14]][j]-last[0][j])))
                last=(p[[8,14]],s['planted'])
            row=dict(kind=kind,fps=fps,frames=round(dur*fps)+1,bad={k:[len(v),v[0],v[-1]] for k,v in bad.items()},error=err,sole=sole,slide=slide);print(row,flush=True);reports.append(row)
    return reports
if __name__=='__main__':
    import sys
    result=audit_defense((30,) if 'quick' in sys.argv else (30,60,120));(P/'defense_validation.json').write_text(json.dumps(result,indent=2));raise SystemExit(any(x['bad'] or x['error']>.006 or x['sole']>.001 or x['slide']>.001 for x in result))
