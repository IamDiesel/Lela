import subprocess,os,sys; sys.path.insert(0,'/root/w')
import numpy as np; from PIL import Image
IDS="lola_skin2 snuggles_skin2 fox_skin2 duck_skin2 duck_skin3 orange_skin2 baby_skin2 dobby_skin2 peng_m_skin2 peng_f_skin2 girl_skin2 boy_skin2 owl owl_skin unicorn unicorn_skin ferret ferret_skin".split()
P='/mnt/project-files/lola-kart/kostueme/einbau/simulator/probe.lua'
g='pg/fig/lola_kart'; subprocess.run(f'rm -rf pg/fig; mkdir -p {g}; cp -rs /root/w/orig/sd_games_examples/lola_kart/* {g}/; rm {g}/main.lua; cp /root/w/orig/sd_games_examples/lola_kart/main.lua {g}/main.lua; cp {P} {g}/probe.lua',shell=True,check=True)
open(g+'/main.lua','a').write('\ngame.load_module("probe.lua")(G)\n')
lua='local f = { { driver = "snuggles", yaw = 0, now = 1 } }\n'+''.join(f'f[#f+1] = {{ driver = "{d}", yaw = math.pi, speed = 0, now = 1.06 }}\n' for d in IDS)
open(g+'/probe_cfg.lua','w').write(lua+'return { figures = f, res = 9, cam = { 0, 3.3, -14.0, 0, -0.145, 1300 } }\n')
n=len(IDS)*2+4
t=','.join(str((i+.01)/60) for i in range(n))
print(subprocess.run(['./drv','pg/fig',str(n/60+.1),'f3/f',t],capture_output=True,text=True).stdout[-300:])
L=lambda i:np.asarray(Image.open(f'f3/f_{i:02d}.ppm')).astype(int)
for i,d in enumerate(IDS):
    b,w=L(1+2*i),L(2+2*i); a=np.clip(255-(w-b).mean(2),0,255); a[a<10]=0; a[a>244]=255; c=np.clip(b*255/np.maximum(a,1)[...,None],0,255)
    im=Image.fromarray(np.dstack([c,a]).astype(np.uint8)); bb=im.getbbox(); im=im.crop((bb[0]-20,bb[1]-20,bb[2]+20,bb[3]+20)); o=Image.new('RGB',im.size,(255,0,255)); o.paste(im,(0,0),im); o.save(f'art/m3d_{d}.png'); print(d,im.size,end='; ')
