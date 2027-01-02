"""Grosse Fassung (4x) eines Spielbilds: Zeichnung aus dem Originalblatt, wo sie passt, sonst hochgerechnet."""
import sys; sys.path.insert(0,'/root/w')
from sr import *; from reg import *; import json
K=4
def smooth(x,a,b): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def big(x,w,h,f=cv2.INTER_CUBIC): return cv2.resize(x,(w*K,h*K),interpolation=f)
def bgcol(sh): e=np.concatenate([sh[:6].reshape(-1,3),sh[-6:].reshape(-1,3)]); return np.median(e,0)
def fuse(a,regs,lim=16,car=False):
    h,w=a.shape[:2]; f=a.astype(np.float32); al=f[...,3]; solid=al>127; U=up(a); base=U[...,:3]*255; aS=np.clip(U[...,3],0,1)
    core=al>200; near=cv2.dilate(solid.astype(np.uint8),np.ones((3,3)))>0
    # Kandidaten
    cands=[]
    for e,s,p in regs:
        sh=sheet(s); lo=warp(sh,p,w,h); hi=warp(sh,p,w,h,K); bg=bgcol(sh)
        d=f[...,:3]-lo; m=core.astype(np.float32); g=lambda x,s:cv2.GaussianBlur(x,(0,0),s)
        off=g(d*m[...,None],2.5)/(g(m,2.5)[...,None]+1e-3)             # langsame Farbabweichung (Helligkeit, Entgruenung)
        r=np.abs(d-off).mean(2)+.6*np.abs(off).mean(2); r=g(r*m,1.2)/(g(m,1.2)+1e-3); r[~near]=99; r[cv2.blur(((al>8)&(al<215)).astype(np.float32),(3,3))>.62]=99
        key=np.linalg.norm(hi-bg,axis=2); keylo=np.linalg.norm(lo-bg,axis=2)
        cands.append((r,hi+big(off,w,h,cv2.INTER_LINEAR),key,keylo))
    mid=((al>8)&(al<215)).astype(np.float32); glass=np.clip(big(((cv2.blur(mid,(3,3))>.62)|((al>8)&(al<90)&(cv2.blur(mid,(3,3))>.3))).astype(np.float32),w,h,cv2.INTER_LINEAR),0,1)
    alpha=smooth(cv2.GaussianBlur(aS,(0,0),1.2),.25,.75); alpha=alpha*(1-glass)+np.clip(big(al/255,w,h),0,1)*glass; base=base*(1-glass[...,None])+np.clip(big(bleed(a)*255,w,h),0,255)*glass[...,None]; out=base.copy(); used=0
    if cands:
        R=np.stack([c[0] for c in cands]); best=R.argmin(0); rb=R.min(0)
        W=[]; 
        for i in range(len(cands)):
            m=((best==i)&(rb<lim)).astype(np.uint8)
            m=cv2.morphologyEx(cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((3,3),np.uint8)),cv2.MORPH_CLOSE,np.ones((3,3),np.uint8))
            W.append(np.clip(big(cv2.GaussianBlur(m.astype(np.float32),(0,0),.7),w,h,cv2.INTER_LINEAR),0,1))
        tot=sum(W); W=[x/np.maximum(tot,1) for x in W]; rest=1-np.clip(tot,0,1); used=float(((rb<lim)&core).sum()/core.sum())
        out=base*rest[...,None]; aa=alpha*rest
        inner=big(cv2.erode(solid.astype(np.float32),np.ones((3,3))),w,h,cv2.INTER_LINEAR)
        limit=smooth(cv2.GaussianBlur(big(cv2.GaussianBlur(solid.astype(np.float32),(0,0),.7),w,h),(0,0),2),.10,.30)
        for (r,hi,key,keylo),x in zip(cands,W):
            mt=smooth(key,45,110); mt=cv2.GaussianBlur(mt,(0,0),.7); mt=np.maximum(mt,smooth(inner,.6,1)*smooth(mt,.2,.5))
            # Farbe am Rand aus dem Inneren holen, sonst bleibt ein Saum in der Blattfarbe
            good=(cv2.erode((mt>.97).astype(np.uint8),np.ones((3,3)))>0); c=hi*good[...,None]; g=good.astype(np.float32)
            bl=cv2.GaussianBlur(c,(0,0),1.3)/(cv2.GaussianBlur(g,(0,0),1.3)[...,None]+1e-5)
            gs=cv2.GaussianBlur(cv2.erode(g,np.ones((3,3))),(0,0),.8)[...,None]; hi=hi*gs+bl*(1-gs)
            A=np.minimum(mt,limit); out+=hi*x[...,None]; aa+=A*x
        alpha=aa
    # weicher Schatten unter dem Kart und halbe Deckung bleiben, wie sie sind
    sh=((al>6)&(al<=200)&(f[...,:3].max(2)<70)); so=np.where(cv2.dilate(sh.astype(np.uint8),np.ones((3,3)))>0,al,0)/255
    if sh.sum()>40:
        sh=cv2.morphologyEx(sh.astype(np.uint8),cv2.MORPH_OPEN,np.ones((2,2),np.uint8))>0; so=np.where(cv2.dilate(sh.astype(np.uint8),np.ones((3,3)))>0,al,0)/255
        alpha=alpha*(1-np.clip(big(sh.astype(np.float32),w,h,cv2.INTER_LINEAR)*1.5,0,1))
    if sh.sum()>40: s=np.clip(big(so,w,h),0,1); out=(out*alpha[...,None]+(big(np.where(sh[...,None],f[...,:3],0),w,h)*0+12)*(s*(1-alpha))[...,None])/np.maximum(alpha+s*(1-alpha),1e-3)[...,None]; alpha=alpha+s*(1-alpha)
    if car:                                  # Blattfarbe zwischen Streben und Federn
        r,g,b=[out[...,i] for i in range(3)]; k=np.minimum(r,b)-g; m=np.clip((k-14)/20,0,1)*np.clip((b-r*.55)/20,0,1); grey=g+6
        out=out*(1-m[...,None])+np.dstack([grey,grey,grey+4])*m[...,None]
    return np.dstack([np.clip(out,0,255),np.clip(alpha,0,1)*255]).round().astype(np.uint8),used
def inl(a,s,p):
    m=cv2.erode((a[...,3]>200).astype(np.uint8),np.ones((3,3)))>0
    d=np.abs(warp(sheet(s),p,a.shape[1],a.shape[0])-a[...,:3]).mean(2)
    return float((cv2.blur(d,(3,3))[m]<14).mean())
def regs_of(n,R):
    a=spr(n); L=[]; C=[x for k in R.get(n,{}) for x in R[n][k]]
    if '_skin_' in n:                         # Kopf der Grundfigur, um ganze Bildpunkte verschoben
        e,s,p=R[n.replace('_skin','')]['all'][0]; m=(cv2.erode((a[...,3]>200).astype(np.uint8),np.ones((3,3)))>0); lo=warp(sheet(s),p,112,96); best=(0,)
        for dy in range(-14,15):
            for dx in range(-14,15):
                d=np.abs(np.roll(lo,(dy,dx),(0,1))-a[...,:3]).mean(2); v=(d[m]<16).mean()
                if v>best[0]: best=(v,dx,dy)
        C.append((0,s,[p[0],p[1],p[2]+best[1],p[3]+best[2]]))
    for e,s,p in C:
        q=inl(a,s,p)
        if q>.12 and not any(s==t and abs(p[0]-o[0])<.002 and abs(p[2]-o[2])<.5 and abs(p[3]-o[3])<.5 for _,t,o in L): L.append((round(q,2),s,p))
    return sorted(L,reverse=True)[:4]
if __name__=='__main__':
    R={}
    for l in ['reg1.json','reg2.json']: R.update(json.load(open(l)))
    os.makedirs('big',exist_ok=True)
    for n in sys.argv[1:]:
        src=n.replace('_lip',''); rg=regs_of(src,R)
        u,used=fuse(spr(n),rg,car=n.startswith('body')); Image.fromarray(u).save(f'big/{n}.png'); print(n,f'{used:.2f}',[(e,s[:14]) for e,s,_ in rg],flush=True)
