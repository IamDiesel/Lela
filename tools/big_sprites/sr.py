import torch,numpy as np
from spandrel import ModelLoader
torch.set_num_threads(1)
_m=None
def sr(rgb):  # float HxWx3 0..1 -> 4x
    global _m
    if _m is None: _m=ModelLoader(device='cpu').load_from_file('/root/w/model/RealESRGAN_x4plus_anime_6B.pth').model.eval()
    with torch.inference_mode(): return _m(torch.from_numpy(rgb.astype(np.float32)).permute(2,0,1)[None]).clamp(0,1)[0].permute(1,2,0).numpy()
def bleed(a,n=8): # Farbe ueber den Rand hinaus
    import cv2
    rgb=a[...,:3].astype(np.float32)/255; m=(a[...,3]>127).astype(np.float32); c=rgb*m[...,None]; 
    for _ in range(n):
        k=cv2.blur(m,(3,3)); b=cv2.blur(c,(3,3)); new=(m==0)&(k>0); c[new]=b[new]/k[new][:,None]; m[new]=1
    c[m==0]=c[m>0].mean(0) if m.any() else 0
    return c
def up(a): # RGBA uint8 -> RGBA float 4x
    rgb=sr(bleed(a)); al=sr(np.repeat(a[...,3:4].astype(np.float32)/255,3,2)).mean(2)
    return np.dstack([rgb,al])
