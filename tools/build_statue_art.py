#!/usr/bin/env python3
"""Fernbild der Katzenstatue (Strecke 14, Tab5): Differenz zweier Simulatorbilder mit und ohne Bauten.
build_statue_art.py MIT.ppm OHNE.ppm ZIEL.png UNTERKANTE(Pixel)"""
import sys, numpy as np
from PIL import Image, ImageDraw, ImageFilter
a=np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(int); b=np.asarray(Image.open(sys.argv[2]).convert('RGB')).astype(int)
base=int(sys.argv[4]); d=np.abs(a-b).sum(2)>12; d[base:]=False
sat=(a.max(2)-a.min(2))/np.maximum(1,a.max(2)); low=np.arange(a.shape[0])[:,None]>base-70; d&=~(low&(sat<.36)); d[:, :300]=False      # Sockel und Randsaeulen weg
m=Image.fromarray((d*255).astype('uint8')).filter(ImageFilter.MaxFilter(5))
ImageDraw.floodfill(m,(a.shape[1]//2,base-60),128)
d&=np.asarray(m)==128
ys,xs=np.where(d); box=(int(xs.min()),int(ys.min()),int(xs.max())+1,base); print('Kasten',box)
a=np.clip(a*np.array([1.28,1.16,1.3]),0,255)      # das Vergleichsbild liegt im Dschungelschatten
im=Image.fromarray(np.dstack([a,d*255]).astype('uint8')).crop(box); h=192; w=round(im.width*h/im.height); print('Bild',w,h)
im.resize((w,h),Image.LANCZOS).save(sys.argv[3])
