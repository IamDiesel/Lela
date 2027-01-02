import cv2,numpy as np,glob,os,sys,json
from PIL import Image
from multiprocessing import Pool
cv2.setNumThreads(1)
S='/root/w/orig/sd_games_examples/lola_kart/sprites/'; ART='/root/w/art/'
LO,HI=.07,.42
SKIP=('horizon','grandstand','props','sofa_sheet','storm_cloud','golden_cat')
SHEETS=sorted(f for f in os.listdir(ART) if not any(k in f for k in SKIP))
_c={}
def sheet(f):
    if f not in _c: _c[f]=cv2.imread(ART+f).astype(np.float32)[:,:,::-1].copy()
    return _c[f]
def spr(n): return np.array(Image.open(S+n+'.png').convert('RGBA'))
def warp(sh,p,w,h,k=1):   # Blatt -> Sprite-Raster (k-fach): sprite = (sx,sy)*blatt+(dx,dy)
    sx,sy,dx,dy=p; q=2 if k>1 else 4; K=k*q
    A=np.array([[sx*K,0,(dx+0)*K+.5*sx*K-.5],[0,sy*K,dy*K+.5*sy*K-.5]],np.float32)
    f=min(1.0,max(sx,sy)*K); src=sh
    o=cv2.warpAffine(src,A,(w*K,h*K),flags=cv2.INTER_AREA if 0 else cv2.INTER_CUBIC,borderMode=cv2.BORDER_REPLICATE)
    return cv2.resize(o,(w*k,h*k),interpolation=cv2.INTER_AREA)
def err(sh,p,a,m):
    d=np.abs(warp(sh,p,a.shape[1],a.shape[0])-a[...,:3]).mean(2); return float(d[m].mean())
def refine(sh,p,a,m):
    p=list(p); e=err(sh,p,a,m); st=[p[0]*.02,p[1]*.02,.5,.5]
    h,w=a.shape[:2]; cy,cx=[v.mean() for v in np.nonzero(m)]
    for _ in range(7):
        imp=True
        while imp:
            imp=False
            for i in range(4):
                for s in (1,-1):
                    q=list(p); q[i]+=s*st[i]
                    if i<2: # um die Mitte skalieren
                        c=(cx,cy)[i]; q[i+2]=c-(c-p[i+2])*q[i]/p[i]
                    f=err(sh,q,a,m)
                    if f<e-1e-4: p,e,imp=q,f,True
        st=[s/2 for s in st]
    return e,p
def register(a,m,sheets=SHEETS,top=3):
    ys,xs=np.nonzero(m); y0,y1,x0,x1=ys.min(),ys.max()+1,xs.min(),xs.max()+1
    t=a[y0:y1,x0:x1,:3].astype(np.float32); tm=np.repeat(m[y0:y1,x0:x1,None],3,2).astype(np.float32); n=tm.sum(); res=[]
    for f in sheets:
        sh=sheet(f); best=None
        for s in np.geomspace(LO,HI,24):
            r=cv2.resize(sh,None,fx=s,fy=s,interpolation=cv2.INTER_AREA)
            if r.shape[0]<t.shape[0] or r.shape[1]<t.shape[1]: continue
            R=cv2.matchTemplate(r,t,cv2.TM_SQDIFF,mask=tm); _,_,loc,_=cv2.minMaxLoc(R); v=(max(0,R.min())/n)**.5
            if best is None or v<best[0]: best=(v,(s,s,x0-loc[0],y0-loc[1]))
        if best: res.append((best[0],f,best[1]))
    res.sort(key=lambda r:r[0]); out=[]
    for v,f,p in res[:top]:
        e,q=refine(sheet(f),p,a.astype(np.float32),m); out.append((round(e,2),f,[float(x) for x in q]))
    return sorted(out)
def job(n):
    a=spr(n); solid=cv2.erode((a[...,3]>200).astype(np.uint8),np.ones((3,3)))>0
    if n.startswith('body'): solid=cv2.erode(((a[...,3]>200)).astype(np.uint8),np.ones((3,3)))>0
    out={'all':register(a,solid)}
    if n.startswith('drv') and 'blink' not in n:
        ys=np.nonzero(solid.any(1))[0]; mid=(ys.min()*.45+ys.max()*.55); yy=np.arange(96)[:,None]
        out['top']=register(a,solid&(yy<ys.min()*.5+ys.max()*.5),top=2); out['bot']=register(a,solid&(yy>ys.min()*.3+ys.max()*.7),top=2)
    return n,out
if __name__=='__main__':
    names=sys.argv[1:] or sorted(os.path.basename(f)[:-4] for p in('drv_*_front','body_*_front','podium_boy_win_a','podium_girl_win_a','podium_orange_win_a','podium_peng_m_win_a') for f in glob.glob(S+p+'.png'))
    R=json.load(open('reg.json')) if os.path.exists('reg.json') else {}
    with Pool(4) as po:
        for n,o in po.imap_unordered(job,names):
            R[n]=o; print(n,' | '.join(f"{k}: "+', '.join(f"{e} {f[:22]}" for e,f,_ in v[:2]) for k,v in o.items()),flush=True)
    json.dump(R,open('reg.json','w'))
