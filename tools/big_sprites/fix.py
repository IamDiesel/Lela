"""Nacharbeit: Teile, die das Spiel selbst gezeichnet hat, gleich gross zeichnen statt hochrechnen."""
import sys; sys.path[:0]=['/root/w','/root/w/src/tools']
import numpy as np,cv2; from PIL import Image
import build_costume_skins as C
from reg import spr
B='/root/w/big/'
L=lambda n:np.array(Image.open(B+n+'.png').convert('RGBA')).astype(np.float32)
def done4(self): return np.array(self.im.resize((C.W*4,C.H*4),Image.LANCZOS)).astype(np.int16)
def over(a,b): return C.over(a.clip(0,255),b).astype(np.float32)
C.SS=24; C.Pen.done=done4
def duck():
    a=L('drv_duck_skin_front'); cx,b,t=C.DUCK_CROWN[6]
    # alte Krone, Zepter und Apfel weg, dann neu darueber
    for o in (C.sceptre(*C.DUCK_SCEPTRE[6]),C.orb(*C.DUCK_ORB[6]),C.imperial_crown(6,cx,b,t)): a=over(a,o)
    return a
def dobby():
    a=L('drv_dobby_front'); s=spr('drv_dobby_skin_front'); r,g,b,al=[a[...,i] for i in range(4)]
    yy,xx=np.mgrid[0:384,0:448]/4; x0,y0,x1,y1=C.SOCK_BOX[6]; on=al>0
    box=(xx>=x0)&(xx<=x1+1)&(yy>=y0)&(yy<=y1+1); hi=a[...,:3].max(2); lo=a[...,:3].min(2); lum=(r*3+g*5+b*2)/2550
    sock=(on&box&(hi-lo>45)).astype(np.float32); ring=(on&(b-r>40)&~box).astype(np.float32); out=a.copy()
    for m,k in((sock,.55),(ring,.35)):
        m=cv2.GaussianBlur(m,(0,0),.8)[...,None]; t=np.clip(k+lum*.62,0,1.12)[...,None]
        out[...,:3]=out[...,:3]*(1-m)+np.clip(np.array([250,196,60])*t,0,255)*m
    p=C.Pen()
    for x,y,q in(((x0+x1)/2+1,y0+4,3.2),(C.RING[6][0],C.RING[6][1],2.6)):
        p.poly([(x,y-q),(x+q*.22,y-q*.22),(x+q,y),(x+q*.22,y+q*.22),(x,y+q),(x-q*.22,y+q*.22),(x-q,y),(x-q*.22,y-q*.22)],(255,250,214,255))
    return over(out,p.done())
def orange():
    a=L('drv_orange_skin_front'); base=L('drv_orange_front'); s=spr('drv_orange_skin_front').astype(int); b0=spr('drv_orange_front').astype(int); best=None
    m=s[...,3]>200
    for dy in range(-12,13):
        for dx in range(-12,13):
            d=np.abs(np.roll(b0,(dy,dx),(0,1))[...,:3]-s[...,:3]).mean(2); v=(d[m]<16).mean()
            if best is None or v>best[0]: best=(v,dx,dy)
    print('orange',best); hd=np.roll(base,(best[2]*4,best[1]*4),(0,1))
    yy,xx=np.mgrid[0:384,0:448]/4
    face=np.clip(cv2.GaussianBlur(((yy>27.5)&(yy<41)&(hd[...,3]>250)).astype(np.float32),(0,0),2),0,1)[...,None]
    out=a.copy(); out[...,:3]=a[...,:3]*(1-face)+hd[...,:3]*face
    navy=((s[...,2]>s[...,0]-4)&(s[...,:3].max(2)<120)&m&(np.arange(96)[:,None]>24)&(np.arange(96)[:,None]<36)).astype(np.float32)
    navy=cv2.resize(cv2.GaussianBlur(navy,(0,0),.6),(448,384),interpolation=cv2.INTER_CUBIC); navy=np.clip((navy-.38)/.2,0,1)
    # Maske schliesst um die Augen, die Augen selbst kommen scharf aus der Zeichnung
    band=np.zeros((384,448),np.float32)
    for x0,x1,y0,y1 in((47,52.8,28.8,33.9),(59,65,28.8,33.9)):
        cx,cy=(x0+x1)/2,(y0+y1)/2; e=((xx-cx)/((x1-x0)/2+1.9))**2+((yy-cy)/((y1-y0)/2+1.9))**2; band=np.maximum(band,np.clip((1.0-e)*6,0,1))
    nose=np.clip(1-np.abs(yy-30)/2.5,0,1)*((xx>50)&(xx<61)); navy=np.maximum(navy,np.maximum(band,np.clip(nose*3,0,1)))
    hole=np.zeros_like(band)
    for x0,x1,y0,y1 in((47,52.8,28.8,33.9),(59,65,28.8,33.9)):
        cx,cy=(x0+x1)/2,(y0+y1)/2+.2; e=((xx-cx)/((x1-x0)/2+.5))**2+((yy-cy)/((y1-y0)/2+.3))**2; hole=np.maximum(hole,np.clip((1-e)*8+.5,0,1))
    navy=cv2.GaussianBlur(navy*(1-hole),(0,0),.8)[...,None]; out[...,:3]=out[...,:3]*(1-navy)+np.array([38,46,74])*navy
    return out
def snuggles():
    a=L('drv_snuggles_skin_front'); n,l,st,_=cv2.connectedComponentsWithStats((a[...,3]>20).astype(np.uint8))
    for i in range(1,n):
        if st[i][4]<900: a[l==i]=0
    return a
import re
src=open('/root/w/src/tools/build_modular_kart_sprites.py').read(); i=src.index('def draw_steering_wheel'); fn=src[i:src.index('\ndef ',i+10)]
fn=fn.replace('ss = 4','ss = 16'); import math; from PIL import ImageDraw
assert 'resize' in fn; fn=re.sub(r'resize\(\(CANVAS_W, CANVAS_H\)','resize((CANVAS_W*4, CANVAS_H*4)',fn); NS=dict(math=math,Image=Image,ImageDraw=ImageDraw,CANVAS_W=112,CANVAS_H=96); exec(fn,NS); wheel=NS['draw_steering_wheel']
F=dict(tilt_deg=0,mode='front')
WH={'classic':dict(cx=56,cy=49.5,rx=11.5,ry=6.5,rim_w=2.3,col_dy=7.0),'zoomie':dict(cx=56,cy=49.5,rx=11.5,ry=6.5,rim_w=2.3,col_dy=7.0),'karton':dict(cx=56,cy=49,rx=11.5,ry=6.5,rim_w=2.3,col_dy=7.5),
 'buggy':dict(cx=56,cy=49.5,rx=12,ry=6.8,rim_w=2.5,col_dy=8.0),'rocket':dict(cx=56,cy=52,rx=8.5,ry=5.8),'gokart':dict(cx=56,cy=51,rx=9.5,ry=6),'sauger':dict(cx=56,cy=50,rx=9,ry=5.8),'cart':dict(cx=56,cy=50,rx=8.5,ry=5.5),'sled':dict(cx=56,cy=49,rx=8.8,ry=5.6)}
def lip(k):
    body=L(f'body_{k}_front'); b,l=spr(f'body_{k}_front').astype(int),spr(f'body_{k}_front_lip').astype(int)
    part=((np.abs(b-l).max(2)<=3)&(l[...,3]>0)).astype(np.float32); part=cv2.morphologyEx(part,cv2.MORPH_CLOSE,np.ones((3,3)))*(l[...,3]>0)
    m=cv2.resize(cv2.GaussianBlur(part,(0,0),.4),(448,384),interpolation=cv2.INTER_LINEAR); m=np.clip((m-.35)/.3,0,1)
    p=body.copy(); p[...,3]*=m; w=np.array(wheel(**{**F,**WH[k]})).astype(np.float32)
    s0=(l[...,3]>0).sum(); print(k,part.sum(),s0,w.shape,end='; ')
    return over(w,p.clip(0,255).round().astype(np.int16))
if __name__=='__main__':
    for k in WH: Image.fromarray(lip(k).clip(0,255).round().astype(np.uint8)).save(f'{B}body_{k}_front_lip.png')
    if sys.argv[1:]==['karts']: sys.exit()
    for n,f in(('duck',duck),('dobby',dobby),('orange',orange),('snuggles',snuggles)):
        Image.fromarray(f().clip(0,255).round().astype(np.uint8)).save(f'{B}drv_{n}_skin_front.png')
