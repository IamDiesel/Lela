# SVG-Figuren gross zeichnen, als weitere Blaetter fuer den Abgleich
import sys,html,subprocess; sys.path.insert(0,'/root/w/src/tools/figure_art')
import figures; from paint_kit import svg
import os
for n,(defs,front,_) in figures.FIGURES.items():
    for tag,arg in (('full',True),):
        s=svg(defs,front(arg),464,508,box=(-32,-12,464,508))
        open('/root/w/p.html','w').write("<body style='margin:0;background:#ff00ff'>"+s)
        subprocess.run(['google-chrome','--headless','--no-sandbox','--hide-scrollbars','--force-device-scale-factor=2','--window-size=464,508',f'--screenshot=/root/w/art/svg_{n}.png','/root/w/p.html'],check=True,capture_output=True); print(n)
