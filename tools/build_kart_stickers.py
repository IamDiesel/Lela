"""Aufkleber der 3D-Karts (render/kart3d_tuning.lua, Namen in core/tune.lua).

Sechs Saetze fuer alle (a1 bis a6), danach zwei je Figur (CH, Reihenfolge wie data/drivers.lua: einer mit Gesicht, einer mit Symbol).
Je Satz Flanke 384x160, Haube 128x128, Kennzeichen 256x64, sechs Saetze je Bogen, 4-fach gezeichnet und verkleinert.
Schreibt sprites/k3s_aufkleber<n>.png (mit zwei kleineren Stufen) und data/kart3d_stickers.lua.

  python build_kart_stickers.py <ordner lola_kart> <ordner schriften> [ordner fuer uebersicht]
Schriften (frei, Google Fonts): Anton, Bangers, DelaGothicOne, LuckiestGuy, PermanentMarker, RacingSansOne, je <Name>-Regular.ttf
"""
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math, sys
F=sys.argv[2].rstrip('/')+'/'; S=4
def font(n,s): return ImageFont.truetype(F+n+'.ttf',int(s*S))
W=(255,255,255);K=(28,24,36)
def rrect(w,h,r=26,n=6):
    p=[]
    for cx,cy,a in((w-r,r,-90),(w-r,h-r,0),(r,h-r,90),(r,r,180)):
        for i in range(n): t=math.radians(a+90*i/(n-1)); p.append((cx+r*math.cos(t),cy+r*math.sin(t)))
    return p
def circle(w,h,n=24): return [(w/2+w/2*math.cos(i*2*math.pi/n),h/2+h/2*math.sin(i*2*math.pi/n)) for i in range(n)]
def resample(p,n=24):
    o=list(p)
    while len(o)<n:
        i=max(range(len(o)),key=lambda j:math.dist(o[j],o[(j+1)%len(o)]));a,b=o[i],o[(i+1)%len(o)];o.insert(i+1,((a[0]+b[0])/2,(a[1]+b[1])/2))
    return o
def s(p,k=S): return [(x*k,y*k) for x,y in p]
def inset(p,d):
    x0=min(x for x,_ in p);x1=max(x for x,_ in p);y0=min(y for _,y in p);y1=max(y for _,y in p);cx,cy=(x0+x1)/2,(y0+y1)/2
    return [(cx+(x-cx)*(1-2*d/(x1-x0)),cy+(y-cy)*(1-2*d/(y1-y0))) for x,y in p]
def text(d,x,y,t,f,c,a='mm',st=0,sc=K): d.text((x*S,y*S),t,font=f,fill=c,anchor=a,stroke_width=int(st*S),stroke_fill=sc)
def slant(im,k):   # Schrift schraeg stellen
    w,h=im.size; return im.transform(im.size,Image.AFFINE,(1,k,-k*h/2,0,1,0),Image.BICUBIC)
def layer(w,h): return Image.new('RGBA',(w*S,h*S),(0,0,0,0))
def paw(d,x,y,r,c):
    def e(a,b,w,h): d.ellipse([(x+a*r-w*r)*S,(y+b*r-h*r)*S,(x+a*r+w*r)*S,(y+b*r+h*r)*S],fill=c)
    e(0,.35,.62,.5);e(-.68,-.22,.24,.32);e(-.25,-.62,.25,.34);e(.25,-.62,.25,.34);e(.68,-.22,.24,.32)
def cat(d,x,y,r,c,eye=None,ink=K):
    P=lambda l:[((x+a*r)*S,(y+b*r)*S) for a,b in l]
    d.polygon(P([(-.95,-1.0),(-.15,-.62),(-.92,.05)]),fill=c);d.polygon(P([(.95,-1.0),(.15,-.62),(.92,.05)]),fill=c)
    d.ellipse([(x-r)*S,(y-.72*r)*S,(x+r)*S,(y+.9*r)*S],fill=c)
    if eye:
        for q in(-1,1):
            d.ellipse([(x+q*.42*r-.2*r)*S,(y-.12*r)*S,(x+q*.42*r+.2*r)*S,(y+.3*r)*S],fill=eye);d.ellipse([(x+q*.42*r-.07*r)*S,(y-.1*r)*S,(x+q*.42*r+.07*r)*S,(y+.28*r)*S],fill=ink)
            for v in(-.06,.1): d.line(P([(q*.5,.48+v),(q*1.2,.42+v*3)]),fill=ink,width=int(.045*r*S))
        d.polygon(P([(-.1,.36),(.1,.36),(0,.48)]),fill=(240,120,140))
        d.arc([(x-.22*r)*S,(y+.34*r)*S,x*S,(y+.64*r)*S],0,170,fill=ink,width=int(.05*r*S));d.arc([x*S,(y+.34*r)*S,(x+.22*r)*S,(y+.64*r)*S],10,180,fill=ink,width=int(.05*r*S))
def base(w,h,con,fill,rim=5):
    im=layer(w,h);d=ImageDraw.Draw(im);d.polygon(s(con),fill=W);d.polygon(s(inset(con,rim)),fill=fill);return im,d
def clipin(im,con,rim,lay):   # Ebene nur innerhalb des weissen Rands
    m=Image.new('L',im.size,0);ImageDraw.Draw(m).polygon(s(inset(con,rim)),fill=255);im.paste(lay,(0,0),Image.composite(lay.getchannel('A'),Image.new('L',im.size,0),m))
SETS=[]
SW,SH,HW=384,160,128
def plate(txt,jp=False):
    con=resample(rrect(256,64,12))
    if jp:
        im,d=base(256,64,con,(36,110,70),3); text(d,40,33,'ねこ',font('DelaGothicOne-Regular',26),W); text(d,160,32,txt,font('DelaGothicOne-Regular',40),W)
    else:
        im,d=base(256,64,con,(250,250,250),0); d.polygon(s(inset(con,1)),fill=K);d.polygon(s(inset(con,4)),fill=(248,248,248))
        d.rectangle([7*S,7*S,33*S,57*S],fill=(30,70,180)); paw(d,20,24,9,(255,214,60)); text(d,20,46,'D',font('Anton-Regular',15),W)
        text(d,146,31,txt,font('Anton-Regular',43),K)
    return im,con
# 1 Schnurrbo
def a1():
    con=resample([(40,12),(372,12),(380,40),(340,148),(12,148),(4,120)]);im,d=base(SW,SH,con,(20,26,60),6)
    l=layer(SW,SH);e=ImageDraw.Draw(l)
    for i,c in enumerate([(255,70,90),(255,150,40),(255,220,70)]): e.polygon(s([(0,104+i*13),(384,84+i*13),(384,93+i*13),(0,113+i*13)]),fill=c)
    clipin(im,con,6,l)
    t=layer(SW,SH);e=ImageDraw.Draw(t);text(e,196,66,'SCHNURRBO',font('Anton-Regular',74),W,st=4,sc=(20,26,60));im.alpha_composite(slant(t,.22))
    text(d,206,126,'ZWANGSBESCHNURRT',font('Anton-Regular',20),W,st=3,sc=(20,26,60))
    c=circle(HW,HW);h,d=base(HW,HW,c,(20,26,60));d.ellipse([16*S,16*S,112*S,112*S],fill=W);text(d,64,62,'7',font('Anton-Regular',74),(20,26,60));paw(d,98,98,15,(255,70,90))
    return im,con,h,c,*plate('KA·TZ 7')
def a2():
    pts=[(6,60),(60,22),(74,40),(130,8),(160,26),(240,6),(262,28),(330,10),(334,44),(380,70),(350,92),(372,134),(300,126),(270,152),(214,132),(150,154),(120,130),(50,146),(48,112),(8,100)]
    con=resample(pts,24);im,d=base(SW,SH,con,(255,208,30),7)
    t=layer(SW,SH);e=ImageDraw.Draw(t);text(e,192,58,'MIAU',font('Bangers-Regular',70),(228,40,60),st=5,sc=K);text(e,196,108,'POWER',font('Bangers-Regular',50),W,st=5,sc=K);im.alpha_composite(t.rotate(4,Image.BICUBIC))
    for x in(64,320): d.polygon(s([(x+8,40),(x-16,84),(x-2,84),(x-10,118),(x+18,72),(x+3,72)]),fill=W,outline=K,width=3*S)
    c=circle(HW,HW);h,d=base(HW,HW,c,(255,208,30));cat(d,64,68,42,K,(255,220,60),K);
    for q in(-1,1):
        for v in(0,8): d.line(s([(64+q*18,86+v*.6),(64+q*50,80+v*2)]),fill=W,width=int(1.6*S))
    return im,con,h,c,*plate('MI·AU 9')
def heart(d,x,y,r,c):
    p=[]
    for i in range(40): t=i*2*math.pi/40;p.append(((x+r*16*math.sin(t)**3/16)*S,(y-r*(13*math.cos(t)-5*math.cos(2*t)-2*math.cos(3*t)-math.cos(4*t))/16)*S))
    d.polygon(p,fill=c)
def a3():
    con=resample(rrect(SW,SH,40));im,d=base(SW,SH,con,(24,150,140),6)
    text(d,192,56,'7 LEBEN, 1 TANK',font('LuckiestGuy-Regular',43),W,st=4)
    for i in range(7): heart(d,54+i*46,112,17,(255,70,96) if i<4 else (16,100,98))
    for i in range(4,7): d.line(s([(54+i*46-9,104),(54+i*46+9,122)]),fill=W,width=3*S);d.line(s([(54+i*46+9,104),(54+i*46-9,122)]),fill=W,width=3*S)
    c=circle(HW,HW);h,d=base(HW,HW,c,K)
    d.arc([22*S,26*S,106*S,110*S],200,290,fill=W,width=6*S);d.arc([22*S,26*S,106*S,110*S],290,340,fill=(255,70,96),width=6*S)
    d.line(s([(64,72),(92,46)]),fill=(255,90,70),width=5*S);d.ellipse(s([(57,65),(71,79)])[0]+s([(57,65),(71,79)])[1],fill=W)
    # Tankanzeige: links Fisch, rechts Graete
    d.ellipse([20*S,78*S,42*S,90*S],fill=(120,200,255));d.polygon(s([(40,84),(50,76),(50,92)]),fill=(120,200,255))
    d.line(s([(82,84),(104,84)]),fill=W,width=2*S);d.ellipse([100*S,79*S,110*S,89*S],fill=W)
    for x in(86,91,96): d.line(s([(x,78),(x,90)]),fill=W,width=2*S)
    d.polygon(s([(83,84),(76,77),(76,91)]),fill=W)
    return im,con,h,c,*plate('PF·OT 4')
def a4():
    con=resample([(26,10),(358,10),(376,80),(358,150),(26,150),(8,80)]);im,d=base(SW,SH,con,(24,18,44),6)
    l=layer(SW,SH);e=ImageDraw.Draw(l)
    for g,w in((14,90),(7,160),(2,255)):
        t=layer(SW,SH);q=ImageDraw.Draw(t);text(q,222,62,'猫注意',font('DelaGothicOne-Regular',70),(255,110,200,w));text(q,222,122,'VORSICHT, KATZE',font('Anton-Regular',28),(70,235,255,w))
        l.alpha_composite(t.filter(ImageFilter.GaussianBlur(g*S*.6)) if g>2 else t)
    clipin(im,con,6,l);cat(d,70,84,38,(255,255,255),(255,60,170));
    # Winkepfote
    d.rounded_rectangle([98*S,28*S,118*S,70*S],radius=10*S,fill=W)
    c=circle(HW,HW);h,d=base(HW,HW,c,(226,38,60));text(d,64,60,'猫',font('DelaGothicOne-Regular',78),W)
    return im,con,h,c,*plate('22·22',True)
def a5():
    con=resample(rrect(SW,SH,14));im,d=base(SW,SH,con,W,0)
    def box(x,y,w,h,c,t,f,tc): d.rectangle([x*S,y*S,(x+w)*S,(y+h)*S],fill=c);text(d,x+w/2,y+h/2,t,f,tc)
    d.polygon(s(inset(con,0)),fill=W)
    box(10,10,226,44,(20,80,190),'THUNFISCH-ÖL 5W·30',font('Anton-Regular',27),(255,230,60))
    box(242,10,132,44,K,'KRATZBAUM',font('RacingSansOne-Regular',22),(255,150,40))
    box(10,60,150,42,(226,38,60),'FELLWECHSEL 24h',font('Anton-Regular',22),W)
    box(166,60,208,42,(40,170,90),'Schnurrtec',font('RacingSansOne-Regular',38),W)
    box(10,108,364,42,(255,214,40),'ICH BREMSE NUR FÜR LECKERLI',font('Anton-Regular',29),K)
    c=resample([(64,2),(126,64),(64,126),(2,64)]);h,d=base(HW,HW,c,(255,208,30),6);cat(d,64,48,19,K,(255,220,60));text(d,64,76,'KATZE',font('Anton-Regular',20),K);text(d,64,96,'AN BORD',font('Anton-Regular',14),K)
    return im,con,h,c,*plate('MA·US 0')
def a6():
    pts=[(4,40),(120,8),(250,18),(380,6),(356,46),(382,78),(352,104),(374,136),(260,150),(130,142),(20,154),(36,118),(6,92),(34,66)]
    con=resample(pts,24);im=layer(SW,SH);d=ImageDraw.Draw(im);d.polygon(s(con),fill=(38,34,48))
    for i in range(3):
        y=34+i*32;x0=26+i*10;x1=346-i*12
        for off,c in((0,(232,236,244)),(3.2,(120,128,146))): d.polygon(s([(x0,y+16+off),(x0+90,y+2+off),(x1,y-12+off),(x0+110,y+14-off*.4)]),fill=c)
    t=layer(SW,SH);e=ImageDraw.Draw(t);text(e,232,120,'WAR ICH NICHT',font('PermanentMarker-Regular',30),(120,235,210),st=3,sc=(38,34,48));im.alpha_composite(t.rotate(3,Image.BICUBIC))
    c=circle(HW,HW);h,d=base(HW,HW,c,(38,34,48));cat(d,64,66,38,(245,245,250),(90,220,190))
    # schaut unschuldig zur Seite
    for q in(-1,1): d.ellipse([(64+q*16-9)*S,61*S,(64+q*16+9)*S,79*S],fill=(90,220,190));d.ellipse([(64+q*16+1)*S,61*S,(64+q*16+8)*S,71*S],fill=K)
    return im,con,h,c,*plate('UN·FUG 1')

import random
GP=sys.argv[1]
def fig(id,part,h):           # Originalzeichnung, oberer Teil, mit weissem Rand
    im=Image.open(f'{GP}/sprites/big/drv_{id}_front.png').convert('RGBA');im=im.crop(im.getchannel('A').getbbox())
    im=im.crop((0,0,im.width,int(im.height*part)));k=h*S/im.height;im=im.resize((int(im.width*k),int(h*S)),Image.LANCZOS)
    p=5*S;o=Image.new('RGBA',(im.width+2*p,im.height+p),(0,0,0,0));o.paste(im,(p,p));a=o.getchannel('A').filter(ImageFilter.MaxFilter(2*(p//2)*1+1)).filter(ImageFilter.MaxFilter(2*(p//3)+1))
    w=Image.new('RGBA',o.size,(255,255,255,0));w.putalpha(a);w.alpha_composite(o);return w
def fit(name,t,w,mx):         # groesste Schrift, die in die Breite passt
    z=mx
    while z>8 and font(name,z).getlength(t)>w*S: z-=1
    return font(name,z),z
def shape(k):
    R=random.Random(k)
    if k==0: return resample(rrect(SW,SH,34))
    if k==1: return resample([(30,8),(376,8),(354,152),(8,152)])
    if k==2: return resample([(24,10),(360,10),(376,80),(360,150),(24,150),(8,80)])
    if k==3: return resample([(8,30),(192,6),(376,30),(376,130),(192,154),(8,130)])
    p=[]                       # Zacken
    n=24
    for i in range(n):
        a=i*2*math.pi/n;q=1 if i%2 else .84;c,s_=math.cos(a),math.sin(a);e=(abs(c)**4+abs(s_)**4)**-.25
        p.append((192+188*c*e*q,80+77*s_*e*q))
    return p
# ---- Muster und Symbole (Mitte x, y, Groesse r) ----
def star(d,x,y,r,c,n=5,q=.45):
    d.polygon([((x+math.sin(i*math.pi/n)*(r if i%2==0 else r*q))*S,(y-math.cos(i*math.pi/n)*(r if i%2==0 else r*q))*S) for i in range(2*n)],fill=c)
def el(d,x,y,w,h,c,**k): d.ellipse([(x-w)*S,(y-h)*S,(x+w)*S,(y+h)*S],fill=c,**k)
def ln(d,p,c,w): d.line(s(p),fill=c,width=int(w*S),joint='curve')
def flake(d,x,y,r,c):
    for i in range(6):
        a=i*math.pi/3;ca,sa=math.cos(a),math.sin(a);ln(d,[(x,y),(x+ca*r,y+sa*r)],c,r*.13)
        for q in(-.6,.6): ln(d,[(x+ca*r*.55,y+sa*r*.55),(x+ca*r*.55+math.cos(a+q)*r*.35,y+sa*r*.55+math.sin(a+q)*r*.35)],c,r*.11)
def i_crown(d,x,y,r): d.polygon(s([(x-r,y-r*.5),(x-r*.5,y+.1*r),(x,y-r*.9),(x+r*.5,y+.1*r),(x+r,y-r*.5),(x+r*.8,y+r*.7),(x-r*.8,y+r*.7)]),fill=(255,205,50),outline=K,width=int(.07*r*S));[el(d,x+q*r,y-(.55 if q else .95)*r,.13*r,.13*r,(230,50,80)) for q in(-1,0,1)]
def i_moon(d,x,y,r): el(d,x,y,r*.8,r*.8,(255,226,120));el(d,x+r*.38,y-r*.2,r*.66,r*.66,(38,58,120));[text(d,x+r*(.25+.3*i),y-r*(.1+.35*i),'Z',font('Bangers-Regular',r*(.45+.15*i)),W) for i in range(3)]
def i_flame(d,x,y,r):
    for k,c in((1,(230,50,40)),(.68,(255,150,40)),(.36,(255,232,110))): d.polygon([((x+a*r*k)*S,(y+r*.9-(b)*r*k)*S) for a,b in((-.6,.1),(-.8,.8),(-.45,.65),(-.35,1.35),(0,.95),(.15,1.9),(.45,1.1),(.62,1.4),(.8,.7),(.55,.05),(0,-.05))],fill=c)
def i_duck(d,x,y,r):
    for q in(-1,1): d.polygon(s([(x+q*.12*r,y-.7*r),(x+q*.95*r,y+.45*r),(x+q*.62*r,y+.4*r),(x+q*.5*r,y+.75*r),(x+q*.3*r,y+.42*r),(x+q*.05*r,y+.55*r)]),fill=(255,150,30),outline=K,width=int(.06*r*S))
def i_cell(d,x,y,r):
    for i in range(6):
        a=x+(i%3-1)*r*.62;b=y+(i//3-.5)*r*.72;d.regular_polygon((a*S,b*S,r*.38*S),6,fill=(255,220,70) if i==4 else (110,54,20),outline=W,width=int(.06*r*S))
def i_pacifier(d,x,y,r): el(d,x,y+.55*r,.42*r,.42*r,None,outline=(255,214,70),width=int(.15*r*S));d.rounded_rectangle([(x-.85*r)*S,(y-.2*r)*S,(x+.85*r)*S,(y+.35*r)*S],radius=.27*r*S,fill=(90,190,255),outline=K,width=int(.05*r*S));el(d,x,y-.5*r,.3*r,.36*r,(255,200,150),outline=K,width=int(.05*r*S))
def i_batt(d,x,y,r):
    d.rounded_rectangle([(x-.9*r)*S,(y-.48*r)*S,(x+.75*r)*S,(y+.48*r)*S],radius=.14*r*S,fill=K,outline=W,width=int(.1*r*S));d.rectangle([(x+.78*r)*S,(y-.2*r)*S,(x+.95*r)*S,(y+.2*r)*S],fill=W)
    for i in range(4): d.rectangle([(x+(-.72+.35*i)*r)*S,(y-.3*r)*S,(x+(-.45+.35*i)*r)*S,(y+.3*r)*S],fill=(90,230,110))
def i_fish(d,x,y,r): el(d,x,y+.35*r,.95*r,.3*r,(190,200,215));el(d,x-.1*r,y-.05*r,.58*r,.3*r,(90,180,240),outline=K,width=int(.05*r*S));d.polygon(s([(x+.4*r,y-.05*r),(x+.85*r,y-.4*r),(x+.85*r,y+.28*r)]),fill=(90,180,240),outline=K,width=int(.05*r*S));el(d,x-.4*r,y-.12*r,.07*r,.07*r,K)
def i_flake(d,x,y,r): flake(d,x,y,r*.95,W)
def i_book(d,x,y,r):
    for q in(-1,1):
        d.polygon(s([(x,y-.45*r),(x+q*.95*r,y-.65*r),(x+q*.95*r,y+.5*r),(x,y+.7*r)]),fill=(255,250,235),outline=K,width=int(.07*r*S))
        for i in range(3): ln(d,[(x+q*.18*r,y-(.22-.27*i)*r),(x+q*.75*r,y-(.35-.27*i)*r)],(150,130,170),.07*r)
def i_pad(d,x,y,r):
    d.rounded_rectangle([(x-r)*S,(y-.5*r)*S,(x+r)*S,(y+.55*r)*S],radius=.45*r*S,fill=(240,240,250),outline=K,width=int(.07*r*S));d.rectangle([(x-.78*r)*S,(y-.08*r)*S,(x-.22*r)*S,(y+.1*r)*S],fill=K);d.rectangle([(x-.59*r)*S,(y-.27*r)*S,(x-.41*r)*S,(y+.29*r)*S],fill=K);el(d,x+.35*r,y+.14*r,.15*r,.15*r,(230,60,80));el(d,x+.68*r,y-.12*r,.15*r,.15*r,(60,170,240))
def i_warn(d,x,y,r): d.polygon(s([(x,y-.9*r),(x+r,y+.75*r),(x-r,y+.75*r)]),fill=(255,208,40),outline=K,width=int(.1*r*S));text(d,x,y+.22*r,'!',font('Anton-Regular',r*1.1),K)
def i_horn(d,x,y,r):
    for i,c in enumerate([(255,80,110),(255,170,60),(255,232,90),(100,220,130),(90,180,255)]): d.arc([(x-r+i*.13*r)*S,(y-.3*r+i*.13*r)*S,(x+r-i*.13*r)*S,(y+1.7*r-i*.13*r)*S],180,360,fill=c,width=int(.15*r*S))
    d.polygon(s([(x-.24*r,y+.72*r),(x+.24*r,y+.72*r),(x+.05*r,y-1.0*r)]),fill=(255,220,120),outline=K,width=int(.05*r*S))
    for i in range(3): ln(d,[(x-(.19-.05*i)*r,y+(.42-.38*i)*r),(x+(.17-.04*i)*r,y+(.26-.38*i)*r)],(210,140,50),.06*r)
def i_wind(d,x,y,r):
    for i,q in enumerate((-.5,-.1,.3)): ln(d,[(x+(-.9+.04*j)*r,y+(q+.10*math.sin(j*.22+i))*r) for j in range(38)],W,.11*r)
    el(d,x+.72*r,y-.68*r,.2*r,.2*r,None,outline=W,width=int(.1*r*S))
def i_bow(d,x,y,r):
    for q in(-1,1): d.polygon(s([(x,y),(x+q*.95*r,y-.6*r),(x+q*.95*r,y+.6*r)]),fill=(255,90,160),outline=K,width=int(.07*r*S))
    el(d,x,y,.24*r,.26*r,(255,150,195),outline=K,width=int(.06*r*S))
def i_heart(d,x,y,r): heart(d,x,y,r*1.1,W);heart(d,x,y,r*.92,(200,16,60));text(d,x,y-r*.02,'1A',font('Anton-Regular',r*.7),W)
SPR='Bangers-Regular';ANT='Anton-Regular';LUC='LuckiestGuy-Regular';MAR='PermanentMarker-Regular';RAC='RacingSansOne-Regular'
# id, Anteil der Figur, Grundfarbe, Streifenfarbe, [Portraet: Schrift, Zeile 1, Zeile 2, Form, Kennzeichen], [Symbol: Schrift, Zeile 1, Zeile 2, Form, Kennzeichen, Symbol]
CH=[
('lola',.72,(226,52,140),(255,130,190),(SPR,'KURZE BEINE','LANGER BREMSWEG',1,'LO·LA 1'),(LUC,'DIVA AN BORD','BITTE ANSCHNURREN',0,'DI·VA 7',i_heart)),
('snuggles',.72,(38,58,120),(80,120,210),(SPR,'LANGE BEINE','KURZER PROZESS',2,'SN·UG 1'),(LUC,'ERST NICKERCHEN','DANN ÜBERHOLEN',0,'ZZ·ZZ 8',i_moon)),
('fox',.75,(20,120,66),(60,180,100),(SPR,'SCHLAU','ABGEKÜRZT',3,'FU·X 1'),(MAR,'FUCHS-','TEUFELSWILD',4,'BA·U 3',i_flame)),
('duck',.78,(120,40,140),(180,90,200),(LUC,'PLATZ DA,','HOHEIT KOMMT',0,'QU·AK 1'),(RAC,'QUAK-TURBO','4-FLOSSEN-ANTRIEB',1,'EN·TE 4',i_duck)),
('orange',.72,(40,34,44),(240,120,30),(MAR,'KEIN NAPF','IST SICHER',4,'NA·PF 0'),(SPR,'1 GEHIRNZELLE','VOLLES GAS',2,'GE·HN 1',i_cell)),
('baby',.72,(70,130,220),(130,190,255),(LUC,'BABY','AM STEUER',0,'GA·GA 1'),(SPR,'WINDELTURBO','VOLL GELADEN',4,'WI·CK 2',i_pacifier)),
('dobby',1,(70,84,104),(120,140,165),(LUC,'DOBBY IST EIN','FREIES KART',3,'SO·CK 1'),(ANT,'SAUGSTARK','BEUTEL VOLL, POKAL AUCH',1,'AK·KU 99',i_batt)),
('peng_m',.75,(18,90,140),(50,150,200),(RAC,'Gestatten,','Überholmanöver',2,'FR·AC 1'),(SPR,'EISKALT','SERVIERT',0,'FI·SC 3',i_fish)),
('peng_f',.75,(16,140,140),(90,210,205),(LUC,'SCHLEIFE SITZT','PISTE FREI',0,'PI·NK 2'),(SPR,'GLITZER-','EIS-TURBO',4,'EI·S 11',i_flake)),
('girl',.75,(106,60,170),(160,110,225),(LUC,'STEHT IM BUCH:','VOLLGAS!',3,'LE·SE 1'),(MAR,'KAPITEL 1','ÜBERHOLEN',1,'BU·CH 3',i_book)),
('boy',.75,(28,110,200),(90,170,240),(SPR,'TOOOR!','VORBEI GEDRIBBELT',4,'TO·OR 7'),(LUC,'LEVEL UP','COMBO x10',2,'LV·L 10',i_pad)),
('owl',.72,(150,30,44),(210,80,80),(SPR,'STATISTISCH','GEWINNE ICH',1,'QE·D 42'),(ANT,'DIE WAND STEHT FALSCH','MESSFEHLER!',0,'UH·U 3',i_warn)),
('unicorn',.72,(150,70,190),(220,140,240),(LUC,'ICH ZÄHLE','BIS DREI ...',0,'EI·NS 23'),(SPR,'HORN','VORAUS!',3,'HO·RN 1',i_horn)),
('ferret',.68,(14,120,116),(60,190,180),(RAC,'Darf ich? Danke,','sehr lieb!',2,'NE·TT 1'),(SPR,'STRÖMUNGS-','GÜNSTIG FLAUSCHIG',1,'CW·0 08',i_wind)),
]
DK=lambda c,k=.35:tuple(int(v*k) for v in c)
def sticker(n,c1,c2,f,a,b,form,pic,icon):
    con=shape(form);im,d=base(SW,SH,con,c1,6 if form!=4 else 7)
    l=layer(SW,SH);e=ImageDraw.Draw(l);R=random.Random(n)
    if icon is None:                                   # Strahlen hinter der Figur
        for i in range(0,24,2): q=[i*math.pi/12,(i+1)*math.pi/12];e.polygon(s([(82,90)]+[(82+500*math.cos(v),90+500*math.sin(v)) for v in q]),fill=c2+(110,))
    elif n%2:                                          # Pfoten
        for i in range(16): paw(e,R.uniform(0,384),R.uniform(0,160),R.uniform(8,14),c2+(120,))
    else:
        for i in range(-3,10): e.polygon(s([(i*52,160),(i*52+22,160),(i*52+92,0),(i*52+70,0)]),fill=c2+(110,))
    x0,w=140,218
    if icon is None:
        g=pic if pic.width<=136*S else pic.resize((136*S,int(pic.height*136*S/pic.width)),Image.LANCZOS)
        l.alpha_composite(g,(int(84*S-g.width/2),int((160*S-g.height)*(1 if g.height>110*S else .55))))
    clipin(im,con,6 if form!=4 else 7,l);d=ImageDraw.Draw(im)
    if icon: icon(d,80,82,44)
    if form==4: x0,w=134,206
    if form in(1,2): x0,w=140,200
    f1,z1=fit(f,a,w,54);f2,z2=fit(f,b,w,40);gap=5
    t=layer(SW,SH);e=ImageDraw.Draw(t);tot=z1+z2+gap;y=80-tot/2
    text(e,x0+w/2,y+z1/2,a,f1,W,st=3.5,sc=DK(c1));text(e,x0+w/2,y+z1+gap+z2/2,b,f2,(255,222,80),st=3.5,sc=DK(c1))
    im.alpha_composite(t.rotate(2.5 if form in(3,4) else 0,Image.BICUBIC));return im,con
def badge(c1,c2,pic,icon):
    c=circle(HW,HW);h,d=base(HW,HW,c,c1)
    if icon: el(d,64,64,50,50,c2);icon(d,64,64,36)
    else:
        l=layer(HW,HW);e=ImageDraw.Draw(l);el(e,64,64,50,50,c2);g=pic.resize((int(pic.width*100*S/pic.height),100*S),Image.LANCZOS)
        if g.width>112*S: g=g.resize((112*S,int(g.height*112*S/g.width)),Image.LANCZOS)
        l.alpha_composite(g,(int(64*S-g.width/2),int((HW-g.height/S)/(1 if g.height>80*S else 2)*S)));clipin(h,c,5,l)
    return h,c
sets=[f() for f in(a1,a2,a3,a4,a5,a6)]
for n,(id,part,c1,c2,p,q) in enumerate(CH):
    pic=fig(id,part,146)
    sets.append((*sticker(n,c1,c2,*p[:4],pic,None),*badge(c1,c2,fig(id,min(part,.62) if id!='dobby' else 1,110),None),*plate(p[4])))
    sets.append((*sticker(n,c1,c2,*q[:4],None,q[5]),*badge(DK(c1,.7),c1,None,q[5]),*plate(q[4])))
lua=[]
for pg in range((len(sets)+5)//6):
    A=Image.new('RGB',(1024,768),(120,120,120))
    for n,(im,con,h,hc,p,pc) in enumerate(sets[pg*6:pg*6+6]):
        ox,oy=n%2*512,n//2*256;row=[]
        for name,lay,c,x,y,w,hh in(('side',im,con,ox+2,oy+2,SW,SH),('hood',h,hc,ox+384,oy+30,HW-2,HW-2),('plate',p,pc,ox+2,oy+176,256,64)):
            sm=lay.resize((w,hh),Image.LANCZOS);bg=Image.new('RGBA',sm.size,(255,255,255,255));bg.alpha_composite(sm);A.paste(bg.convert('RGB'),(x,y))
            sw,sh={'side':(SW,SH),'hood':(HW,HW),'plate':(256,64)}[name]
            row.append('%s={u0=%d,v0=%d,w=%d,h=%d,%s}'%(name,x,y,w,hh,','.join('{%.3f,%.3f}'%(a/sw,b/sh) for a,b in c)))
        lua.append('{page=%d,%s}'%(pg+1,','.join(row)))
    Q=Image.new('RGB',(896,1008))
    for w,h,x,y in((896,672,0,0),(448,336,0,672),(224,168,448,672)): Q.paste(A.resize((w,h),Image.LANCZOS),(x,y))
    Q.save(GP+f'/sprites/k3s_aufkleber{pg+1}.png')
open(GP+'/data/kart3d_stickers.lua','w').write('return {\n'+',\n'.join(lua)+'\n}\n')
# Uebersicht
if len(sys.argv)<4: sys.exit()
NAMES=['LOLA','MR. SNUGGLES','FUCHS','ENTENKÜKEN','ORANGER KATER','BABY','DOBBY','HERR PINGUIN','FRAU PINGUIN','GIRL','BOY','KRACHKAUZ','FRAU EINHORN','FRETTCHEN']
for part in range(2):
    B=Image.new('RGB',(1240,7*330+20),(58,62,80));d=ImageDraw.Draw(B)
    for k in range(7):
        n=part*7+k;y=20+k*330;d.text((24,y),NAMES[n],font=ImageFont.truetype(F+LUC+'.ttf',34),fill=(255,214,70))
        for j in range(2):
            im,con,h,hc,p,pc=sets[6+n*2+j];x=20+j*610
            for lay,w,hh,a,b in((im,442,184,0,44),(h,130,130,452,62),(p,192,48,126,238)): g=lay.resize((w,hh),Image.LANCZOS);B.paste(g,(x+a,y+b),g)
    B.save(f'{sys.argv[3]}/uebersicht{part+1}.png')
