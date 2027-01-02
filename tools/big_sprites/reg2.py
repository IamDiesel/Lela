# gezielte Abgleiche, die reg.py nicht oder nur ungenau findet
import reg,json,sys; from reg import *
TODO=[("drv_"+f[4:-4]+"_front",f) for f in sorted(os.listdir(ART)) if f.startswith('m3d_')]+[("body_gokart_front","turbo_gokart_spritesheet_v2_1797819898809.jpg"),("body_sled_front","kufen_express_turnaround_sheet_v3_1797819903041.jpg")]
def j(t):
    n,f=t; a=spr(n); m=cv2.erode((a[...,3]>200).astype(np.uint8),np.ones((3,3)))>0; np.geomspace_=np.geomspace
    return n,register(a,m,[f],1)
if __name__=='__main__':
    R={}
    with Pool(2) as po:
        for n,o in po.imap_unordered(j,TODO): R[n]={'all':o}; print(n,o,flush=True)
    json.dump(R,open('reg2.json','w'))
