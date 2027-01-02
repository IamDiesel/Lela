import sys;sys.path.insert(0,'/root/w')
from fuse import *
def smallcell(f):
    a=np.array(Image.open(f).convert('RGBA'))[96:192,224:336]; return a
def one(f):
    a=smallcell(f); n=os.path.basename(f)
    if not (a[...,3]>8).any(): return n,0
    u,_=fuse(a,[]); Image.fromarray(u).save('big/'+n); return n,1
if __name__=='__main__':
    fs=[f for f in sorted(glob.glob(S+'mod_*.png')) if '_spin' not in f]
    bl=sorted(glob.glob(S+'drv_*_blink.png'))
    with Pool(4) as p:
        r=p.map(one,fs,4); print(len(r),sum(x[1] for x in r),[x[0] for x in r if not x[1]])
    for f in bl: u,_=fuse(np.array(Image.open(f).convert('RGBA')),[]); Image.fromarray(u).save('big/'+os.path.basename(f))
