import glob,os,numpy as np
from PIL import Image
D='/root/w/src/sd_games_examples/lola_kart/sprites/big/'; t=0; os.makedirs(D,exist_ok=True)
for f in sorted(glob.glob('/root/w/big/*.png')):
    a=np.array(Image.open(f).convert('RGBA')); a[...,3][a[...,3]<5]=0; a[a[...,3]==0]=0
    a[...,0]&=0xF8; a[...,2]&=0xF8; a[...,1]&=0xFC
    a[...,0]|=a[...,0]>>5; a[...,2]|=a[...,2]>>5; a[...,1]|=a[...,1]>>6
    o=D+os.path.basename(f); Image.fromarray(a).save(o,optimize=True); t+=os.path.getsize(o)
print(len(os.listdir(D)),t/1e6,'MB')
